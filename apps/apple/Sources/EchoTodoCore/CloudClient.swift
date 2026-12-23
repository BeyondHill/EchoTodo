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

    // MARK: - Teams API

    func listTeams(day: String, expectedSessionID: String? = nil) async throws -> [TeamSummary] {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let payload: TeamListPayload? = try await send(
            session: active,
            path: "/teams?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return payload?.teams ?? []
    }

    func listMyTeamTasks(day: String, expectedSessionID: String? = nil) async throws -> [MyTeamTaskItem] {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let payload: MyTeamTasksPayload? = try await send(
            session: active,
            path: "/teams/my-tasks?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return payload?.items ?? []
    }

    func listMyTeamProjects(day: String, expectedSessionID: String? = nil) async throws -> [MyTeamProjectItem] {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let payload: MyTeamProjectsPayload? = try await send(
            session: active,
            path: "/teams/my-projects?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return payload?.items ?? []
    }

    func getTeamDetail(teamID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "小队详情响应无效。")
        }
        return detail
    }

    func createTeam(name: String, motto: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams",
            method: "POST",
            body: TeamCreateBody(name: name, motto: motto, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "创建小队响应无效。")
        }
        return detail
    }

    func joinTeam(inviteCode: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/join",
            method: "POST",
            body: TeamJoinBody(inviteCode: inviteCode, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "加入小队响应无效。")
        }
        return detail
    }

    func updateTeam(teamID: String, name: String, motto: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)",
            method: "PATCH",
            body: TeamCreateBody(name: name, motto: motto, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "更新小队响应无效。")
        }
        return detail
    }

    func rotateTeamInviteCode(teamID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/invite-code",
            method: "POST",
            body: TeamDayBody(day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "刷新邀请码响应无效。")
        }
        return detail
    }

    func leaveTeam(teamID: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let _: EmptyData? = try await send(
            session: active,
            path: "/teams/\(encodedID)/leave",
            method: "POST",
            body: Optional<EmptyBody>.none
        )
    }

    func deleteTeam(teamID: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let _: EmptyData? = try await send(
            session: active,
            path: "/teams/\(encodedID)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        )
    }

    func removeTeamMember(teamID: String, userID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedUID = userID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? userID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/members/\(encodedUID)?day=\(encodedDay)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "移除成员响应无效。")
        }
        return detail
    }

    func createTeamHabit(teamID: String, title: String, note: String, color: HabitColor, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/habits",
            method: "POST",
            body: TeamHabitCreateBody(title: title, note: note, color: color.rawValue, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "创建组队习惯响应无效。")
        }
        return detail
    }

    func deleteTeamHabit(teamID: String, habitID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedHID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/habits/\(encodedHID)?day=\(encodedDay)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "删除组队习惯响应无效。")
        }
        return detail
    }

    func checkInTeamHabit(teamID: String, habitID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedHID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/habits/\(encodedHID)/checkin",
            method: "POST",
            body: TeamDayBody(day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "小队打卡响应无效。")
        }
        return detail
    }

    func echoTeamHabitCheckin(teamID: String, habitID: String, targetUserID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedHID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/habits/\(encodedHID)/echo",
            method: "POST",
            body: TeamEchoBody(targetUserId: targetUserID, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "送出回响响应无效。")
        }
        return detail
    }

    func createTeamProject(
        teamID: String,
        title: String,
        description: String = "",
        color: HabitColor = .ocean,
        startOn: String? = nil,
        dueOn: String? = nil,
        notes: String = "",
        initialTasks: [InitialProjectTaskInput] = [],
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/projects",
            method: "POST",
            body: TeamProjectCreateBody(
                title: title,
                description: description,
                color: color.rawValue,
                startOn: startOn,
                dueOn: dueOn,
                notes: notes,
                initialTasks: initialTasks.isEmpty ? nil : initialTasks,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "创建协作项目响应无效。")
        }
        return detail
    }

    func updateTeamProject(
        teamID: String,
        projectID: String,
        title: String? = nil,
        description: String? = nil,
        color: HabitColor? = nil,
        status: ProjectStatus? = nil,
        startOn: String? = nil,
        clearStartOn: Bool = false,
        dueOn: String? = nil,
        clearDueOn: Bool = false,
        notes: String? = nil,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedPID = projectID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? projectID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/projects/\(encodedPID)",
            method: "PATCH",
            body: TeamProjectUpdateBody(
                title: title,
                description: description,
                color: color?.rawValue,
                status: status?.rawValue,
                startOn: startOn,
                clearStartOn: clearStartOn ? true : nil,
                dueOn: dueOn,
                clearDueOn: clearDueOn ? true : nil,
                notes: notes,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "更新协作项目响应无效。")
        }
        return detail
    }

    func deleteTeamProject(teamID: String, projectID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedPID = projectID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? projectID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/projects/\(encodedPID)?day=\(encodedDay)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "删除协作项目响应无效。")
        }
        return detail
    }

    func createTeamTask(
        teamID: String,
        projectID: String? = nil,
        title: String,
        note: String = "",
        stageTitle: String = "",
        scheduledOn: String? = nil,
        dueOn: String? = nil,
        assignToMe: Bool = false,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/tasks",
            method: "POST",
            body: TeamTaskCreateBody(
                projectId: projectID,
                title: title,
                note: note,
                stageTitle: stageTitle.isEmpty ? nil : stageTitle,
                scheduledOn: scheduledOn,
                dueOn: dueOn,
                assignToMe: assignToMe,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "创建小队任务响应无效。")
        }
        return detail
    }

    func updateTeamTask(
        teamID: String,
        taskID: String,
        projectID: String? = nil,
        clearProjectID: Bool = false,
        stageTitle: String? = nil,
        dueOn: String? = nil,
        clearDueOn: Bool = false,
        claim: Bool = false,
        unclaim: Bool = false,
        status: TeamTaskStatus? = nil,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedTID = taskID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/tasks/\(encodedTID)",
            method: "PATCH",
            body: TeamTaskUpdateBody(
                projectId: projectID,
                clearProjectId: clearProjectID ? true : nil,
                stageTitle: stageTitle,
                dueOn: dueOn,
                clearDueOn: clearDueOn ? true : nil,
                claim: claim ? true : nil,
                unclaim: unclaim ? true : nil,
                status: status?.rawValue,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "更新小队任务响应无效。")
        }
        return detail
    }

    func deleteTeamTask(teamID: String, taskID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedTID = taskID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/tasks/\(encodedTID)?day=\(encodedDay)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "删除小队任务响应无效。")
        }
        return detail
    }

    func createTeamReward(teamID: String, title: String, note: String = "", targetKind: TeamRewardTargetKind, habitID: String? = nil, targetCount: Int, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/rewards",
            method: "POST",
            body: TeamRewardCreateBody(
                title: title,
                note: note,
                targetKind: targetKind.rawValue,
                habitId: habitID,
                targetCount: targetCount,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "设定小队心愿响应无效。")
        }
        return detail
    }

    func redeemTeamReward(teamID: String, rewardID: String, day: String, note: String? = nil, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedRID = rewardID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rewardID
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/rewards/\(encodedRID)/redeem",
            method: "POST",
            body: TeamRewardRedeemBody(day: day, note: note)
        ) else {
            throw CloudAPIError(status: 500, message: "兑现小队心愿响应无效。")
        }
        return detail
    }

    func deleteTeamReward(teamID: String, rewardID: String, day: String, expectedSessionID: String? = nil) async throws -> TeamDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = teamID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? teamID
        let encodedRID = rewardID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rewardID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        guard let detail: TeamDetail = try await send(
            session: active,
            path: "/teams/\(encodedID)/rewards/\(encodedRID)?day=\(encodedDay)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        ) else {
            throw CloudAPIError(status: 500, message: "删除小队心愿响应无效。")
        }
        return detail
    }

    func listHabitHall(
        day: String,
        category: String = "",
        query: String = "",
        sort: String = "active",
        joinedOnly: Bool = false
    ) async throws -> [PublicHabitSummary] {
        var parts = ["day=\(day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day)"]
        if !category.isEmpty {
            parts.append("category=\(category.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? category)")
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            parts.append("q=\(trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed)")
        }
        if !sort.isEmpty {
            parts.append("sort=\(sort.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? sort)")
        }
        if joinedOnly {
            parts.append("joined=true")
        }
        let path = "/habit-hall?\(parts.joined(separator: "&"))"
        if let active = currentSession() {
            do {
                let data: HallListData? = try await send(session: active, path: path, method: "GET", body: Optional<EmptyBody>.none)
                return data?.items ?? []
            } catch let err as CloudAPIError where err.status == 401 {
                let data: HallListData? = try await raw(path: path, method: "GET", body: Optional<EmptyBody>.none, accessToken: nil)
                return data?.items ?? []
            }
        }
        let data: HallListData? = try await raw(path: path, method: "GET", body: Optional<EmptyBody>.none, accessToken: nil)
        return data?.items ?? []
    }

    func getHabitHallDetail(habitID: String, day: String) async throws -> PublicHabitDetail {
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let path = "/habit-hall/\(encodedID)?day=\(encodedDay)"
        let detail: PublicHabitDetail?
        if let active = currentSession() {
            do {
                detail = try await send(session: active, path: path, method: "GET", body: Optional<EmptyBody>.none)
            } catch let err as CloudAPIError where err.status == 401 {
                detail = try await raw(path: path, method: "GET", body: Optional<EmptyBody>.none, accessToken: nil)
            }
        } else {
            detail = try await raw(path: path, method: "GET", body: Optional<EmptyBody>.none, accessToken: nil)
        }
        guard let detail else {
            throw CloudAPIError(status: 500, message: "读取打卡大厅详情响应无效。")
        }
        return detail
    }

    func listMyHallHabits(day: String, expectedSessionID: String? = nil) async throws -> [PublicHabitSummary] {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let data: HallListData? = try await send(
            session: active,
            path: "/habit-hall/mine?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return data?.items ?? []
    }

    func createHallHabit(
        title: String,
        note: String = "",
        category: PublicHabitCategory = .other,
        color: HabitColor = .ocean,
        visibility: PublicHabitVisibility = .public,
        maxMembers: Int = 50,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> PublicHabitDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let detail: PublicHabitDetail = try await send(
            session: active,
            path: "/habit-hall",
            method: "POST",
            body: HallHabitCreateBody(
                title: title,
                note: note,
                category: category.rawValue,
                color: color.rawValue,
                visibility: visibility.rawValue,
                maxMembers: maxMembers,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "发起公开打卡响应无效。")
        }
        return detail
    }

    func updateHallHabit(
        habitID: String,
        title: String? = nil,
        note: String? = nil,
        category: PublicHabitCategory? = nil,
        color: HabitColor? = nil,
        visibility: PublicHabitVisibility? = nil,
        maxMembers: Int? = nil,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> PublicHabitDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: PublicHabitDetail = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)",
            method: "PATCH",
            body: HallHabitUpdateBody(
                title: title,
                note: note,
                category: category?.rawValue,
                color: color?.rawValue,
                visibility: visibility?.rawValue,
                maxMembers: maxMembers,
                day: day
            )
        ) else {
            throw CloudAPIError(status: 500, message: "更新公开打卡响应无效。")
        }
        return detail
    }

    func updateHallHabitVisibility(
        habitID: String,
        visibility: PublicHabitVisibility,
        day: String,
        expectedSessionID: String? = nil
    ) async throws -> PublicHabitDetail {
        try await updateHallHabit(
            habitID: habitID,
            visibility: visibility,
            day: day,
            expectedSessionID: expectedSessionID
        )
    }

    func deleteHallHabit(habitID: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        let _: EmptyData? = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)",
            method: "DELETE",
            body: Optional<EmptyBody>.none
        )
    }

    func joinHallHabit(habitID: String, day: String, expectedSessionID: String? = nil) async throws -> PublicHabitDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: PublicHabitDetail = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)/join",
            method: "POST",
            body: TeamDayBody(day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "加入公开打卡响应无效。")
        }
        return detail
    }

    func leaveHallHabit(habitID: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        let _: EmptyData? = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)/leave",
            method: "POST",
            body: Optional<EmptyBody>.none
        )
    }

    func checkInHallHabit(habitID: String, day: String, expectedSessionID: String? = nil) async throws -> PublicHabitDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: PublicHabitDetail = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)/checkin",
            method: "POST",
            body: TeamDayBody(day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "大厅打卡响应无效。")
        }
        return detail
    }

    func echoHallHabitCheckin(habitID: String, targetUserID: Int, day: String, expectedSessionID: String? = nil) async throws -> PublicHabitDetail {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedID = habitID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? habitID
        guard let detail: PublicHabitDetail = try await send(
            session: active,
            path: "/habit-hall/\(encodedID)/echo",
            method: "POST",
            body: HallEchoBody(targetUserId: targetUserID, day: day)
        ) else {
            throw CloudAPIError(status: 500, message: "送出回响响应无效。")
        }
        return detail
    }

    func updateProfile(nickname: String, expectedSessionID: String? = nil) async throws -> CloudUser {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        guard let user: CloudUser = try await send(
            session: active,
            path: "/users/me",
            method: "PATCH",
            body: UpdateProfileBody(nickname: nickname)
        ) else {
            throw CloudAPIError(status: 500, message: "更新昵称响应无效。")
        }
        var updated = active
        updated.user = user
        try? storage.writeSession(updated)
        return user
    }

    func changePassword(currentPassword: String, newPassword: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let _: EmptyData? = try await send(
            session: active,
            path: "/users/me/password",
            method: "POST",
            body: ChangePasswordBody(currentPassword: currentPassword, newPassword: newPassword)
        )
    }

    func listReviewNotes(expectedSessionID: String? = nil) async throws -> [String: String] {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let data: ReviewNotesData? = try await send(
            session: active,
            path: "/review-notes",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return data?.notes ?? [:]
    }

    func saveReviewNote(day: String, note: String, expectedSessionID: String? = nil) async throws {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? day
        let _: EmptyData? = try await send(
            session: active,
            path: "/review-notes/\(encodedDay)",
            method: "PUT",
            body: ReviewNoteBody(note: note)
        )
    }

    func getEchoInbox(day: String, expectedSessionID: String? = nil) async throws -> EchoInbox {
        let active = try requireSession(expectedSessionID: expectedSessionID)
        let encodedDay = day.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? day
        let data: EchoInbox? = try await send(
            session: active,
            path: "/echo-inbox?day=\(encodedDay)",
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return data ?? EchoInbox()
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
            let serverMessage = (envelope.message?.isEmpty == false) ? envelope.message : nil
            let conflictMessage = path == "/auth/register"
                ? "用户名已被使用，请换一个用户名，或切换到登录。"
                : ((path.hasPrefix("/teams") || path.hasPrefix("/habit-hall")) ? (serverMessage ?? "状态已更新，请刷新后再试。") : "云端已有更新，请重新查看云端版本并核对后操作；没有自动覆盖。")
            let baseMessage: String
            switch response.statusCode {
            case 409: baseMessage = conflictMessage
            case 401: baseMessage = "登录已失效，请重新登录。"
            case 429: baseMessage = "操作过于频繁，请稍后再试。"
            default:
                baseMessage = serverMessage ?? "服务端操作失败。"
            }
            let fields = (envelope.details ?? []).map(\.field).joined(separator: "、")
            let fullMessage = fields.isEmpty ? baseMessage : "\(baseMessage)（\(fields)）"
            throw CloudAPIError(status: response.statusCode, message: fullMessage)
        }
        return envelope.data
    }
}

private struct EmptyBody: Encodable {}

private struct TeamCreateBody: Encodable {
    let name: String
    let motto: String
    let day: String
}

private struct TeamJoinBody: Encodable {
    let inviteCode: String
    let day: String
}

private struct TeamDayBody: Encodable {
    let day: String
}

private struct TeamHabitCreateBody: Encodable {
    let title: String
    let note: String
    let color: String
    let day: String
}

private struct TeamEchoBody: Encodable {
    let targetUserId: String
    let day: String
}

private struct TeamProjectCreateBody: Encodable {
    let title: String
    let description: String
    let color: String
    let startOn: String?
    let dueOn: String?
    let notes: String
    let initialTasks: [InitialProjectTaskInput]?
    let day: String
}

private struct TeamProjectUpdateBody: Encodable {
    let title: String?
    let description: String?
    let color: String?
    let status: String?
    let startOn: String?
    let clearStartOn: Bool?
    let dueOn: String?
    let clearDueOn: Bool?
    let notes: String?
    let day: String
}

private struct TeamTaskCreateBody: Encodable {
    let projectId: String?
    let title: String
    let note: String
    let stageTitle: String?
    let scheduledOn: String?
    let dueOn: String?
    let assignToMe: Bool
    let day: String
}

private struct TeamTaskUpdateBody: Encodable {
    let projectId: String?
    let clearProjectId: Bool?
    let stageTitle: String?
    let dueOn: String?
    let clearDueOn: Bool?
    let claim: Bool?
    let unclaim: Bool?
    let status: String?
    let day: String
}

private struct TeamRewardCreateBody: Encodable {
    let title: String
    let note: String
    let targetKind: String
    let habitId: String?
    let targetCount: Int
    let day: String
}

private struct TeamRewardRedeemBody: Encodable {
    let day: String
    let note: String?
}

private struct HallHabitCreateBody: Encodable {
    let title: String
    let note: String
    let category: String
    let color: String
    let visibility: String
    let maxMembers: Int
    let day: String
}

private struct HallHabitUpdateBody: Encodable {
    let title: String?
    let note: String?
    let category: String?
    let color: String?
    let visibility: String?
    let maxMembers: Int?
    let day: String
}

private struct HallEchoBody: Encodable {
    let targetUserId: Int
    let day: String
}

private struct UpdateProfileBody: Encodable {
    let nickname: String
}

private struct ChangePasswordBody: Encodable {
    let currentPassword: String
    let newPassword: String
}

private struct ReviewNoteBody: Encodable {
    let note: String
}
