import Foundation

enum TaskStatus: String, Codable, CaseIterable {
    case todo, doing, done
    var label: String {
        switch self { case .todo: return "待办"; case .doing: return "进行中"; case .done: return "已完成" }
    }
}

enum TaskKind: String, Codable, CaseIterable {
    case task, stage
    var label: String { self == .task ? "普通任务" : "总任务" }
}

enum TaskCategory: String, Codable, CaseIterable {
    case work, study, life, entertainment
    var label: String {
        switch self {
        case .work: return "工作"
        case .study: return "学习"
        case .life: return "生活"
        case .entertainment: return "娱乐"
        }
    }
}

enum ProjectStatus: String, Codable, CaseIterable {
    case active, paused, completed, archived
    var label: String {
        switch self {
        case .active: return "进行中"
        case .paused: return "暂歇"
        case .completed: return "已完成"
        case .archived: return "已归档"
        }
    }
}

enum ProjectBuilding: String, Codable, CaseIterable {
    case house, lighthouse, garden
    var label: String {
        switch self { case .house: return "小屋"; case .lighthouse: return "灯塔"; case .garden: return "花园" }
    }
}

public enum HabitColor: String, Codable, CaseIterable, Sendable {
    case ocean, amber, terracotta, sage, lavender
    public var label: String {
        switch self {
        case .ocean: return "海盐蓝"
        case .amber: return "暖琥珀"
        case .terracotta: return "陶土橘"
        case .sage: return "鼠尾草绿"
        case .lavender: return "丁香紫"
        }
    }
}

enum HabitFrequency: String, Codable, CaseIterable {
    case daily, weekdays, weekly
    var label: String {
        switch self {
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekly: return "每周自选"
        }
    }
}

enum HabitStatus: String, Codable, CaseIterable {
    case active, paused, archived
    var label: String {
        switch self {
        case .active: return "进行中"
        case .paused: return "暂歇"
        case .archived: return "已归档"
        }
    }
}

struct TodoHabit: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var title: String
    var note = ""
    var color: HabitColor = .ocean
    var frequency: HabitFrequency = .daily
    var weeklyTarget = 3
    var status: HabitStatus = .active
    var checkins: [String] = []
}

enum RewardTargetKind: String, Codable, CaseIterable {
    case habit, project
    var label: String {
        switch self {
        case .habit: return "习惯打卡"
        case .project: return "项目完成"
        }
    }
}

enum RewardStatus: String, Codable, CaseIterable {
    case active, redeemed
    var label: String {
        switch self {
        case .active: return "进行中"
        case .redeemed: return "已兑现"
        }
    }
}

struct TodoReward: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var title: String
    var note = ""
    var targetKind: RewardTargetKind = .habit
    var targetId: String?
    var targetTitle = ""
    var targetDays: Int?
    var status: RewardStatus = .active
    var redeemedOn: String?
}

struct TodoProject: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var title: String
    var description = ""
    var status: ProjectStatus = .active
    var building: ProjectBuilding = .house
    var color: HabitColor = .ocean
    var startOn: String?
    var dueOn: String?
    var notes = ""

    init(
        id: String = UUID().uuidString.lowercased(),
        title: String,
        description: String = "",
        status: ProjectStatus = .active,
        building: ProjectBuilding = .house,
        color: HabitColor = .ocean,
        startOn: String? = nil,
        dueOn: String? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.status = status
        self.building = building
        self.color = color
        self.startOn = startOn
        self.dueOn = dueOn
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, description, status, building, color, startOn, dueOn, notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        status = try c.decodeIfPresent(ProjectStatus.self, forKey: .status) ?? .active
        building = try c.decodeIfPresent(ProjectBuilding.self, forKey: .building) ?? .house
        color = try c.decodeIfPresent(HabitColor.self, forKey: .color) ?? .ocean
        startOn = try c.decodeIfPresent(String.self, forKey: .startOn)
        dueOn = try c.decodeIfPresent(String.self, forKey: .dueOn)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

struct TodoTask: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var title: String
    var description = ""
    var nextStep = ""
    var kind: TaskKind = .task
    var status: TaskStatus = .todo
    var important = false
    var urgent = false
    var category: TaskCategory = .work
    var projectId: String?
    var parentId: String?
    var scheduledOn: String?
    var startOn: String?
    var dueOn: String?
    // Reserved for future notifications; this version never schedules one.
    var reminderAt: String?
    var completedAt: String?
}

struct WorkspaceSettings: Codable, Equatable {
    var reduceMotion = false
    var dailyEntertainmentMinutes = 90
}

struct Workspace: Codable, Equatable {
    var schemaVersion = 1
    var revision = 0
    var projects: [TodoProject] = []
    var tasks: [TodoTask] = []
    var habits: [TodoHabit] = []
    var rewards: [TodoReward] = []
    var settings = WorkspaceSettings()

    init(
        schemaVersion: Int = 1,
        revision: Int = 0,
        projects: [TodoProject] = [],
        tasks: [TodoTask] = [],
        habits: [TodoHabit] = [],
        rewards: [TodoReward] = [],
        settings: WorkspaceSettings = WorkspaceSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.revision = revision
        self.projects = projects
        self.tasks = tasks
        self.habits = habits
        self.rewards = rewards
        self.settings = settings
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, revision, projects, tasks, habits, rewards, settings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.revision = try container.decodeIfPresent(Int.self, forKey: .revision) ?? 0
        self.projects = try container.decodeIfPresent([TodoProject].self, forKey: .projects) ?? []
        self.tasks = try container.decodeIfPresent([TodoTask].self, forKey: .tasks) ?? []
        self.habits = try container.decodeIfPresent([TodoHabit].self, forKey: .habits) ?? []
        self.rewards = try container.decodeIfPresent([TodoReward].self, forKey: .rewards) ?? []
        self.settings = try container.decodeIfPresent(WorkspaceSettings.self, forKey: .settings) ?? WorkspaceSettings()
    }
}

enum WorkspaceError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

enum LocalDay {
    // Calendar-only dates need a stable zone for validation and date-only pickers.
    // Today's date is still calculated in the device's current time zone.
    static let calendarTimeZone = TimeZone(secondsFromGMT: 0)!

    static func isValid(_ value: String) -> Bool {
        date(from: value, timeZone: calendarTimeZone) != nil
    }

    private static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func string(from date: Date = Date(), timeZone: TimeZone = .current) -> String {
        let parts = calendar(in: timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func date(from value: String, timeZone: TimeZone = .current) -> Date? {
        guard value.utf8.count == 10,
              value.range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}$", options: .regularExpression) != nil else { return nil }
        let values = value.split(separator: "-").compactMap { Int($0) }
        guard values.count == 3, (1...9999).contains(values[0]) else { return nil }
        let calendar = calendar(in: timeZone)
        let parts = DateComponents(year: values[0], month: values[1], day: values[2], hour: 12)
        guard let date = calendar.date(from: parts), string(from: date, timeZone: timeZone) == value else { return nil }
        return date
    }
}
