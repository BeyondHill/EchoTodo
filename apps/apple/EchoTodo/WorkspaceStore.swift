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
    @Published private(set) var teams: [TeamSummary] = []
    @Published private(set) var activeTeam: TeamDetail?
    @Published private(set) var myTeamTasks: [MyTeamTaskItem] = []
    @Published private(set) var myTeamProjects: [MyTeamProjectItem] = []
    @Published private(set) var teamLoading = false
    @Published private(set) var teamBusy = false
    @Published var teamError: String?
    @Published private(set) var teamNotice: String?
    @Published private(set) var hallItems: [PublicHabitSummary] = []
    @Published private(set) var myHallHabits: [PublicHabitSummary] = []
    @Published private(set) var activeHallDetail: PublicHabitDetail?
    @Published private(set) var hallLoading = false
    @Published private(set) var hallBusy = false
    @Published var hallError: String?
    @Published private(set) var hallNotice: String?
    @Published private(set) var reviewNotes: [String: String] = [:]
    @Published private(set) var echoInbox = EchoInbox()
    @Published private(set) var inboxLoading = false
    @Published var inboxError: String?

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
                Task { await refreshMyTeamTasks() }
                Task { await refreshMyTeamProjects() }
                Task { await refreshMyHallHabits() }
                Task { await refreshReviewNotes() }
                Task { await refreshEchoInbox() }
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
                clearTeams()
                clearHallSessionState()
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
        clearTeams()
        clearHallSessionState()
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

    func save(_ project: TodoProject, templateID: String? = nil) async throws {
        var next = try WorkspaceRules.upserting(project, in: workspace)
        if let templateID, templateID != "blank", !workspace.projects.contains(where: { $0.id == project.id }) {
            let now = Date()
            let starter = ProjectTemplates.instantiate(projectID: project.id, templateID: templateID)
            for item in starter {
                next = try WorkspaceRules.upserting(item, in: next, now: now)
            }
        }
        try await commit(next)
    }

    func moveTaskStatus(_ task: TodoTask, to status: TaskStatus) {
        Task {
            await perform {
                guard let current = workspace.tasks.first(where: { $0.id == task.id }) else {
                    throw WorkspaceError.invalid("任务不存在。")
                }
                guard current.status != status else { return }
                let now = Date()
                if status == .done {
                    try await commit(WorkspaceRules.completing(current.id, done: true, in: workspace, now: now))
                    TaskFeedback.completed()
                } else {
                    var next = workspace
                    if current.status == .done {
                        next = try WorkspaceRules.completing(current.id, done: false, in: next, now: now)
                    }
                    if var refreshed = next.tasks.first(where: { $0.id == current.id }) {
                        refreshed.status = status
                        refreshed.completedAt = nil
                        next = try WorkspaceRules.upserting(refreshed, in: next, now: now)
                    }
                    try await commit(next)
                }
            }
        }
    }

    // MARK: - Teams

    private func clearTeams() {
        teams = []
        activeTeam = nil
        myTeamTasks = []
        myTeamProjects = []
        teamLoading = false
        teamBusy = false
        teamError = nil
        teamNotice = nil
    }

    private func syncTeamSummary(_ summary: TeamSummary) {
        if let idx = teams.firstIndex(where: { $0.id == summary.id }) {
            teams[idx] = summary
        } else {
            teams.append(summary)
        }
    }

    func refreshMyTeamTasks() async {
        guard let sessionID = activeSessionID else {
            myTeamTasks = []
            return
        }
        do {
            let items = try await cloudClient.listMyTeamTasks(
                day: LocalDay.string(),
                expectedSessionID: sessionID
            )
            guard activeSessionID == sessionID else { return }
            myTeamTasks = items
        } catch {
            // Keep TodayView responsive if team endpoint is temporarily unreachable.
        }
    }

    func refreshMyTeamProjects() async {
        guard let sessionID = activeSessionID else {
            myTeamProjects = []
            return
        }
        do {
            let items = try await cloudClient.listMyTeamProjects(
                day: LocalDay.string(),
                expectedSessionID: sessionID
            )
            guard activeSessionID == sessionID else { return }
            myTeamProjects = items
        } catch {
            // Keep ProjectsView responsive if team endpoint is temporarily unreachable.
        }
    }

    func refreshTeams(selectTeamID: String? = nil) async {
        guard let sessionID = activeSessionID else {
            clearTeams()
            return
        }
        let today = LocalDay.string()
        teamLoading = true
        teamError = nil
        defer { if activeSessionID == sessionID { teamLoading = false } }
        do {
            let list = try await cloudClient.listTeams(day: today, expectedSessionID: sessionID)
            guard activeSessionID == sessionID else { return }
            teams = list
            let targetID = selectTeamID
                ?? (activeTeam.flatMap { cur in list.contains(where: { $0.id == cur.team.id }) ? cur.team.id : nil })
                ?? list.first?.id
            if let targetID {
                let detail = try await cloudClient.getTeamDetail(teamID: targetID, day: today, expectedSessionID: sessionID)
                guard activeSessionID == sessionID else { return }
                activeTeam = detail
            } else {
                activeTeam = nil
            }
            myTeamTasks = try await cloudClient.listMyTeamTasks(day: today, expectedSessionID: sessionID)
            myTeamProjects = try await cloudClient.listMyTeamProjects(day: today, expectedSessionID: sessionID)
        } catch {
            if activeSessionID == sessionID { teamError = error.localizedDescription }
        }
    }

    func selectTeam(_ teamID: String) async {
        guard let sessionID = activeSessionID else { return }
        teamLoading = true
        teamError = nil
        defer { if activeSessionID == sessionID { teamLoading = false } }
        do {
            let detail = try await cloudClient.getTeamDetail(
                teamID: teamID,
                day: LocalDay.string(),
                expectedSessionID: sessionID
            )
            guard activeSessionID == sessionID else { return }
            activeTeam = detail
            syncTeamSummary(detail.team)
        } catch {
            if activeSessionID == sessionID { teamError = error.localizedDescription }
        }
    }

    private func runTeamMutation(
        notice: String? = nil,
        reloadMyTasks: Bool = false,
        reloadMyProjects: Bool = false,
        action: (String, String) async throws -> TeamDetail
    ) async -> Bool {
        guard let sessionID = activeSessionID, !teamBusy else { return false }
        let today = LocalDay.string()
        teamBusy = true
        teamError = nil
        teamNotice = nil
        defer { if activeSessionID == sessionID { teamBusy = false } }
        do {
            let detail = try await action(sessionID, today)
            guard activeSessionID == sessionID else { return false }
            activeTeam = detail
            syncTeamSummary(detail.team)
            if reloadMyTasks {
                myTeamTasks = try await cloudClient.listMyTeamTasks(day: today, expectedSessionID: sessionID)
            }
            if reloadMyProjects {
                myTeamProjects = try await cloudClient.listMyTeamProjects(day: today, expectedSessionID: sessionID)
            }
            teamNotice = notice
            return true
        } catch {
            if activeSessionID == sessionID { teamError = error.localizedDescription }
            return false
        }
    }

    func createTeam(name: String, motto: String) async -> Bool {
        await runTeamMutation(notice: "小队已创建，快把邀请码发给搭子吧") { sid, day in
            try await cloudClient.createTeam(name: name, motto: motto, day: day, expectedSessionID: sid)
        }
    }

    func joinTeam(inviteCode: String) async -> Bool {
        await runTeamMutation(notice: "已加入小队", reloadMyTasks: true) { sid, day in
            try await cloudClient.joinTeam(inviteCode: inviteCode, day: day, expectedSessionID: sid)
        }
    }

    func updateTeam(teamID: String, name: String, motto: String) async -> Bool {
        await runTeamMutation(notice: "小队信息已更新") { sid, day in
            try await cloudClient.updateTeam(teamID: teamID, name: name, motto: motto, day: day, expectedSessionID: sid)
        }
    }

    func rotateTeamInviteCode(teamID: String) async -> Bool {
        await runTeamMutation(notice: "邀请码已刷新") { sid, day in
            try await cloudClient.rotateTeamInviteCode(teamID: teamID, day: day, expectedSessionID: sid)
        }
    }

    func leaveOrDeleteTeam(teamID: String, isDelete: Bool) async -> Bool {
        guard let sessionID = activeSessionID, !teamBusy else { return false }
        let today = LocalDay.string()
        teamBusy = true
        teamError = nil
        teamNotice = nil
        defer { if activeSessionID == sessionID { teamBusy = false } }
        do {
            if isDelete {
                try await cloudClient.deleteTeam(teamID: teamID, expectedSessionID: sessionID)
            } else {
                try await cloudClient.leaveTeam(teamID: teamID, expectedSessionID: sessionID)
            }
            guard activeSessionID == sessionID else { return false }
            teams.removeAll { $0.id == teamID }
            activeTeam = nil
            if let nextID = teams.first?.id {
                activeTeam = try await cloudClient.getTeamDetail(teamID: nextID, day: today, expectedSessionID: sessionID)
            }
            myTeamTasks = try await cloudClient.listMyTeamTasks(day: today, expectedSessionID: sessionID)
            myTeamProjects = try await cloudClient.listMyTeamProjects(day: today, expectedSessionID: sessionID)
            teamNotice = isDelete ? "小队已解散" : "已退出小队"
            return true
        } catch {
            if activeSessionID == sessionID { teamError = error.localizedDescription }
            return false
        }
    }

    func removeTeamMember(teamID: String, userID: String) async -> Bool {
        await runTeamMutation(notice: "已移除成员") { sid, day in
            try await cloudClient.removeTeamMember(teamID: teamID, userID: userID, day: day, expectedSessionID: sid)
        }
    }

    func createTeamHabit(teamID: String, title: String, note: String, color: HabitColor) async -> Bool {
        await runTeamMutation(notice: "已添加组队习惯") { sid, day in
            try await cloudClient.createTeamHabit(teamID: teamID, title: title, note: note, color: color, day: day, expectedSessionID: sid)
        }
    }

    func deleteTeamHabit(teamID: String, habitID: String) async -> Bool {
        await runTeamMutation { sid, day in
            try await cloudClient.deleteTeamHabit(teamID: teamID, habitID: habitID, day: day, expectedSessionID: sid)
        }
    }

    func checkInTeamHabit(teamID: String, habitID: String) async -> Bool {
        let ok = await runTeamMutation(notice: "今日小队打卡已点亮 ✨") { sid, day in
            try await cloudClient.checkInTeamHabit(teamID: teamID, habitID: habitID, day: day, expectedSessionID: sid)
        }
        if ok { TaskFeedback.completed() }
        return ok
    }

    func echoTeamHabitCheckin(teamID: String, habitID: String, targetUserID: String) async -> Bool {
        await runTeamMutation(notice: "已送出一个温暖回响 ✨") { sid, day in
            try await cloudClient.echoTeamHabitCheckin(teamID: teamID, habitID: habitID, targetUserID: targetUserID, day: day, expectedSessionID: sid)
        }
    }

    func createTeamProject(
        teamID: String,
        title: String,
        description: String = "",
        color: HabitColor = .ocean,
        startOn: String? = nil,
        dueOn: String? = nil,
        notes: String = "",
        templateID: String = "blank"
    ) async -> Bool {
        let initialTasks = ProjectTemplates.initialTeamTasks(templateID: templateID)
        return await runTeamMutation(notice: "已创建小队协作项目", reloadMyProjects: true) { sid, day in
            try await cloudClient.createTeamProject(
                teamID: teamID,
                title: title,
                description: description,
                color: color,
                startOn: startOn,
                dueOn: dueOn,
                notes: notes,
                initialTasks: initialTasks,
                day: day,
                expectedSessionID: sid
            )
        }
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
        notes: String? = nil
    ) async -> Bool {
        await runTeamMutation(notice: "协作项目已更新", reloadMyProjects: true) { sid, day in
            try await cloudClient.updateTeamProject(
                teamID: teamID,
                projectID: projectID,
                title: title,
                description: description,
                color: color,
                status: status,
                startOn: startOn,
                clearStartOn: clearStartOn,
                dueOn: dueOn,
                clearDueOn: clearDueOn,
                notes: notes,
                day: day,
                expectedSessionID: sid
            )
        }
    }

    func deleteTeamProject(teamID: String, projectID: String) async -> Bool {
        await runTeamMutation(notice: "已删除协作项目", reloadMyProjects: true) { sid, day in
            try await cloudClient.deleteTeamProject(teamID: teamID, projectID: projectID, day: day, expectedSessionID: sid)
        }
    }

    func launchCollaborativeProject(
        existingTeamID: String? = nil,
        newTeamName: String? = nil,
        title: String,
        description: String = "",
        color: HabitColor = .ocean,
        startOn: String? = nil,
        dueOn: String? = nil,
        notes: String = "",
        initialTasks: [InitialProjectTaskInput] = []
    ) async -> (teamID: String, projectID: String, inviteCode: String, teamName: String)? {
        guard let sessionID = activeSessionID, !teamBusy else { return nil }
        let today = LocalDay.string()
        teamBusy = true
        teamError = nil
        teamNotice = nil
        defer { if activeSessionID == sessionID { teamBusy = false } }
        do {
            var targetTeamID = existingTeamID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var inviteCode = ""
            var teamName = ""
            if targetTeamID.isEmpty {
                let rawName = (newTeamName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                    ? newTeamName!.trimmingCharacters(in: .whitespacesAndNewlines)
                    : title.trimmingCharacters(in: .whitespacesAndNewlines)
                let createdTeam = try await cloudClient.createTeam(
                    name: String(rawName.prefix(60)),
                    motto: "「\(title.trimmingCharacters(in: .whitespacesAndNewlines))」协作小组",
                    day: today,
                    expectedSessionID: sessionID
                )
                guard activeSessionID == sessionID else { return nil }
                targetTeamID = createdTeam.team.id
                inviteCode = createdTeam.team.inviteCode
                teamName = createdTeam.team.name
                syncTeamSummary(createdTeam.team)
            }
            let detail = try await cloudClient.createTeamProject(
                teamID: targetTeamID,
                title: title,
                description: description,
                color: color,
                startOn: startOn,
                dueOn: dueOn,
                notes: notes,
                initialTasks: initialTasks,
                day: today,
                expectedSessionID: sessionID
            )
            guard activeSessionID == sessionID else { return nil }
            activeTeam = detail
            syncTeamSummary(detail.team)
            myTeamProjects = try await cloudClient.listMyTeamProjects(day: today, expectedSessionID: sessionID)
            if inviteCode.isEmpty { inviteCode = detail.team.inviteCode }
            if teamName.isEmpty { teamName = detail.team.name }
            let createdProj = detail.projects.first { $0.title == title.trimmingCharacters(in: .whitespacesAndNewlines) } ?? detail.projects.first
            teamNotice = "协作项目已创建，邀请码：\(inviteCode)"
            return (teamID: detail.team.id, projectID: createdProj?.id ?? "", inviteCode: inviteCode, teamName: teamName)
        } catch {
            if activeSessionID == sessionID { teamError = error.localizedDescription }
            return nil
        }
    }

    func createTeamTask(
        teamID: String,
        projectID: String? = nil,
        title: String,
        stageTitle: String = "",
        scheduledOn: String? = nil,
        dueOn: String? = nil,
        assignToMe: Bool
    ) async -> Bool {
        await runTeamMutation(
            notice: "已添加共享任务",
            reloadMyTasks: assignToMe,
            reloadMyProjects: projectID != nil
        ) { sid, day in
            try await cloudClient.createTeamTask(
                teamID: teamID,
                projectID: projectID,
                title: title,
                stageTitle: stageTitle,
                scheduledOn: scheduledOn,
                dueOn: dueOn,
                assignToMe: assignToMe,
                day: day,
                expectedSessionID: sid
            )
        }
    }

    func updateTeamTask(
        teamID: String,
        taskID: String,
        claim: Bool = false,
        unclaim: Bool = false,
        status: TeamTaskStatus? = nil
    ) async -> Bool {
        let ok = await runTeamMutation(reloadMyTasks: true, reloadMyProjects: true) { sid, day in
            try await cloudClient.updateTeamTask(teamID: teamID, taskID: taskID, claim: claim, unclaim: unclaim, status: status, day: day, expectedSessionID: sid)
        }
        if ok && status == .done { TaskFeedback.completed() }
        return ok
    }

    func deleteTeamTask(teamID: String, taskID: String) async -> Bool {
        await runTeamMutation(reloadMyTasks: true, reloadMyProjects: true) { sid, day in
            try await cloudClient.deleteTeamTask(teamID: teamID, taskID: taskID, day: day, expectedSessionID: sid)
        }
    }

    func createTeamReward(teamID: String, title: String, note: String, targetKind: TeamRewardTargetKind, habitID: String?, targetCount: Int) async -> Bool {
        await runTeamMutation(notice: "已设定小队共同心愿") { sid, day in
            try await cloudClient.createTeamReward(teamID: teamID, title: title, note: note, targetKind: targetKind, habitID: habitID, targetCount: targetCount, day: day, expectedSessionID: sid)
        }
    }

    func redeemTeamReward(teamID: String, rewardID: String, note: String?) async -> Bool {
        let ok = await runTeamMutation(notice: "全队心愿已兑现 ✨") { sid, day in
            try await cloudClient.redeemTeamReward(teamID: teamID, rewardID: rewardID, day: day, note: note, expectedSessionID: sid)
        }
        if ok { TaskFeedback.completed() }
        return ok
    }

    func deleteTeamReward(teamID: String, rewardID: String) async -> Bool {
        await runTeamMutation { sid, day in
            try await cloudClient.deleteTeamReward(teamID: teamID, rewardID: rewardID, day: day, expectedSessionID: sid)
        }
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

    // MARK: - Public Habit Hall

    private func clearHallSessionState() {
        myHallHabits = []
        activeHallDetail = nil
        hallError = nil
        hallNotice = nil
        reviewNotes = [:]
        echoInbox = EchoInbox()
        inboxError = nil
    }

    func closeHallDetail() {
        activeHallDetail = nil
    }

    private func syncHallSummary(_ summary: PublicHabitSummary) {
        if summary.isPublic {
            if let idx = hallItems.firstIndex(where: { $0.id == summary.id }) {
                hallItems[idx] = summary
            } else {
                hallItems.insert(summary, at: 0)
            }
        } else {
            hallItems.removeAll { $0.id == summary.id }
        }
        if summary.joined {
            if let idx = myHallHabits.firstIndex(where: { $0.id == summary.id }) {
                myHallHabits[idx] = summary
            } else {
                myHallHabits.insert(summary, at: 0)
            }
        } else {
            myHallHabits.removeAll { $0.id == summary.id }
        }
    }

    func refreshHabitHall(
        day: String = LocalDay.string(),
        category: String = "",
        query: String = "",
        sort: String = "active",
        joinedOnly: Bool = false
    ) async {
        hallLoading = true
        hallError = nil
        defer { hallLoading = false }
        do {
            hallItems = try await cloudClient.listHabitHall(
                day: day,
                category: category,
                query: query,
                sort: sort,
                joinedOnly: joinedOnly
            )
            if isLoggedIn {
                await refreshMyHallHabits(day: day)
            }
        } catch {
            hallError = error.localizedDescription
        }
    }

    func refreshMyHallHabits(day: String = LocalDay.string()) async {
        guard let sid = activeSessionID, isLoggedIn else {
            myHallHabits = []
            return
        }
        do {
            let list = try await cloudClient.listMyHallHabits(day: day, expectedSessionID: sid)
            guard activeSessionID == sid else { return }
            myHallHabits = list
        } catch {
            // Keep Today/Habits responsive when offline.
        }
    }

    func openHallHabitDetail(_ habitID: String, day: String = LocalDay.string()) async {
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            let detail = try await cloudClient.getHabitHallDetail(habitID: habitID, day: day)
            activeHallDetail = detail
            syncHallSummary(detail.habit)
        } catch {
            hallError = error.localizedDescription
        }
    }

    func createHallHabit(
        title: String,
        note: String,
        category: PublicHabitCategory,
        color: HabitColor,
        maxMembers: Int,
        day: String = LocalDay.string()
    ) async throws {
        guard let sid = activeSessionID else {
            throw WorkspaceError.invalid("发布到打卡大厅需要先登录云端账号。")
        }
        hallBusy = true
        hallError = nil
        hallNotice = nil
        defer { hallBusy = false }
        let detail = try await cloudClient.createHallHabit(
            title: title,
            note: note,
            category: category,
            color: color,
            visibility: .public,
            maxMembers: maxMembers,
            day: day,
            expectedSessionID: sid
        )
        syncHallSummary(detail.habit)
        hallNotice = "已发布到打卡大厅，大家可以直接加入啦。"
    }

    func joinHallHabit(_ habitID: String, day: String = LocalDay.string()) async {
        guard let sid = activeSessionID else {
            hallError = "请先登录云端账号再加入公开打卡。"
            return
        }
        hallBusy = true
        hallError = nil
        hallNotice = nil
        defer { hallBusy = false }
        do {
            let detail = try await cloudClient.joinHallHabit(habitID: habitID, day: day, expectedSessionID: sid)
            syncHallSummary(detail.habit)
            if activeHallDetail?.habit.id == habitID { activeHallDetail = detail }
            hallNotice = "已加入「\(detail.habit.title)」。"
        } catch {
            hallError = error.localizedDescription
        }
    }

    func leaveHallHabit(_ habitID: String) async {
        guard let sid = activeSessionID else { return }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            try await cloudClient.leaveHallHabit(habitID: habitID, expectedSessionID: sid)
            myHallHabits.removeAll { $0.id == habitID }
            if activeHallDetail?.habit.id == habitID { activeHallDetail = nil }
            await refreshHabitHall()
            hallNotice = "已退出该公开打卡。"
        } catch {
            hallError = error.localizedDescription
        }
    }

    func toggleHallHabitVisibility(_ habit: PublicHabitSummary, day: String = LocalDay.string()) async {
        guard let sid = activeSessionID else { return }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            let next: PublicHabitVisibility = habit.isPublic ? .private : .public
            let detail = try await cloudClient.updateHallHabitVisibility(
                habitID: habit.id,
                visibility: next,
                day: day,
                expectedSessionID: sid
            )
            syncHallSummary(detail.habit)
            if activeHallDetail?.habit.id == habit.id { activeHallDetail = detail }
            hallNotice = next == .private ? "已设为不公开。" : "已重新公开到打卡大厅。"
        } catch {
            hallError = error.localizedDescription
        }
    }

    func deleteHallHabit(_ habitID: String) async {
        guard let sid = activeSessionID else { return }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            try await cloudClient.deleteHallHabit(habitID: habitID, expectedSessionID: sid)
            hallItems.removeAll { $0.id == habitID }
            myHallHabits.removeAll { $0.id == habitID }
            if activeHallDetail?.habit.id == habitID { activeHallDetail = nil }
            hallNotice = "已删除该公开打卡。"
        } catch {
            hallError = error.localizedDescription
        }
    }

    func checkInHallHabit(_ habitID: String, day: String = LocalDay.string()) async {
        guard let sid = activeSessionID else {
            hallError = "请先登录云端账号。"
            return
        }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            let detail = try await cloudClient.checkInHallHabit(habitID: habitID, day: day, expectedSessionID: sid)
            syncHallSummary(detail.habit)
            if activeHallDetail?.habit.id == habitID { activeHallDetail = detail }
            hallNotice = "已点亮今日「\(detail.habit.title)」。"
            TaskFeedback.completed()
        } catch {
            hallError = error.localizedDescription
        }
    }

    func echoHallParticipant(habitID: String, targetUserID: Int, day: String = LocalDay.string()) async {
        guard let sid = activeSessionID else { return }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            let detail = try await cloudClient.echoHallHabitCheckin(
                habitID: habitID,
                targetUserID: targetUserID,
                day: day,
                expectedSessionID: sid
            )
            syncHallSummary(detail.habit)
            activeHallDetail = detail
        } catch {
            hallError = error.localizedDescription
        }
    }

    func updateHallHabit(
        _ habitID: String,
        title: String,
        note: String,
        category: PublicHabitCategory,
        color: HabitColor,
        maxMembers: Int,
        day: String = LocalDay.string()
    ) async -> Bool {
        guard let sid = activeSessionID else { return false }
        hallBusy = true
        hallError = nil
        defer { hallBusy = false }
        do {
            let detail = try await cloudClient.updateHallHabit(
                habitID: habitID,
                title: title,
                note: note,
                category: category,
                color: color,
                maxMembers: maxMembers,
                day: day,
                expectedSessionID: sid
            )
            syncHallSummary(detail.habit)
            if activeHallDetail?.habit.id == habitID { activeHallDetail = detail }
            hallNotice = "已更新公开打卡设置。"
            return true
        } catch {
            hallError = error.localizedDescription
            return false
        }
    }

    func updateNickname(_ nickname: String) async -> Bool {
        guard let sid = activeSessionID, !authBusy else { return false }
        authBusy = true
        authError = nil
        defer { authBusy = false }
        do {
            let updated = try await cloudClient.updateProfile(
                nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                expectedSessionID: sid
            )
            currentUser = updated
            syncNotice = "昵称已更新，小队与打卡大厅已同步。"
            return true
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func changePassword(current: String, next: String) async -> Bool {
        guard let sid = activeSessionID, !authBusy else { return false }
        authBusy = true
        authError = nil
        defer { authBusy = false }
        do {
            try await cloudClient.changePassword(
                currentPassword: current,
                newPassword: next,
                expectedSessionID: sid
            )
            syncNotice = "密码已修改，下次登录请使用新密码。"
            return true
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func refreshReviewNotes() async {
        guard let sid = activeSessionID, isLoggedIn else {
            reviewNotes = [:]
            return
        }
        do {
            let notes = try await cloudClient.listReviewNotes(expectedSessionID: sid)
            guard activeSessionID == sid else { return }
            reviewNotes = notes
        } catch {
            // Keep view smooth when offline.
        }
    }

    func saveReviewNote(day: String, note: String) async -> Bool {
        guard let sid = activeSessionID, isLoggedIn else { return false }
        do {
            try await cloudClient.saveReviewNote(day: day, note: note, expectedSessionID: sid)
            guard activeSessionID == sid else { return false }
            if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                reviewNotes.removeValue(forKey: day)
            } else {
                reviewNotes[day] = note
            }
            return true
        } catch {
            operationError = error.localizedDescription
            return false
        }
    }

    func refreshEchoInbox(day: String = LocalDay.string()) async {
        guard let sid = activeSessionID, isLoggedIn else {
            echoInbox = EchoInbox()
            return
        }
        inboxLoading = true
        inboxError = nil
        defer { inboxLoading = false }
        do {
            let inbox = try await cloudClient.getEchoInbox(day: day, expectedSessionID: sid)
            guard activeSessionID == sid else { return }
            echoInbox = inbox
        } catch {
            inboxError = error.localizedDescription
        }
    }
}

extension Color {
    static var echotodoGreen: Color { NotebookTheme.accent }
}
