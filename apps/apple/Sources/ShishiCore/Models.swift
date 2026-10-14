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

struct TodoProject: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var title: String
    var description = ""
    var status: ProjectStatus = .active
    var building: ProjectBuilding = .house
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
    var settings = WorkspaceSettings()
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
