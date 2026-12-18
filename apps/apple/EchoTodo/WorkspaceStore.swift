import SwiftUI

struct PendingCloudMigration: Equatable {
    let local: Workspace
    let remote: ServerSnapshot
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var workspace = Workspace()
    @Published private(set) var isReady = false
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var isSyncing = false
    @Published private(set) var authBusy = false
    @Published private(set) var loadError: String?
    @Published private(set) var lastSavedAt: Date?
    @Published var operationError: String?
    @Published var authError: String?
    @Published private(set) var syncNotice: String?
    @Published private(set) var dateRefresh = Date()
    @Published private(set) var syncMode: WorkspaceSyncMode = .local
    @Published private(set) var currentUser: CloudUser?
    @Published private(set) var apiBaseURL: String
    @Published private(set) var hasConflict = false
    @Published private(set) var pendingMigration: PendingCloudMigration?

    private var repository: WorkspaceRepository?
    private let cloudClient: CloudClient
    private var activeSessionID: String?
    private var loadedSessionID: String?
    private var cloudSnapshot: (sessionID: String, snapshot: ServerSnapshot)?
    private var loadGeneration = 0
    private var syncTimer: Timer?

    init() {
        let storage = KeychainCloudSessionStorage()
        self.apiBaseURL = storage.baseURL
        if let existing = storage.readSession() {
            self.currentUser = existing.user
            self.activeSessionID = existing.id
        }
        self.cloudClient = CloudClient(storage: storage)
        startSyncTimer()
        Task { await reload() }
    }

    var isLoggedIn: Bool { currentUser != nil && activeSessionID != nil }
    var isCloudMode: Bool { syncMode == .cloud }

    func refreshDate() {
        dateRefresh = Date()
        Task { await syncFromCloud() }
    }

    func reload() async {
        guard !isSaving else { return }
        loadGeneration += 1
        let generation = loadGeneration
        isLoading = true
        loadError = nil
        defer {
            if loadGeneration == generation {
                isLoading = false
            }
        }
        do {
            let repo = try ensureRepository()
            var session = await cloudClient.currentSession()
            if session != nil {
                do {
                    session = try await cloudClient.restore()
                } catch let error as CloudAPIError where error.status == 401 {
                    session = nil
                    authError = error.message
                }
            }
            guard loadGeneration == generation else { return }
            currentUser = session?.user
            activeSessionID = session?.id

            if let session {
                let remote = try await cloudClient.getWorkspace(expectedSessionID: session.id)
                guard loadGeneration == generation, activeSessionID == session.id else { return }
                var local: Workspace?
                var localReadError: String?
                if remote.serverRevision == 0 {
                    do {
                        try repo.load()
                        local = repo.workspace
                    } catch {
                        localReadError = error.localizedDescription
                    }
                    guard loadGeneration == generation, activeSessionID == session.id else { return }
                }
                if let local, resolveWorkspaceSyncMode(local: local, remote: remote, loggedIn: true) == .migration {
                    workspace = local
                    syncMode = .migration
                    pendingMigration = PendingCloudMigration(local: local, remote: remote)
                    cloudSnapshot = nil
                    hasConflict = false
                    syncNotice = "检测到本机记录，请先确认是否迁移到云端。"
                } else {
                    try applyCloudSnapshot(remote, sessionID: session.id)
                    syncNotice = localReadError == nil
                        ? "已从云端同步。"
                        : "已读取云端；本机记录未迁移（\(localReadError!)）。"
                }
                loadedSessionID = session.id
                isReady = true
                loadError = nil
            } else {
                try repo.load()
                guard loadGeneration == generation, activeSessionID == nil else { return }
                workspace = repo.workspace
                syncMode = .local
                pendingMigration = nil
                cloudSnapshot = nil
                hasConflict = false
                loadedSessionID = nil
                syncNotice = nil
                isReady = true
                loadError = nil
            }
        } catch {
            guard loadGeneration == generation else { return }
            let message = error.localizedDescription
            if loadedSessionID != activeSessionID || !isReady {
                isReady = false
                loadError = activeSessionID == nil
                    ? "无法读取本地数据，未覆盖原文件。\n\(message)"
                    : "无法读取云端工作区。\n\(message)"
            } else {
                operationError = message
            }
        }
    }

    func syncFromCloud() async {
        guard isReady, !isLoading, !isSaving, !isSyncing, !hasConflict,
              syncMode == .cloud,
              let sessionID = activeSessionID,
              loadedSessionID == sessionID else {
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let remote = try await cloudClient.getWorkspace(expectedSessionID: sessionID)
            guard !isLoading, !isSaving, !hasConflict, activeSessionID == sessionID else { return }
            try applyCloudSnapshot(remote, sessionID: sessionID)
            syncNotice = "已同步云端最新记录。"
        } catch let error as CloudAPIError where error.status == 401 {
            if await cloudClient.currentSession() == nil {
                authError = error.message
                await reload()
            }
        } catch {
            if activeSessionID == sessionID {
                syncNotice = error.localizedDescription
            }
        }
    }

    func login(username: String, password: String) async -> Bool {
        guard !authBusy else { return false }
        authBusy = true
        authError = nil
        defer { authBusy = false }
        do {
            let session = try await cloudClient.login(
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            currentUser = session.user
            activeSessionID = session.id
            syncNotice = "已登录，正在读取云端工作区…"
            await reload()
            return loadError == nil
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func register(username: String, password: String, nickname: String) async -> Bool {
        guard !authBusy else { return false }
        authBusy = true
        authError = nil
        defer { authBusy = false }
        do {
            let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
            try await cloudClient.register(
                username: trimmedUser,
                password: password,
                nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            let session = try await cloudClient.login(username: trimmedUser, password: password)
            currentUser = session.user
            activeSessionID = session.id
            syncNotice = "账号已创建并登录，正在读取云端工作区…"
            await reload()
            return loadError == nil
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func logout() async {
        guard !authBusy else { return }
        authBusy = true
        authError = nil
        let previousSession = activeSessionID
        do {
            if let previousSession {
                try? await cloudClient.logout(expectedSessionID: previousSession)
            }
        }
        currentUser = nil
        activeSessionID = nil
        cloudSnapshot = nil
        pendingMigration = nil
        hasConflict = false
        syncNotice = "已退出登录，恢复为本机工作区。"
        authBusy = false
        await reload()
    }

    func updateAPIBaseURL(_ raw: String) async -> Bool {
        guard !authBusy, !isSaving else { return false }
        authBusy = true
        authError = nil
        defer { authBusy = false }
        do {
            try await cloudClient.setBaseURL(raw)
            apiBaseURL = await cloudClient.currentBaseURL()
            currentUser = nil
            activeSessionID = nil
            cloudSnapshot = nil
            pendingMigration = nil
            hasConflict = false
            syncNotice = "已更新服务器地址。"
            await reload()
            return true
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func migrateLocalToCloud() async -> Bool {
        guard !isSaving, let pending = pendingMigration, let sessionID = activeSessionID else {
            authError = "没有待迁移的本地工作区，请重新读取。"
            return false
        }
        isSaving = true
        authError = nil
        defer { isSaving = false }
        do {
            let repo = try ensureRepository()
            try repo.backupForMigration(expectedRevision: pending.local.revision)
            guard activeSessionID == sessionID else {
                throw CloudAPIError(status: 401, message: "登录账号已变化，迁移已停止。")
            }
            let snapshot = try await cloudClient.importWorkspace(
                pending.local,
                expectedServerRevision: pending.remote.serverRevision,
                expectedSessionID: sessionID
            )
            guard activeSessionID == sessionID else {
                throw CloudAPIError(status: 401, message: "登录账号已变化，请重新读取工作区。")
            }
            try applyCloudSnapshot(snapshot, sessionID: sessionID)
            lastSavedAt = Date()
            syncNotice = "本机记录已备份并迁移到云端，本机游客副本仍保留。"
            return true
        } catch {
            if activeSessionID == sessionID {
                authError = error.localizedDescription
                syncNotice = "迁移未完成，本地记录仍保留。"
            }
            return false
        }
    }

    func useCloudWorkspace() async -> Bool {
        guard !isSaving, let pending = pendingMigration, let sessionID = activeSessionID else {
            authError = "没有待处理的迁移，请重新读取。"
            return false
        }
        isSaving = true
        authError = nil
        defer { isSaving = false }
        do {
            let repo = try ensureRepository()
            try repo.backupForMigration(expectedRevision: pending.local.revision)
            guard activeSessionID == sessionID else {
                throw CloudAPIError(status: 401, message: "登录账号已变化，切换已停止。")
            }
            var remote = try await cloudClient.getWorkspace(expectedSessionID: sessionID)
            guard activeSessionID == sessionID else {
                throw CloudAPIError(status: 401, message: "登录账号已变化，切换已停止。")
            }
            if remote.serverRevision == 0 {
                let empty = try remote.validatedWorkspace()
                remote = try await cloudClient.importWorkspace(
                    empty,
                    expectedServerRevision: 0,
                    expectedSessionID: sessionID
                )
            }
            try applyCloudSnapshot(remote, sessionID: sessionID)
            lastSavedAt = Date()
            syncNotice = "已切换到云端工作区，本机记录与备份仍保留。"
            return true
        } catch {
            if activeSessionID == sessionID {
                authError = error.localizedDescription
            }
            return false
        }
    }

    func save(_ task: TodoTask) async throws {
        try await commit(WorkspaceRules.upserting(task, in: workspace))
    }

    func save(_ project: TodoProject) async throws {
        try await commit(WorkspaceRules.upserting(project, in: workspace))
    }

    func save(_ habit: TodoHabit) async throws {
        try await commit(HabitRules.upserting(habit, in: workspace))
    }

    func deleteHabit(_ id: String) async throws {
        try await commit(HabitRules.deleting(id, in: workspace))
    }

    func save(_ reward: TodoReward) async throws {
        try await commit(RewardRules.upserting(reward, in: workspace))
    }

    func redeemReward(_ id: String, note: String? = nil) async throws {
        let today = LocalDay.string()
        try await commit(RewardRules.redeeming(rewardID: id, on: today, note: note, in: workspace))
        TaskFeedback.completed()
    }

    func deleteReward(_ id: String) async throws {
        try await commit(RewardRules.deleting(id, in: workspace))
    }

    func checkInHabit(_ habit: TodoHabit, on day: String) {
        let today = LocalDay.string()
        guard !HabitRules.isChecked(habit, on: day) else { return }
        Task {
            await perform {
                try await commit(
                    HabitRules.checkingIn(habitID: habit.id, on: day, today: today, in: workspace)
                )
                TaskFeedback.completed()
            }
        }
    }

    func toggle(_ task: TodoTask) {
        Task {
            await perform {
                guard let current = workspace.tasks.first(where: { $0.id == task.id }) else {
                    throw WorkspaceError.invalid("任务不存在。")
                }
                let done = current.status != .done
                try await commit(WorkspaceRules.completing(current.id, done: done, in: workspace))
                if done { TaskFeedback.completed() }
            }
        }
    }

    func setReduceMotion(_ enabled: Bool) async throws {
        var candidate = workspace
        candidate.settings.reduceMotion = enabled
        try await commit(candidate)
    }

    func schedule(_ task: TodoTask, on day: String?) {
        Task {
            await perform {
                guard var current = workspace.tasks.first(where: { $0.id == task.id }) else {
                    throw WorkspaceError.invalid("任务不存在。")
                }
                current.scheduledOn = day
                try await save(current)
            }
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        do { try await action() }
        catch { operationError = error.localizedDescription }
    }

    private func ensureRepository() throws -> WorkspaceRepository {
        if let repository { return repository }
        let created = WorkspaceRepository(persistence: try FileWorkspacePersistence.applicationDefault())
        repository = created
        return created
    }

    private func applyCloudSnapshot(_ snapshot: ServerSnapshot, sessionID: String) throws {
        let validated = try snapshot.validatedWorkspace()
        workspace = validated
        cloudSnapshot = (sessionID: sessionID, snapshot: snapshot)
        syncMode = .cloud
        pendingMigration = nil
        hasConflict = false
    }

    private func startSyncTimer() {
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncFromCloud()
            }
        }
    }

    private func commit(_ candidate: Workspace) async throws {
        guard isReady, !isLoading, loadedSessionID == activeSessionID else {
            throw WorkspaceError.invalid("数据尚未读取成功，请先重试读取。")
        }
        guard !isSaving else {
            throw WorkspaceError.invalid("正在保存中，请稍候。")
        }
        if syncMode == .migration {
            throw WorkspaceError.invalid("请先在设置中完成首次本地记录迁移。")
        }
        if hasConflict {
            throw WorkspaceError.invalid("云端已有更新，请先刷新云端数据并核对后再保存。")
        }
        let sessionID = activeSessionID
        isSaving = true
        defer { isSaving = false }
        try WorkspaceRules.validate(candidate)
        if syncMode == .cloud {
            guard let sessionID,
                  let ctx = cloudSnapshot,
                  ctx.sessionID == sessionID else {
                throw WorkspaceError.invalid("云端缺少当前记录版本，请重新读取工作区后保存。")
            }
            let changes = try CloudChangesBuilder.build(
                current: workspace,
                candidate: candidate,
                recordVersions: ctx.snapshot.recordVersions
            )
            guard !changes.isEmpty else { return }
            do {
                let updated = try await cloudClient.applyWorkspaceChanges(
                    changes,
                    expectedSessionID: sessionID
                )
                guard activeSessionID == sessionID else {
                    throw CloudAPIError(status: 401, message: "登录账号已变化，请重新读取工作区。")
                }
                try applyCloudSnapshot(updated, sessionID: sessionID)
                lastSavedAt = Date()
                syncNotice = "已保存到云端。"
            } catch let error as CloudAPIError {
                if error.status == 409 { hasConflict = true }
                throw WorkspaceError.invalid("修改尚未保存。\n\(error.message)")
            } catch {
                throw WorkspaceError.invalid("修改尚未保存。\n\(error.localizedDescription)")
            }
        } else {
            let repo = try ensureRepository()
            do { try repo.commit(candidate) }
            catch { throw WorkspaceError.invalid("修改尚未保存。\n\(error.localizedDescription)") }
            workspace = repo.workspace
            lastSavedAt = Date()
        }
    }
}

extension Color {
    static var echotodoGreen: Color { NotebookTheme.accent }
}
