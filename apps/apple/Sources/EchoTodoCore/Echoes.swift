import Foundation

enum EchoMilestoneKind: String, Equatable {
    case project
    case stage
    case habit
    case reward

    var badge: String {
        switch self {
        case .project: return "项目回响"
        case .stage: return "阶段回响"
        case .habit: return "习惯回响"
        case .reward: return "心愿回响"
        }
    }
}

struct EchoMilestone: Equatable, Identifiable {
    let id: String
    let kind: EchoMilestoneKind
    let title: String
    let projectId: String?
    let projectTitle: String?
    let achievedOn: String
    let completedCount: Int
    let spanDays: Int?
    let note: String?

    init(
        id: String,
        kind: EchoMilestoneKind,
        title: String,
        projectId: String?,
        projectTitle: String?,
        achievedOn: String,
        completedCount: Int,
        spanDays: Int?,
        note: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.projectId = projectId
        self.projectTitle = projectTitle
        self.achievedOn = achievedOn
        self.completedCount = completedCount
        self.spanDays = spanDays
        self.note = note
    }
}

struct EchoDayPoint: Equatable, Identifiable {
    var id: String { day }
    let day: String
    let label: String
    let completedCount: Int
}

struct WeeklyEchoTrend: Equatable {
    let days: [EchoDayPoint]
    let totalCompleted: Int
    let activeDays: Int
    let maxCompleted: Int
}

struct CategoryEchoStat: Equatable, Identifiable {
    var id: TaskCategory { category }
    let category: TaskCategory
    let count: Int
}

struct MonthlyEchoSummary: Equatable {
    let month: String
    let totalCompleted: Int
    let activeDays: Int
    let milestonesCount: Int
    let byCategory: [CategoryEchoStat]
}

enum EchoAnalytics {
    static func shiftDay(_ day: String, by offset: Int) -> String {
        guard let date = LocalDay.date(from: day, timeZone: LocalDay.calendarTimeZone) else { return day }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LocalDay.calendarTimeZone
        guard let shifted = calendar.date(byAdding: .day, value: offset, to: date) else { return day }
        return LocalDay.string(from: shifted, timeZone: LocalDay.calendarTimeZone)
    }

    static func completedDay(of task: TodoTask, timeZone: TimeZone = .current) -> String? {
        guard task.status == .done, let raw = task.completedAt, let date = CloudDates.parse(raw) else {
            return nil
        }
        return LocalDay.string(from: date, timeZone: timeZone)
    }

    private static func spanDays(from startDay: String?, to endDay: String) -> Int? {
        guard let startDay, !endDay.isEmpty, startDay <= endDay,
              let start = LocalDay.date(from: startDay, timeZone: LocalDay.calendarTimeZone),
              let end = LocalDay.date(from: endDay, timeZone: LocalDay.calendarTimeZone) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LocalDay.calendarTimeZone
        let diff = calendar.dateComponents([.day], from: start, to: end).day ?? -1
        return diff >= 0 ? diff + 1 : nil
    }

    static func hallMilestones(from myHallHabits: [PublicHabitSummary]) -> [EchoMilestone] {
        let tiers = [100, 50, 21, 7]
        var result: [EchoMilestone] = []
        for habit in myHallHabits {
            guard let tier = tiers.first(where: { habit.myTotalDays >= $0 }) else { continue }
            result.append(
                EchoMilestone(
                    id: "hall-\(habit.id)",
                    kind: .habit,
                    title: "\(habit.title)（大厅共行 · 满 \(tier) 天）",
                    projectId: nil,
                    projectTitle: nil,
                    achievedOn: String(habit.updatedAt.prefix(10)),
                    completedCount: habit.myTotalDays,
                    spanDays: nil,
                    note: habit.note.isEmpty ? nil : habit.note
                )
            )
        }
        return result
    }

    static func milestones(in workspace: Workspace, timeZone: TimeZone = .current) -> [EchoMilestone] {
        let projectsByID = Dictionary(uniqueKeysWithValues: workspace.projects.map { ($0.id, $0) })
        let parents = Set(workspace.tasks.compactMap(\.parentId))
        var result: [EchoMilestone] = []

        for project in workspace.projects where project.status == .completed {
            let leaves = workspace.tasks.filter { $0.projectId == project.id && !parents.contains($0.id) }
            let doneDays = leaves.compactMap { completedDay(of: $0, timeZone: timeZone) }.sorted()
            let achievedOn = doneDays.last ?? ""
            let starts = (leaves.compactMap(\.startOn) + leaves.compactMap(\.scheduledOn) + doneDays).sorted()
            result.append(
                EchoMilestone(
                    id: "project-\(project.id)",
                    kind: .project,
                    title: project.title,
                    projectId: project.id,
                    projectTitle: project.title,
                    achievedOn: achievedOn,
                    completedCount: leaves.filter { $0.status == .done }.count,
                    spanDays: achievedOn.isEmpty ? nil : spanDays(from: starts.first, to: achievedOn)
                )
            )
        }

        for task in workspace.tasks where task.kind == .stage && task.status == .done {
            let children = workspace.tasks.filter { $0.parentId == task.id }
            let childDoneDays = children.compactMap { completedDay(of: $0, timeZone: timeZone) }.sorted()
            let achievedOn = completedDay(of: task, timeZone: timeZone) ?? childDoneDays.last ?? ""
            let starts = (
                [task.startOn, task.scheduledOn].compactMap { $0 }
                + children.compactMap(\.startOn)
                + children.compactMap(\.scheduledOn)
                + childDoneDays
            ).sorted()
            let project = task.projectId.flatMap { projectsByID[$0] }
            result.append(
                EchoMilestone(
                    id: task.id,
                    kind: .stage,
                    title: task.title,
                    projectId: task.projectId,
                    projectTitle: project?.title,
                    achievedOn: achievedOn,
                    completedCount: children.isEmpty ? 1 : children.filter { $0.status == .done }.count,
                    spanDays: achievedOn.isEmpty ? nil : spanDays(from: starts.first, to: achievedOn)
                )
            )
        }

        for habit in workspace.habits {
            let days = habit.checkins.sorted()
            for threshold in HabitRules.milestoneThresholds {
                guard days.count >= threshold else { break }
                let achievedOn = days[threshold - 1]
                result.append(
                    EchoMilestone(
                        id: "habit:\(habit.id):\(threshold)",
                        kind: .habit,
                        title: "\(habit.title) · 累计 \(threshold) 天",
                        projectId: nil,
                        projectTitle: nil,
                        achievedOn: achievedOn,
                        completedCount: threshold,
                        spanDays: spanDays(from: days.first, to: achievedOn)
                    )
                )
            }
        }

        for reward in workspace.rewards where reward.status == .redeemed {
            result.append(
                EchoMilestone(
                    id: "reward:\(reward.id)",
                    kind: .reward,
                    title: reward.title,
                    projectId: reward.targetKind == .project ? reward.targetId : nil,
                    projectTitle: reward.targetTitle.isEmpty ? nil : reward.targetTitle,
                    achievedOn: reward.redeemedOn ?? "",
                    completedCount: reward.targetDays ?? 1,
                    spanDays: nil,
                    note: reward.note.isEmpty ? nil : reward.note
                )
            )
        }

        return result.sorted { lhs, rhs in
            if lhs.achievedOn != rhs.achievedOn { return lhs.achievedOn > rhs.achievedOn }
            if lhs.kind != rhs.kind {
                let rank: (EchoMilestoneKind) -> Int = { kind in
                    switch kind {
                    case .project: return 0
                    case .stage: return 1
                    case .habit: return 2
                    case .reward: return 3
                    }
                }
                return rank(lhs.kind) < rank(rhs.kind)
            }
            return lhs.title.localizedCompare(rhs.title) == .orderedAscending
        }
    }

    static func completedTasks(in workspace: Workspace, on day: String, timeZone: TimeZone = .current) -> [TodoTask] {
        let parents = Set(workspace.tasks.compactMap(\.parentId))
        return workspace.tasks.filter { task in
            !parents.contains(task.id) && completedDay(of: task, timeZone: timeZone) == day
        }
    }

    static func weeklyTrend(
        in workspace: Workspace,
        endingOn endDay: String,
        timeZone: TimeZone = .current
    ) -> WeeklyEchoTrend {
        let parents = Set(workspace.tasks.compactMap(\.parentId))
        var counts: [String: Int] = [:]
        for task in workspace.tasks where !parents.contains(task.id) {
            if let day = completedDay(of: task, timeZone: timeZone) {
                counts[day, default: 0] += 1
            }
        }
        var days: [EchoDayPoint] = []
        var total = 0
        var active = 0
        var maxCount = 0
        for offset in -6...0 {
            let day = shiftDay(endDay, by: offset)
            let count = counts[day] ?? 0
            total += count
            if count > 0 { active += 1 }
            if count > maxCount { maxCount = count }
            let label = String(day.dropFirst(5))
            days.append(EchoDayPoint(day: day, label: label, completedCount: count))
        }
        return WeeklyEchoTrend(
            days: days,
            totalCompleted: total,
            activeDays: active,
            maxCompleted: maxCount
        )
    }

    static func monthlySummary(
        in workspace: Workspace,
        monthDay: String,
        timeZone: TimeZone = .current
    ) -> MonthlyEchoSummary {
        let month = String(monthDay.prefix(7))
        let parents = Set(workspace.tasks.compactMap(\.parentId))
        var activeDays = Set<String>()
        var categoryCounts: [TaskCategory: Int] = [:]
        var total = 0
        for task in workspace.tasks where !parents.contains(task.id) {
            guard let day = completedDay(of: task, timeZone: timeZone), day.hasPrefix(month) else {
                continue
            }
            total += 1
            activeDays.insert(day)
            categoryCounts[task.category, default: 0] += 1
        }
        let milestonesCount = milestones(in: workspace, timeZone: timeZone)
            .filter { $0.achievedOn.hasPrefix(month) }
            .count
        let stats = TaskCategory.allCases.map { CategoryEchoStat(category: $0, count: categoryCounts[$0] ?? 0) }
        return MonthlyEchoSummary(
            month: month,
            totalCompleted: total,
            activeDays: activeDays.count,
            milestonesCount: milestonesCount,
            byCategory: stats
        )
    }
}
