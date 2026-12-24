import Foundation

enum TaskListFilter: String, CaseIterable {
    case today, overdue, all, inbox, future, done
    var label: String {
        switch self {
        case .today: return "今天"
        case .overdue: return "此前未完成"
        case .all: return "全部"
        case .inbox: return "待安排"
        case .future: return "未来"
        case .done: return "已完成"
        }
    }
}

struct StageProgress {
    let completed: Int
    let total: Int
    let ratio: Double
}

enum WorkspaceRules {
    static func progress(of id: String, in workspace: Workspace) -> StageProgress {
        let children = workspace.tasks.filter { $0.parentId == id }
        let completed = children.filter { $0.status == .done }.count
        let ratio = children.isEmpty
            ? (workspace.tasks.first { $0.id == id }?.status == .done ? 1.0 : 0.0)
            : Double(completed) / Double(children.count)
        return StageProgress(completed: completed, total: children.count, ratio: ratio)
    }

    static func schedulePeriod(of task: TodoTask) -> (from: String, through: String)? {
        if let day = task.scheduledOn { return (day, day) }
        if let start = task.startOn, let due = task.dueOn { return (start, due) }
        return nil
    }

    static func select(_ filter: TaskListFilter, in workspace: Workspace, today: String) -> [TodoTask] {
        let parents = Set(workspace.tasks.compactMap(\.parentId))
        return sorted(workspace.tasks.filter { task in
            if filter == .all { return true }
            if parents.contains(task.id) { return false }
            if filter == .done { return task.status == .done }
            let period = schedulePeriod(of: task)
            if filter == .today {
                guard let period else { return false }
                return period.from <= today && period.through >= today
            }
            if task.status == .done { return false }
            switch filter {
            case .inbox: return period == nil
            case .future: return period.map { $0.through > today } ?? false
            case .overdue: return period.map { $0.through < today } ?? false
            default: return false
            }
        })
    }

    static func sorted(_ tasks: [TodoTask]) -> [TodoTask] {
        tasks.sorted { first, second in
            if (first.status == .done) != (second.status == .done) { return first.status != .done }
            if first.important != second.important { return first.important }
            return (schedulePeriod(of: first)?.from ?? "9999") < (schedulePeriod(of: second)?.from ?? "9999")
        }
    }

    static func upserting(_ input: TodoTask, in workspace: Workspace, now: Date = Date()) throws -> Workspace {
        var task = input
        task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        try validateTask(task, in: workspace)
        let children = workspace.tasks.filter { $0.parentId == task.id }
        if !children.isEmpty && (task.kind != .stage || task.parentId != nil) {
            throw WorkspaceError.invalid("已有子任务的总任务不能改为普通任务。")
        }
        if task.status == .done {
            task.completedAt = task.completedAt ?? timestamp(now)
        } else {
            task.completedAt = nil
        }
        var next = workspace
        if let index = next.tasks.firstIndex(where: { $0.id == task.id }) {
            next.tasks[index] = task
            for childIndex in next.tasks.indices where next.tasks[childIndex].parentId == task.id {
                next.tasks[childIndex].projectId = task.projectId
            }
        } else {
            next.tasks.append(task)
        }
        next = deriveStages(in: next, now: now)
        try validate(next)
        return next
    }

    static func completing(_ id: String, done: Bool, in workspace: Workspace, now: Date = Date()) throws -> Workspace {
        guard var task = workspace.tasks.first(where: { $0.id == id }) else {
            throw WorkspaceError.invalid("任务不存在。")
        }
        guard !workspace.tasks.contains(where: { $0.parentId == id }) else {
            throw WorkspaceError.invalid("请通过完成或撤回子任务更新总任务进度。")
        }
        if !done && workspace.projects.first(where: { $0.id == task.projectId })?.status == .completed {
            throw WorkspaceError.invalid("请先恢复项目，再撤回任务完成。")
        }
        task.status = done ? .done : .todo
        task.completedAt = done ? (task.completedAt ?? timestamp(now)) : nil
        return try upserting(task, in: workspace, now: now)
    }

    static func upserting(_ input: TodoProject, in workspace: Workspace) throws -> Workspace {
        var project = input
        project.title = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !project.title.isEmpty else { throw WorkspaceError.invalid("请填写项目名称。") }
        if project.status == .completed && workspace.tasks.contains(where: { $0.projectId == project.id && $0.status != .done }) {
            throw WorkspaceError.invalid("项目仍有未完成事项，请先完成任务后再结束项目。")
        }
        var next = workspace
        if let index = next.projects.firstIndex(where: { $0.id == project.id }) {
            next.projects[index] = project
        } else {
            next.projects.append(project)
        }
        for idx in next.rewards.indices {
            if next.rewards[idx].status == .active
                && next.rewards[idx].targetKind == .project
                && next.rewards[idx].targetId == project.id {
                next.rewards[idx].targetTitle = project.title
            }
        }
        try validate(next)
        return next
    }

    static func validate(_ workspace: Workspace) throws {
        guard workspace.schemaVersion == 1, workspace.revision >= 0,
              (0...720).contains(workspace.settings.dailyEntertainmentMinutes) else {
            throw WorkspaceError.invalid("本地数据版本或设置无法读取，未覆盖原文件。")
        }
        let taskIDs = Set(workspace.tasks.map(\.id))
        let projectIDs = Set(workspace.projects.map(\.id))
        let habitIDs = Set(workspace.habits.map(\.id))
        let rewardIDs = Set(workspace.rewards.map(\.id))
        guard taskIDs.count == workspace.tasks.count,
              projectIDs.count == workspace.projects.count,
              habitIDs.count == workspace.habits.count,
              rewardIDs.count == workspace.rewards.count,
              workspace.habits.count <= 200,
              workspace.rewards.count <= 200,
              !taskIDs.contains(""), !projectIDs.contains(""), !habitIDs.contains(""), !rewardIDs.contains("") else {
            throw WorkspaceError.invalid("记录标识重复或无效，未覆盖原文件。")
        }
        for habit in workspace.habits {
            try HabitRules.validateHabit(habit)
        }
        for reward in workspace.rewards {
            try RewardRules.validateReward(reward, in: workspace)
        }
        for project in workspace.projects {
            guard !project.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WorkspaceError.invalid("项目名称不能为空。")
            }
            if let s = project.startOn, !LocalDay.isValid(s) {
                throw WorkspaceError.invalid("项目开始日期无效。")
            }
            if let d = project.dueOn, !LocalDay.isValid(d) {
                throw WorkspaceError.invalid("项目截止日期无效。")
            }
            if let s = project.startOn, let d = project.dueOn, s > d {
                throw WorkspaceError.invalid("项目截止日期不能早于开始日期。")
            }
            if project.notes.count > 10_000 {
                throw WorkspaceError.invalid("项目备忘最多 10000 字。")
            }
            if project.status == .completed && workspace.tasks.contains(where: { $0.projectId == project.id && $0.status != .done }) {
                throw WorkspaceError.invalid("已完成项目中仍有未完成任务，请保留原文件并核对。")
            }
        }
        for task in workspace.tasks {
            try validateTask(task, in: workspace)
            if task.status == .done {
                guard let timestamp = task.completedAt, CloudDates.parse(timestamp) != nil else {
                    throw WorkspaceError.invalid("完成时间无效，请保留原文件并核对。")
                }
            } else if task.completedAt != nil {
                throw WorkspaceError.invalid("未完成任务含有完成时间，请保留原文件并核对。")
            }
            let children = workspace.tasks.filter { $0.parentId == task.id }
            if !children.isEmpty {
                let expected: TaskStatus = children.allSatisfy { $0.status == .done } ? .done
                    : children.contains { $0.status != .todo } ? .doing : .todo
                guard task.status == expected else {
                    throw WorkspaceError.invalid("总任务状态与子任务不一致，请保留原文件并核对。")
                }
            }
        }
    }

    private static func validateTask(_ task: TodoTask, in workspace: Workspace) throws {
        guard !task.id.isEmpty, !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WorkspaceError.invalid("请填写任务标题。")
        }
        for day in [task.scheduledOn, task.startOn, task.dueOn].compactMap({ $0 }) {
            guard LocalDay.isValid(day) else { throw WorkspaceError.invalid("日期无效。") }
        }
        if let start = task.startOn, let due = task.dueOn, start > due {
            throw WorkspaceError.invalid("截止日期不能早于开始日期。")
        }
        if let projectID = task.projectId {
            guard let project = workspace.projects.first(where: { $0.id == projectID }) else {
                throw WorkspaceError.invalid("关联项目不存在。")
            }
            if project.status == .completed && task.status != .done {
                throw WorkspaceError.invalid("请先恢复已完成项目，再添加或恢复未完成任务。")
            }
        }
        if let parentID = task.parentId {
            guard let parent = workspace.tasks.first(where: { $0.id == parentID }),
                  parent.kind == .stage, parent.parentId == nil, parent.id != task.id, task.kind == .task else {
                throw WorkspaceError.invalid("只支持总任务下的一级子任务。")
            }
            guard parent.projectId == task.projectId else {
                throw WorkspaceError.invalid("子任务必须与总任务属于同一项目。")
            }
        }
    }

    private static func deriveStages(in workspace: Workspace, now: Date) -> Workspace {
        var next = workspace
        for index in next.tasks.indices {
            let children = workspace.tasks.filter { $0.parentId == next.tasks[index].id }
            guard !children.isEmpty else { continue }
            let status: TaskStatus = children.allSatisfy { $0.status == .done } ? .done
                : children.contains { $0.status != .todo } ? .doing : .todo
            next.tasks[index].status = status
            next.tasks[index].completedAt = status == .done ? (next.tasks[index].completedAt ?? timestamp(now)) : nil
        }
        return next
    }

    private static func timestamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
}
