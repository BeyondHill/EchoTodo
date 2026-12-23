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

struct ProjectTemplateStage: Equatable {
    let title: String
    let steps: [String]
}

struct ProjectTemplate: Equatable, Identifiable {
    let id: String
    let name: String
    let summary: String
    let defaultColor: HabitColor
    let stages: [ProjectTemplateStage]
}

enum ProjectTemplates {
    static let all: [ProjectTemplate] = [
        ProjectTemplate(
            id: "blank",
            name: "空白项目",
            summary: "轻装出发，自由添加阶段与步骤",
            defaultColor: .ocean,
            stages: []
        ),
        ProjectTemplate(
            id: "product-launch",
            name: "产品开发上线",
            summary: "需求、实现、测试与上线回响",
            defaultColor: .ocean,
            stages: [
                ProjectTemplateStage(title: "需求与设计", steps: ["梳理核心目标与边界", "确认界面草图与数据契约"]),
                ProjectTemplateStage(title: "开发实现", steps: ["搭建核心功能与数据层", "打通关键交互流程"]),
                ProjectTemplateStage(title: "测试与上线", steps: ["核心路径回归检查", "发布上线并记录复盘"]),
            ]
        ),
        ProjectTemplate(
            id: "study-sprint",
            name: "学习备考冲刺",
            summary: "夯实基础、专项演练、复盘查漏",
            defaultColor: .sage,
            stages: [
                ProjectTemplateStage(title: "梳理知识框架", steps: ["整理目录与重点清单", "完成首轮精读笔记"]),
                ProjectTemplateStage(title: "专项练习与模拟", steps: ["按模块完成练习题", "限时模拟并统计薄弱项"]),
                ProjectTemplateStage(title: "冲刺复盘", steps: ["重做错题本", "调整作息与考前清单"]),
            ]
        ),
        ProjectTemplate(
            id: "trip-event",
            name: "旅行活动筹备",
            summary: "路线预算、预订确认、行前准备",
            defaultColor: .amber,
            stages: [
                ProjectTemplateStage(title: "路线与预算", steps: ["确定出行日期与同行人", "列出交通住宿与必去清单"]),
                ProjectTemplateStage(title: "预订与确认", steps: ["预订车票/机票与住宿", "预约门票或餐厅"]),
                ProjectTemplateStage(title: "行前准备", steps: ["核对证件与行李清单", "整理随行备忘与紧急联络"]),
            ]
        ),
    ]

    static func instantiate(projectID: String, templateID: String, category: TaskCategory = .work) -> [TodoTask] {
        guard let tpl = all.first(where: { $0.id == templateID }), !tpl.stages.isEmpty else {
            return []
        }
        var out: [TodoTask] = []
        for st in tpl.stages {
            let stage = TodoTask(title: st.title, kind: .stage, category: category, projectId: projectID)
            out.append(stage)
            for step in st.steps {
                out.append(TodoTask(title: step, kind: .task, category: category, projectId: projectID, parentId: stage.id))
            }
        }
        return out
    }

    static func initialTeamTasks(templateID: String) -> [InitialProjectTaskInput] {
        guard let tpl = all.first(where: { $0.id == templateID }), !tpl.stages.isEmpty else {
            return []
        }
        var out: [InitialProjectTaskInput] = []
        for st in tpl.stages {
            for step in st.steps {
                out.append(InitialProjectTaskInput(title: step, stageTitle: st.title))
            }
        }
        return out
    }
}

struct ProjectHealthSummary: Equatable {
    let total: Int
    let done: Int
    let doing: Int
    let todo: Int
    let ratio: Double
    let stagesTotal: Int
    let stagesDone: Int
    let overdue: Int
    let dueThisWeek: Int
    let daysRemaining: Int?
    let nextStepTask: TodoTask?
}

struct ProjectKanbanColumns: Equatable {
    let todo: [TodoTask]
    let doing: [TodoTask]
    let done: [TodoTask]
}

struct RoadmapStageItem: Equatable, Identifiable {
    var id: String { stage.id }
    let stage: TodoTask
    let children: [TodoTask]
    let completed: Int
    let total: Int
    let ratio: Double
    let startOn: String?
    let dueOn: String?
    let overdue: Bool
}

struct ProjectRoadmapData: Equatable {
    let stages: [RoadmapStageItem]
    let looseTasks: [TodoTask]
    let rangeStart: String?
    let rangeEnd: String?
}

enum ProjectAnalytics {
    static func diffDays(from: String, to: String) -> Int? {
        guard let a = LocalDay.date(from: from, timeZone: LocalDay.calendarTimeZone),
              let b = LocalDay.date(from: to, timeZone: LocalDay.calendarTimeZone) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocalDay.calendarTimeZone
        return cal.dateComponents([.day], from: a, to: b).day
    }

    static func actionableTasks(in workspace: Workspace, projectID: String) -> [TodoTask] {
        let all = workspace.tasks.filter { $0.projectId == projectID }
        let parents = Set(all.compactMap(\.parentId))
        return all.filter { !($0.kind == .stage && parents.contains($0.id)) }
    }

    static func health(of project: TodoProject, in workspace: Workspace, today: String) -> ProjectHealthSummary {
        let all = workspace.tasks.filter { $0.projectId == project.id }
        let stages = all.filter { $0.kind == .stage }
        let actionable = actionableTasks(in: workspace, projectID: project.id)
        let done = actionable.filter { $0.status == .done }.count
        let doing = actionable.filter { $0.status == .doing }.count
        let todo = actionable.filter { $0.status == .todo }.count
        let weekEnd = EchoAnalytics.shiftDay(today, by: 7)
        let overdue = actionable.filter { $0.status != .done && ($0.dueOn.map { $0 < today } ?? false) }.count
        let dueThisWeek = actionable.filter {
            $0.status != .done && ($0.dueOn.map { $0 >= today && $0 <= weekEnd } ?? false)
        }.count
        let daysRemaining = project.dueOn.flatMap { diffDays(from: today, to: $0) }
        let open = actionable.filter { $0.status != .done }.sorted { a, b in
            if (a.status == .doing) != (b.status == .doing) { return a.status == .doing }
            let ad = a.dueOn ?? a.scheduledOn ?? "9999-99-99"
            let bd = b.dueOn ?? b.scheduledOn ?? "9999-99-99"
            if ad != bd { return ad < bd }
            return a.important && !b.important
        }
        let ratio = actionable.isEmpty ? (project.status == .completed ? 1.0 : 0.0) : Double(done) / Double(actionable.count)
        return ProjectHealthSummary(
            total: actionable.count,
            done: done,
            doing: doing,
            todo: todo,
            ratio: ratio,
            stagesTotal: stages.count,
            stagesDone: stages.filter { $0.status == .done }.count,
            overdue: overdue,
            dueThisWeek: dueThisWeek,
            daysRemaining: daysRemaining,
            nextStepTask: open.first
        )
    }

    static func kanban(for projectID: String, in workspace: Workspace) -> ProjectKanbanColumns {
        let actionable = actionableTasks(in: workspace, projectID: projectID)
        return ProjectKanbanColumns(
            todo: actionable.filter { $0.status == .todo },
            doing: actionable.filter { $0.status == .doing },
            done: actionable.filter { $0.status == .done }
        )
    }

    static func roadmap(of project: TodoProject, in workspace: Workspace, today: String) -> ProjectRoadmapData {
        let all = workspace.tasks.filter { $0.projectId == project.id }
        let stageTasks = all.filter { $0.kind == .stage }
        let stageIDs = Set(stageTasks.map(\.id))
        let loose = all.filter { $0.kind != .stage && ($0.parentId == nil || !stageIDs.contains($0.parentId!)) }
        var candidates: [String] = []
        if let s = project.startOn { candidates.append(s) }
        if let d = project.dueOn { candidates.append(d) }
        let stages: [RoadmapStageItem] = stageTasks.map { stage in
            let children = all.filter { $0.parentId == stage.id }
            let prog = WorkspaceRules.progress(of: stage.id, in: workspace)
            let starts = ([stage.startOn] + children.map { $0.startOn ?? $0.scheduledOn }).compactMap { $0 }.sorted()
            let dues = ([stage.dueOn] + children.map { $0.dueOn ?? $0.scheduledOn }).compactMap { $0 }.sorted()
            let startOn = starts.first
            let dueOn = dues.last
            if let startOn { candidates.append(startOn) }
            if let dueOn { candidates.append(dueOn) }
            let overdue = stage.status != .done && (dueOn.map { $0 < today } ?? false)
            return RoadmapStageItem(
                stage: stage,
                children: children,
                completed: prog.completed,
                total: prog.total,
                ratio: prog.ratio,
                startOn: startOn,
                dueOn: dueOn,
                overdue: overdue
            )
        }
        candidates.sort()
        return ProjectRoadmapData(
            stages: stages,
            looseTasks: loose,
            rangeStart: candidates.first,
            rangeEnd: candidates.last
        )
    }
}
