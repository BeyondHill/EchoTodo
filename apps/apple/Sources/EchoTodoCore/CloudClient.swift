import Foundation

struct CloudHTTPResponse {
    let statusCode: Int
    let data: Data
}

protocol CloudHTTPTransport {
    func send(_ request: URLRequest) async throws -> CloudHTTPResponse
}

struct URLSessionCloudTransport: CloudHTTPTransport {
    private let session: URLSession

    init(timeout: TimeInterval = 12) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        self.session = URLSession(configuration: config)
    }

    func send(_ request: URLRequest) async throws -> CloudHTTPResponse {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw CloudAPIError(status: 0, message: "服务端响应无法读取，请稍后重试。")
        }
        return CloudHTTPResponse(statusCode: http.statusCode, data: data)
    }
}

protocol CloudSessionPersistence: AnyObject {
    var baseURL: String { get }
    func readSession() -> CloudSession?
    func writeSession(_ session: CloudSession?) throws
    func writeBaseURL(_ baseURL: String) throws
}

private struct Envelope<T: Decodable>: Decodable {
    let code: Int?
    let message: String?
    let data: T?
    let details: [EnvelopeDetail]?
}

private struct EnvelopeDetail: Decodable {
    let field: String
}

private struct EmptyData: Decodable {}

private struct RegisterBody: Encodable {
    let username: String
    let password: String
    let nickname: String
}

private struct LoginBody: Encodable {
    let username: String
    let password: String
}

private struct RefreshBody: Encodable {
    let refreshToken: String
}

private struct ImportBody: Encodable {
    let expectedServerRevision: Int
    let workspace: ServerWorkspacePayload
}

actor CloudClient {
    private let storage: any CloudSessionPersistence
    private let transport: any CloudHTTPTransport
    private let now: () -> Date
    private var invalidSessions: Set<String> = []

    init(
        storage: any CloudSessionPersistence,
        transport: any CloudHTTPTransport = URLSessionCloudTransport(),
        now: @escaping () -> Date = Date.init
    ) {
        self.storage = storage
        self.transport = transport
        self.now = now
    }

    func currentBaseURL() -> String {
        storage.baseURL
    }

    func currentSession() -> CloudSession? {
        guard let session = storage.readSession(),
              !invalidSessions.contains(session.id) else {
            return nil
        }
        return session
    }

    func setBaseURL(_ raw: String) throws {
        let normalized = try normalizeCloudAPIBaseURL(raw)
        if let existing = currentSession() {
            invalidSessions.insert(existing.id)
        }
        try storage.writeBaseURL(normalized)
    }

    func register(username: String, password: String, nickname: String) async throws {
        let _: EmptyData? = try await raw(
            path: "/auth/register",
            method: "POST",
            body: RegisterBody(username: username, password: password, nickname: nickname),
            accessToken: nil
        )
    }

    func login(username: String, password: String) async throws -> CloudSession {
        guard let tokens: AuthTokens = try await raw(
            path: "/auth/login",
            method: "POST",
            body: LoginBody(username: username, password: password),
            accessToken: nil
        ) else {
            throw CloudAPIError(status: 500, message: "登录响应格式无效，请重新登录。")
        }
        let validTokens = try tokens.validated()
        guard let user: CloudUser = try await raw(
            path: "/users/me",
            method: "GET",
            body: Optional<EmptyBody>.none,
            accessToken: validTokens.accessToken
        ) else {
            throw CloudAPIError(status: 500, message: "账号资料格式无效，请重新登录。")
        }
        let session = CloudSession(
            id: UUID().uuidString.lowercased(),
            user: try user.validated(),
            tokens: validTokens
        )
        try storage.writeSession(session)
        return session
    }

    func restore() async throws -> CloudSession? {
        guard let session = currentSession() else { return nil }
        guard let user: CloudUser = try await send(
            session: session,
            path: "/users/me",
            method: "GET",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "账号资料格式无效，请重新登录。")
        }
        guard let latest = currentSession(), latest.id == session.id else {
            throw accountChangedError()
        }
        var updated = latest
        updated.user = try user.validated()
        try storage.writeSession(updated)
        return updated
    }

    func logout(expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        do {
            let _: EmptyData? = try await send(
                session: active,
                path: "/auth/logout",
                method: "POST",
                body: Optional<EmptyBody>.none
            )
            invalidate(active)
        } catch {
            invalidate(active)
            throw error
        }
    }

    func getWorkspace(expectedSessionID: String? = nil) async throws -> ServerSnapshot {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let snapshot: ServerSnapshot = try await send(
            session: active,
            path: "/workspace",
            method: "GET",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "服务端工作区响应无效。")
        }
        _ = try snapshot.validatedWorkspace()
        return snapshot
    }

    func importWorkspace(
        _ workspace: Workspace,
        expectedServerRevision: Int = 0,
        expectedSessionID: String? = nil
    ) async throws -> ServerSnapshot {
        guard expectedServerRevision == 0 else {
            throw WorkspaceError.invalid("整体导入仅用于首次初始化，云端版本必须为 0。")
        }
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let payload = try ServerWorkspacePayload(workspace: workspace)
        guard let snapshot: ServerSnapshot = try await send(
            session: active,
            path: "/workspace/import",
            method: "POST",
            body: ImportBody(expectedServerRevision: 0, workspace: payload)
        ) else {
            throw CloudAPIError(status: 500, message: "服务端工作区响应无效。")
        }
        _ = try snapshot.validatedWorkspace()
        return snapshot
    }

    func applyWorkspaceChanges(
        _ changes: WorkspaceChanges,
        expectedSessionID: String? = nil
    ) async throws -> ServerSnapshot {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let snapshot: ServerSnapshot = try await send(
            session: active,
            path: "/workspace/changes",
            method: "POST",
            body: changes
        ) else {
            throw CloudAPIError(status: 500, message: "服务端工作区响应无效。")
        }
        _ = try snapshot.validatedWorkspace()
        return snapshot
    }

    private func requireSession(expectedSessionID: String?) throws -> CloudSession {
        guard let current = currentSession() else {
            throw CloudAPIError(status: 401, message: "请先登录账号。")
        }
        if let expectedSessionID, current.id != expectedSessionID {
            throw accountChangedError()
        }
        return current
    }

    private func currentIs(_ expected: CloudSession) -> Bool {
        storage.readSession()?.id == expected.id
    }

    private func accountChangedError() -> CloudAPIError {
        CloudAPIError(status: 401, message: "登录账号已发生变化，请重新操作；没有覆盖新会话。")
    }

    private func invalidate(_ session: CloudSession) {
        guard currentIs(session) else { return }
        invalidSessions.insert(session.id)
        try? storage.writeSession(nil)
    }

    private func renew(_ current: CloudSession) async throws -> CloudSession {
        guard currentIs(current) else { throw accountChangedError() }
        do {
            guard let refreshExpires = CloudDates.parse(current.tokens.refreshExpiresAt),
                  refreshExpires > now() else {
                throw CloudAPIError(status: 401, message: "会话已过期。")
            }
            guard let tokens: AuthTokens = try await raw(
                path: "/auth/refresh",
                method: "POST",
                body: RefreshBody(refreshToken: current.tokens.refreshToken),
                accessToken: nil
            ) else {
                throw CloudAPIError(status: 401, message: "会话续期未完成。")
            }
            let validated = try tokens.validated()
            guard currentIs(current) else { throw accountChangedError() }
            var updated = current
            updated.tokens = validated
            try storage.writeSession(updated)
            return updated
        } catch let error as CloudAPIError where error.status == 401 && !currentIs(current) {
            throw error
        } catch {
            // Never replay a potentially rotated refresh token.
            invalidate(current)
            throw CloudAPIError(status: 401, message: "会话续期未完成，请重新登录；本地数据未改变。")
        }
    }

    private func send<Body: Encodable, Output: Decodable>(
        session: CloudSession,
        path: String,
        method: String,
        body: Body?
    ) async throws -> Output? {
        var active = session
        var refreshed = false
        if let accessExpires = CloudDates.parse(active.tokens.accessExpiresAt),
           accessExpires <= now().addingTimeInterval(30) {
            active = try await renew(active)
            refreshed = true
        }
        do {
            let result: Output? = try await raw(
                path: path,
                method: method,
                body: body,
                accessToken: active.tokens.accessToken
            )
            guard currentIs(active) else { throw accountChangedError() }
            return result
        } catch let error as CloudAPIError where error.status == 401 {
            if !refreshed {
                active = try await renew(active)
                do {
                    let result: Output? = try await raw(
                        path: path,
                        method: method,
                        body: body,
                        accessToken: active.tokens.accessToken
                    )
                    guard currentIs(active) else { throw accountChangedError() }
                    return result
                } catch let retryError as CloudAPIError {
                    if retryError.status == 401 { invalidate(active) }
                    throw retryError
                }
            }
            invalidate(active)
            throw error
        }
    }

    private func raw<Body: Encodable, Output: Decodable>(
        path: String,
        method: String,
        body: Body?,
        accessToken: String?
    ) async throws -> Output? {
        guard let url = URL(string: storage.baseURL + path) else {
            throw CloudAPIError(status: 0, message: "服务器地址格式无效。")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let response: CloudHTTPResponse
        do {
            response = try await transport.send(request)
        } catch let error as CloudAPIError {
            throw error
        } catch {
            throw CloudAPIError(status: 0, message: "无法连接服务端或请求超时，请检查网络后重试；本地数据未改变。")
        }
        if response.statusCode == 204 {
            return nil
        }
        let envelope: Envelope<Output>
        do {
            envelope = try JSONDecoder().decode(Envelope<Output>.self, from: response.data)
        } catch {
            throw CloudAPIError(status: response.statusCode, message: "服务端响应无法读取，请稍后重试。")
        }
        let ok = (200..<300).contains(response.statusCode)
        if !ok || envelope.code != 0 {
            let conflictMessage = path == "/auth/register"
                ? "用户名已被使用，请换一个用户名，或切换到登录。"
                : "云端已有更新，请重新查看云端版本并核对后操作；没有自动覆盖。"
            let baseMessage: String
            switch response.statusCode {
            case 409: baseMessage = conflictMessage
            case 401: baseMessage = "登录已失效，请重新登录。"
            case 429: baseMessage = "操作过于频繁，请稍后再试。"
            default:
                if let msg = envelope.message, !msg.isEmpty {
                    baseMessage = msg
                } else {
                    baseMessage = "服务端操作失败。"
                }
            }
            let fields = (envelope.details ?? []).map(\.field).joined(separator: "、")
            let fullMessage = fields.isEmpty ? baseMessage : "\(baseMessage)（\(fields)）"
            throw CloudAPIError(status: response.statusCode, message: fullMessage)
        }
        return envelope.data
    }
}

private struct EmptyBody: Encodable {}
