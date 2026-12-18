import Foundation

struct DailyHabitSummary: Equatable {
    let checked: Int
    let total: Int
}

enum HabitRules {
    static let milestoneThresholds = [7, 21, 50, 100]

    static func normalizedCheckins(_ checkins: [String]) -> [String] {
        Array(Set(checkins)).sorted()
    }

    static func validateHabit(_ habit: TodoHabit) throws {
        let title = habit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !habit.id.isEmpty, !title.isEmpty else {
            throw WorkspaceError.invalid("请填写习惯名称。")
        }
        guard title.count <= 100 else {
            throw WorkspaceError.invalid("习惯名称不能超过 100 字。")
        }
        guard habit.note.count <= 500 else {
            throw WorkspaceError.invalid("习惯备注不能超过 500 字。")
        }
        guard (1...7).contains(habit.weeklyTarget) else {
            throw WorkspaceError.invalid("每周目标天数须在 1 到 7 之间。")
        }
        guard habit.checkins.count <= 4000 else {
            throw WorkspaceError.invalid("习惯打卡记录数量超出限制。")
        }
        var seen = Set<String>()
        for day in habit.checkins {
            guard LocalDay.isValid(day), seen.insert(day).inserted else {
                throw WorkspaceError.invalid("习惯打卡日期无效或重复。")
            }
        }
    }

    static func upserting(_ input: TodoHabit, in workspace: Workspace) throws -> Workspace {
        var habit = input
        habit.title = habit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.note = habit.note.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.checkins = normalizedCheckins(habit.checkins)
        try validateHabit(habit)

        var next = workspace
        if let index = next.habits.firstIndex(where: { $0.id == habit.id }) {
            next.habits[index] = habit
        } else {
            next.habits.append(habit)
        }
        for idx in next.rewards.indices {
            if next.rewards[idx].status == .active
                && next.rewards[idx].targetKind == .habit
                && next.rewards[idx].targetId == habit.id {
                next.rewards[idx].targetTitle = habit.title
            }
        }
        try WorkspaceRules.validate(next)
        return next
    }

    static func deleting(_ id: String, in workspace: Workspace) throws -> Workspace {
        let habitTitle = workspace.habits.first(where: { $0.id == id })?.title ?? ""
        var next = workspace
        next.habits.removeAll { $0.id == id }
        next.rewards.removeAll { $0.status == .active && $0.targetKind == .habit && $0.targetId == id }
        for idx in next.rewards.indices {
            if next.rewards[idx].status == .redeemed
                && next.rewards[idx].targetKind == .habit
                && next.rewards[idx].targetId == id {
                next.rewards[idx].targetId = nil
                if next.rewards[idx].targetTitle.isEmpty {
                    next.rewards[idx].targetTitle = habitTitle
                }
            }
        }
        try WorkspaceRules.validate(next)
        return next
    }

    static func checkingIn(
        habitID: String,
        on day: String,
        today: String? = nil,
        in workspace: Workspace
    ) throws -> Workspace {
        guard LocalDay.isValid(day) else {
            throw WorkspaceError.invalid("打卡日期无效。")
        }
        if let today, day != today {
            throw WorkspaceError.invalid("仅支持当天打卡，不支持跨天补卡。")
        }
        guard var habit = workspace.habits.first(where: { $0.id == habitID }) else {
            return workspace
        }
        if habit.checkins.contains(day) {
            return workspace
        }
        habit.checkins = normalizedCheckins(habit.checkins + [day])
        return try upserting(habit, in: workspace)
    }

    static func isChecked(_ habit: TodoHabit, on day: String) -> Bool {
        habit.checkins.contains(day)
    }

    static func weekGoal(for habit: TodoHabit) -> Int {
        switch habit.frequency {
        case .daily: return 7
        case .weekdays: return 5
        case .weekly: return habit.weeklyTarget
        }
    }

    static func frequencyCaption(for habit: TodoHabit) -> String {
        switch habit.frequency {
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekly: return "每周 \(habit.weeklyTarget) 天"
        }
    }

    static func weekCount(for habit: TodoHabit, around day: String) -> Int {
        guard let date = LocalDay.date(from: day, timeZone: LocalDay.calendarTimeZone) else { return 0 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LocalDay.calendarTimeZone
        calendar.firstWeekday = 2
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date),
              let sunday = calendar.date(byAdding: .day, value: 6, to: interval.start) else {
            return 0
        }
        let start = LocalDay.string(from: interval.start, timeZone: LocalDay.calendarTimeZone)
        let end = LocalDay.string(from: sunday, timeZone: LocalDay.calendarTimeZone)
        return habit.checkins.filter { $0 >= start && $0 <= end }.count
    }

    static func monthCount(for habit: TodoHabit, around day: String) -> Int {
        let month = String(day.prefix(7))
        return habit.checkins.filter { $0.hasPrefix(month) }.count
    }

    static func recentDays(endingOn day: String, count: Int = 14) -> [String] {
        guard count > 0 else { return [] }
        return (-(count - 1)...0).map { EchoAnalytics.shiftDay(day, by: $0) }
    }

    static func dailySummary(in workspace: Workspace, on day: String) -> DailyHabitSummary {
        let active = workspace.habits.filter { $0.status == .active }
        let checked = active.filter { $0.checkins.contains(day) }.count
        return DailyHabitSummary(checked: checked, total: active.count)
    }

    static func nextMilestoneHint(totalDays: Int) -> String {
        for threshold in milestoneThresholds where totalDays < threshold {
            return "距 \(threshold) 天回响还差 \(threshold - totalDays) 天"
        }
        return "已点亮百日回响"
    }
}
