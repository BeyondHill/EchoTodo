import Foundation

let defaultCloudAPIBaseURL = "https://api-echotodo.pdurl.cn/api/v1"

enum WorkspaceSyncMode: String, Equatable {
    case local
    case cloud
    case migration
}

struct CloudAPIError: LocalizedError, Equatable {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

struct CloudUser: Codable, Equatable {
    let id: String
    let username: String
    let nickname: String

    func validated() throws -> CloudUser {
        guard id.range(of: "^[1-9][0-9]*$", options: .regularExpression) != nil else {
            throw WorkspaceError.invalid("账号资料格式无效，请重新登录。")
        }
        return self
    }
}

struct AuthTokens: Codable, Equatable {
    let accessToken: String
    let refreshToken: String
    let tokenType: String
    let accessExpiresAt: String
    let refreshExpiresAt: String

    func validated() throws -> AuthTokens {
        guard !accessToken.isEmpty,
              !refreshToken.isEmpty,
              tokenType == "Bearer",
              CloudDates.parse(accessExpiresAt) != nil,
              CloudDates.parse(refreshExpiresAt) != nil else {
            throw WorkspaceError.invalid("登录响应格式无效，请重新登录。")
        }
        return self
    }
}

struct CloudSession: Codable, Equatable {
    let id: String
    var user: CloudUser
    var tokens: AuthTokens

    func validated() throws -> CloudSession {
        guard !id.isEmpty else {
            throw WorkspaceError.invalid("登录缓存无法读取；本地任务未受影响。")
        }
        return CloudSession(
            id: id,
            user: try user.validated(),
            tokens: try tokens.validated()
        )
    }
}

struct RecordVersions: Codable, Equatable {
    let projects: [String: Int]
    let tasks: [String: Int]
    let habits: [String: Int]
    let rewards: [String: Int]
    let settings: Int

    init(
        projects: [String: Int],
        tasks: [String: Int],
        habits: [String: Int] = [:],
        rewards: [String: Int] = [:],
        settings: Int
    ) {
        self.projects = projects
        self.tasks = tasks
        self.habits = habits
        self.rewards = rewards
        self.settings = settings
    }

    private enum CodingKeys: String, CodingKey {
        case projects, tasks, habits, rewards, settings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.projects = try container.decode([String: Int].self, forKey: .projects)
        self.tasks = try container.decode([String: Int].self, forKey: .tasks)
        self.habits = try container.decodeIfPresent([String: Int].self, forKey: .habits) ?? [:]
        self.rewards = try container.decodeIfPresent([String: Int].self, forKey: .rewards) ?? [:]
        self.settings = try container.decode(Int.self, forKey: .settings)
    }

    func validated(against workspace: Workspace) throws -> RecordVersions {
        guard settings >= 0 else {
            throw WorkspaceError.invalid("云端设置版本无效。")
        }
        for (_, version) in projects where version < 0 {
            throw WorkspaceError.invalid("云端项目记录版本无效。")
        }
        for (_, version) in tasks where version < 0 {
            throw WorkspaceError.invalid("云端任务记录版本无效。")
        }
        for (_, version) in habits where version < 0 {
            throw WorkspaceError.invalid("云端习惯记录版本无效。")
        }
        for (_, version) in rewards where version < 0 {
            throw WorkspaceError.invalid("云端心愿奖励记录版本无效。")
        }
        for project in workspace.projects where projects[project.id] == nil {
            throw WorkspaceError.invalid("云端缺少项目记录版本，请重新读取工作区。")
        }
        for task in workspace.tasks where tasks[task.id] == nil {
            throw WorkspaceError.invalid("云端缺少任务记录版本，请重新读取工作区。")
        }
        for habit in workspace.habits where habits[habit.id] == nil {
            throw WorkspaceError.invalid("云端缺少习惯记录版本，请重新读取工作区。")
        }
        for reward in workspace.rewards where rewards[reward.id] == nil {
            throw WorkspaceError.invalid("云端缺少心愿奖励记录版本，请重新读取工作区。")
        }
        return self
    }
}

struct ServerWorkspacePayload: Codable, Equatable {
    let schemaVersion: Int
    let projects: [TodoProject]
    let tasks: [TodoTask]
    let habits: [TodoHabit]
    let rewards: [TodoReward]
    let settings: WorkspaceSettings

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, projects, tasks, habits, rewards, settings
    }

    init(workspace: Workspace) throws {
        try WorkspaceRules.validate(workspace)
        self.schemaVersion = 1
        self.projects = workspace.projects
        self.tasks = workspace.tasks
        self.habits = workspace.habits
        self.rewards = workspace.rewards
        self.settings = workspace.settings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        self.projects = try container.decode([TodoProject].self, forKey: .projects)
        self.tasks = try container.decode([TodoTask].self, forKey: .tasks)
        self.habits = try container.decodeIfPresent([TodoHabit].self, forKey: .habits) ?? []
        self.rewards = try container.decodeIfPresent([TodoReward].self, forKey: .rewards) ?? []
        self.settings = try container.decode(WorkspaceSettings.self, forKey: .settings)
    }

    func toWorkspace(revision: Int) throws -> Workspace {
        guard schemaVersion == 1 else {
            throw WorkspaceError.invalid("服务端工作区版本不受支持。")
        }
        let workspace = Workspace(
            schemaVersion: 1,
            revision: revision,
            projects: projects,
            tasks: tasks,
            habits: habits,
            rewards: rewards,
            settings: settings
        )
        try WorkspaceRules.validate(workspace)
        return workspace
    }
}

struct ServerSnapshot: Codable, Equatable {
    let serverRevision: Int
    let workspace: ServerWorkspacePayload
    let recordVersions: RecordVersions

    func validatedWorkspace() throws -> Workspace {
        guard serverRevision >= 0 else {
            throw WorkspaceError.invalid("服务端工作区版本无效。")
        }
        let domainWorkspace = try workspace.toWorkspace(revision: serverRevision)
        _ = try recordVersions.validated(against: domainWorkspace)
        return domainWorkspace
    }
}

struct RecordChange<T: Codable & Equatable>: Encodable, Equatable {
    let id: String
    let expectedVersion: Int
    let value: T?

    private enum CodingKeys: String, CodingKey {
        case id, expectedVersion, value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(expectedVersion, forKey: .expectedVersion)
        if let value {
            try container.encode(value, forKey: .value)
        } else {
            // Server contract requires explicit JSON null to soft-delete a record.
            try container.encodeNil(forKey: .value)
        }
    }
}

struct SettingsChange: Encodable, Equatable {
    let expectedVersion: Int
    let value: WorkspaceSettings
}

struct WorkspaceChanges: Encodable, Equatable {
    let projects: [RecordChange<TodoProject>]
    let tasks: [RecordChange<TodoTask>]
    let habits: [RecordChange<TodoHabit>]
    let rewards: [RecordChange<TodoReward>]
    let settings: SettingsChange?
    let expectedServerRevision: Int?

    init(
        projects: [RecordChange<TodoProject>],
        tasks: [RecordChange<TodoTask>],
        habits: [RecordChange<TodoHabit>] = [],
        rewards: [RecordChange<TodoReward>] = [],
        settings: SettingsChange?,
        expectedServerRevision: Int?
    ) {
        self.projects = projects
        self.tasks = tasks
        self.habits = habits
        self.rewards = rewards
        self.settings = settings
        self.expectedServerRevision = expectedServerRevision
    }

    var isEmpty: Bool {
        projects.isEmpty
            && tasks.isEmpty
            && habits.isEmpty
            && rewards.isEmpty
            && settings == nil
            && expectedServerRevision == nil
    }

    private enum CodingKeys: String, CodingKey {
        case projects, tasks, habits, rewards, settings, expectedServerRevision
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(projects, forKey: .projects)
        try container.encode(tasks, forKey: .tasks)
        if !habits.isEmpty {
            try container.encode(habits, forKey: .habits)
        }
        if !rewards.isEmpty {
            try container.encode(rewards, forKey: .rewards)
        }
        try container.encodeIfPresent(settings, forKey: .settings)
        try container.encodeIfPresent(expectedServerRevision, forKey: .expectedServerRevision)
    }
}

enum CloudDates {
    static func parse(_ value: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: value) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: value)
    }
}

func resolveWorkspaceSyncMode(local: Workspace, remote: ServerSnapshot?, loggedIn: Bool) -> WorkspaceSyncMode {
    guard loggedIn, let remote else { return .local }
    let hasLocalData = !local.projects.isEmpty
        || !local.tasks.isEmpty
        || !local.habits.isEmpty
        || !local.rewards.isEmpty
        || local.settings.reduceMotion
        || local.settings.dailyEntertainmentMinutes != 90
    if remote.serverRevision == 0 && hasLocalData {
        return .migration
    }
    return .cloud
}

func normalizeCloudAPIBaseURL(_ raw: String) throws -> String {
    var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.hasSuffix("/") { trimmed.removeLast() }
    guard !trimmed.isEmpty,
          let components = URLComponents(string: trimmed),
          let scheme = components.scheme?.lowercased(),
          (scheme == "http" || scheme == "https"),
          let host = components.host, !host.isEmpty else {
        throw WorkspaceError.invalid("服务器地址格式无效，请以 http:// 或 https:// 开头。")
    }
    return trimmed
}
