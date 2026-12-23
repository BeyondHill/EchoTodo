import Foundation

enum TeamRole: String, Codable, Equatable {
    case owner
    case member
}

enum TeamTaskStatus: String, Codable, Equatable {
    case todo
    case doing
    case done
}

enum TeamRewardTargetKind: String, Codable, CaseIterable, Equatable {
    case habitCheckins = "habit_checkins"
    case tasksDone = "tasks_done"

    var label: String {
        switch self {
        case .habitCheckins: return "全队累计打卡人次"
        case .tasksDone: return "共享任务完成件数"
        }
    }
}

struct TeamSummary: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let motto: String
    let inviteCode: String
    let myRole: TeamRole
    let memberCount: Int
    let checkedInTodayCount: Int
    let pendingTaskCount: Int
    let unlockedRewardCount: Int

    var isOwner: Bool { myRole == .owner }
}

struct TeamMember: Codable, Equatable, Identifiable {
    var id: String { userId }
    let userId: String
    let username: String
    let nickname: String
    let role: TeamRole
    let joinedAt: String

    var displayName: String {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? username : trimmed
    }

    var isOwner: Bool { role == .owner }
}

struct TeamHabitCheckin: Codable, Equatable, Identifiable {
    var id: String { "\(userId)-\(day)" }
    let userId: String
    let username: String
    let nickname: String
    let day: String
    let echoCount: Int
    let echoedByMe: Bool

    var displayName: String {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? username : trimmed
    }
}

struct TeamHabit: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let note: String
    let color: HabitColor
    let status: String
    let createdBy: String
    let totalCheckins: Int
    let myCheckedToday: Bool
    let myTotalDays: Int
    let todayCheckins: [TeamHabitCheckin]
}

struct InitialProjectTaskInput: Encodable, Equatable {
    let title: String
    let stageTitle: String
    let status: String?
    let dueOn: String?

    init(title: String, stageTitle: String, status: String? = nil, dueOn: String? = nil) {
        self.title = title
        self.stageTitle = stageTitle
        self.status = status
        self.dueOn = dueOn
    }
}

struct TeamProject: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let description: String
    let color: HabitColor
    let status: ProjectStatus
    let startOn: String?
    let dueOn: String?
    let notes: String
    let createdBy: String
    let totalTasks: Int
    let doingTasks: Int
    let doneTasks: Int
    let overdueTasks: Int

    var ratio: Double {
        guard totalTasks > 0 else { return status == .completed ? 1.0 : 0.0 }
        return min(1.0, Double(doneTasks) / Double(totalTasks))
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, description, color, status, startOn, dueOn, notes, createdBy, totalTasks, doingTasks, doneTasks, overdueTasks
    }

    init(
        id: String,
        title: String,
        description: String = "",
        color: HabitColor = .ocean,
        status: ProjectStatus = .active,
        startOn: String? = nil,
        dueOn: String? = nil,
        notes: String = "",
        createdBy: String = "",
        totalTasks: Int = 0,
        doingTasks: Int = 0,
        doneTasks: Int = 0,
        overdueTasks: Int = 0
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.color = color
        self.status = status
        self.startOn = startOn
        self.dueOn = dueOn
        self.notes = notes
        self.createdBy = createdBy
        self.totalTasks = totalTasks
        self.doingTasks = doingTasks
        self.doneTasks = doneTasks
        self.overdueTasks = overdueTasks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        color = try c.decodeIfPresent(HabitColor.self, forKey: .color) ?? .ocean
        status = try c.decodeIfPresent(ProjectStatus.self, forKey: .status) ?? .active
        startOn = try c.decodeIfPresent(String.self, forKey: .startOn)
        dueOn = try c.decodeIfPresent(String.self, forKey: .dueOn)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        createdBy = try c.decodeIfPresent(String.self, forKey: .createdBy) ?? ""
        totalTasks = try c.decodeIfPresent(Int.self, forKey: .totalTasks) ?? 0
        doingTasks = try c.decodeIfPresent(Int.self, forKey: .doingTasks) ?? 0
        doneTasks = try c.decodeIfPresent(Int.self, forKey: .doneTasks) ?? 0
        overdueTasks = try c.decodeIfPresent(Int.self, forKey: .overdueTasks) ?? 0
    }
}

struct MyTeamProjectItem: Codable, Equatable, Identifiable {
    var id: String { "\(teamId)-\(project.id)" }
    let teamId: String
    let teamName: String
    let project: TeamProject
}

struct TeamTask: Codable, Equatable, Identifiable {
    let id: String
    let projectId: String?
    let projectTitle: String?
    let title: String
    let note: String
    let stageTitle: String
    let status: TeamTaskStatus
    let scheduledOn: String?
    let dueOn: String?
    let assigneeUserId: String?
    let assigneeName: String?
    let completedByUserId: String?
    let completedByName: String?
    let completedAt: String?
    let createdBy: String
    let version: Int

    var isDone: Bool { status == .done }
    var isDoing: Bool { status == .doing }

    private enum CodingKeys: String, CodingKey {
        case id, projectId, projectTitle, title, note, stageTitle, status, scheduledOn, dueOn, assigneeUserId, assigneeName, completedByUserId, completedByName, completedAt, createdBy, version
    }

    init(
        id: String,
        projectId: String? = nil,
        projectTitle: String? = nil,
        title: String,
        note: String = "",
        stageTitle: String = "",
        status: TeamTaskStatus = .todo,
        scheduledOn: String? = nil,
        dueOn: String? = nil,
        assigneeUserId: String? = nil,
        assigneeName: String? = nil,
        completedByUserId: String? = nil,
        completedByName: String? = nil,
        completedAt: String? = nil,
        createdBy: String = "",
        version: Int = 1
    ) {
        self.id = id
        self.projectId = projectId
        self.projectTitle = projectTitle
        self.title = title
        self.note = note
        self.stageTitle = stageTitle
        self.status = status
        self.scheduledOn = scheduledOn
        self.dueOn = dueOn
        self.assigneeUserId = assigneeUserId
        self.assigneeName = assigneeName
        self.completedByUserId = completedByUserId
        self.completedByName = completedByName
        self.completedAt = completedAt
        self.createdBy = createdBy
        self.version = version
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        projectId = try c.decodeIfPresent(String.self, forKey: .projectId)
        projectTitle = try c.decodeIfPresent(String.self, forKey: .projectTitle)
        title = try c.decode(String.self, forKey: .title)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        stageTitle = try c.decodeIfPresent(String.self, forKey: .stageTitle) ?? ""
        status = try c.decodeIfPresent(TeamTaskStatus.self, forKey: .status) ?? .todo
        scheduledOn = try c.decodeIfPresent(String.self, forKey: .scheduledOn)
        dueOn = try c.decodeIfPresent(String.self, forKey: .dueOn)
        assigneeUserId = try c.decodeIfPresent(String.self, forKey: .assigneeUserId)
        assigneeName = try c.decodeIfPresent(String.self, forKey: .assigneeName)
        completedByUserId = try c.decodeIfPresent(String.self, forKey: .completedByUserId)
        completedByName = try c.decodeIfPresent(String.self, forKey: .completedByName)
        completedAt = try c.decodeIfPresent(String.self, forKey: .completedAt)
        createdBy = try c.decodeIfPresent(String.self, forKey: .createdBy) ?? ""
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
    }
}

struct TeamReward: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let note: String
    let targetKind: TeamRewardTargetKind
    let habitId: String?
    let targetCount: Int
    let currentCount: Int
    let unlocked: Bool
    let status: String
    let redeemedOn: String?
    let redeemedByName: String?
    let createdBy: String

    var isRedeemed: Bool { status == "redeemed" }
    var ratio: Double {
        guard targetCount > 0 else { return 0 }
        return min(1.0, Double(currentCount) / Double(targetCount))
    }
}

struct TeamEchoEvent: Codable, Equatable, Identifiable {
    let id: String
    let kind: String
    let actorUserId: String
    let actorName: String
    let message: String
    let createdAt: String
}

struct TeamDetail: Codable, Equatable {
    let team: TeamSummary
    let day: String
    let members: [TeamMember]
    let habits: [TeamHabit]
    let projects: [TeamProject]
    let tasks: [TeamTask]
    let rewards: [TeamReward]
    let echoes: [TeamEchoEvent]

    private enum CodingKeys: String, CodingKey {
        case team, day, members, habits, projects, tasks, rewards, echoes
    }

    init(
        team: TeamSummary,
        day: String,
        members: [TeamMember],
        habits: [TeamHabit],
        projects: [TeamProject] = [],
        tasks: [TeamTask],
        rewards: [TeamReward],
        echoes: [TeamEchoEvent]
    ) {
        self.team = team
        self.day = day
        self.members = members
        self.habits = habits
        self.projects = projects
        self.tasks = tasks
        self.rewards = rewards
        self.echoes = echoes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        team = try c.decode(TeamSummary.self, forKey: .team)
        day = try c.decode(String.self, forKey: .day)
        members = try c.decodeIfPresent([TeamMember].self, forKey: .members) ?? []
        habits = try c.decodeIfPresent([TeamHabit].self, forKey: .habits) ?? []
        projects = try c.decodeIfPresent([TeamProject].self, forKey: .projects) ?? []
        tasks = try c.decodeIfPresent([TeamTask].self, forKey: .tasks) ?? []
        rewards = try c.decodeIfPresent([TeamReward].self, forKey: .rewards) ?? []
        echoes = try c.decodeIfPresent([TeamEchoEvent].self, forKey: .echoes) ?? []
    }
}

struct MyTeamTaskItem: Codable, Equatable, Identifiable {
    var id: String { "\(teamId)-\(task.id)" }
    let teamId: String
    let teamName: String
    let task: TeamTask
}

struct TeamListPayload: Decodable {
    let teams: [TeamSummary]
}

struct MyTeamTasksPayload: Decodable {
    let items: [MyTeamTaskItem]
}

struct MyTeamProjectsPayload: Decodable {
    let items: [MyTeamProjectItem]
}
