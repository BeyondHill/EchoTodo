import Foundation

struct RewardProgress: Equatable {
    let current: Int
    let target: Int
    let ratio: Double
    let unlocked: Bool
    let label: String
    let targetName: String
}

enum RewardRules {
    static let presetDays = [7, 14, 21, 30, 50, 100]

    static func validateReward(_ reward: TodoReward, in workspace: Workspace? = nil) throws {
        let title = reward.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reward.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              reward.id.count <= 128,
              !title.isEmpty else {
            throw WorkspaceError.invalid("请填写心愿奖励内容。")
        }
        guard title.count <= 100 else {
            throw WorkspaceError.invalid("心愿奖励内容不能超过 100 字。")
        }
        guard reward.note.count <= 500 else {
            throw WorkspaceError.invalid("奖励备注不能超过 500 字。")
        }
        guard reward.targetTitle.count <= 200 else {
            throw WorkspaceError.invalid("关联目标名称不能超过 200 字。")
        }
        switch reward.targetKind {
        case .habit:
            guard let days = reward.targetDays, (1...3650).contains(days) else {
                throw WorkspaceError.invalid("习惯奖励的目标天数须在 1 到 3650 之间。")
            }
        case .project:
            guard reward.targetDays == nil else {
                throw WorkspaceError.invalid("项目奖励不需要设置目标天数。")
            }
        }
        switch reward.status {
        case .active:
            guard let targetID = reward.targetId, !targetID.isEmpty, targetID.count <= 128 else {
                throw WorkspaceError.invalid("请选择奖励关联的目标。")
            }
            guard reward.redeemedOn == nil else {
                throw WorkspaceError.invalid("未兑现奖励不能包含兑现日期。")
            }
            if let workspace {
                switch reward.targetKind {
                case .habit:
                    guard workspace.habits.contains(where: { $0.id == targetID }) else {
                        throw WorkspaceError.invalid("关联的习惯不存在。")
                    }
                case .project:
                    guard workspace.projects.contains(where: { $0.id == targetID }) else {
                        throw WorkspaceError.invalid("关联的项目不存在。")
                    }
                }
            }
        case .redeemed:
            guard let redeemedOn = reward.redeemedOn, LocalDay.isValid(redeemedOn) else {
                throw WorkspaceError.invalid("已兑现奖励缺少有效的兑现日期。")
            }
            if let targetID = reward.targetId, targetID.count > 128 {
                throw WorkspaceError.invalid("关联目标标识超出限制。")
            }
        }
    }

    static func progress(of reward: TodoReward, in workspace: Workspace) -> RewardProgress {
        switch reward.targetKind {
        case .habit:
            let habit = reward.targetId.flatMap { id in workspace.habits.first { $0.id == id } }
            let target = reward.targetDays ?? 1
            let current = (reward.status == .redeemed && habit == nil) ? target : (habit?.checkins.count ?? 0)
            let ratio = target > 0 ? min(1.0, Double(current) / Double(target)) : 0
            let unlocked = reward.status == .redeemed || current >= target
            let targetName = habit?.title ?? (reward.targetTitle.isEmpty ? "已删除的习惯" : reward.targetTitle)
            let label: String
            if reward.status == .redeemed {
                label = "达成 \(target) 天"
            } else if unlocked {
                label = "已达标 \(current) / \(target) 天"
            } else {
                label = "已打卡 \(current) / \(target) 天"
            }
            return RewardProgress(
                current: current,
                target: target,
                ratio: ratio,
                unlocked: unlocked,
                label: label,
                targetName: targetName
            )

        case .project:
            let project = reward.targetId.flatMap { id in workspace.projects.first { $0.id == id } }
            let targetName = project?.title ?? (reward.targetTitle.isEmpty ? "已删除的项目" : reward.targetTitle)
            if reward.status == .redeemed && project == nil {
                return RewardProgress(
                    current: 1,
                    target: 1,
                    ratio: 1,
                    unlocked: true,
                    label: "项目已完成",
                    targetName: targetName
                )
            }
            let parents = Set(workspace.tasks.compactMap(\.parentId))
            let leaves = project.map { p in
                workspace.tasks.filter { $0.projectId == p.id && !parents.contains($0.id) }
            } ?? []
            let doneCount = leaves.filter { $0.status == .done }.count
            let totalCount = leaves.count
            let completed = project?.status == .completed
            let ratio = completed ? 1.0 : (totalCount > 0 ? min(0.95, Double(doneCount) / Double(totalCount)) : 0)
            let label: String
            if completed {
                label = "项目已完成，可兑现"
            } else if totalCount > 0 {
                label = "项目进度 \(doneCount) / \(totalCount) 件"
            } else {
                label = "等待项目标记完成"
            }
            return RewardProgress(
                current: completed ? max(doneCount, 1) : doneCount,
                target: max(totalCount, 1),
                ratio: ratio,
                unlocked: reward.status == .redeemed || completed,
                label: label,
                targetName: targetName
            )
        }
    }

    static func featuredHabitReward(for habitID: String, in workspace: Workspace) -> TodoReward? {
        let active = workspace.rewards.filter {
            $0.status == .active && $0.targetKind == .habit && $0.targetId == habitID
        }
        guard !active.isEmpty else { return nil }
        let unlocked = active
            .filter { progress(of: $0, in: workspace).unlocked }
            .sorted { ($0.targetDays ?? 0) < ($1.targetDays ?? 0) }
        if let first = unlocked.first { return first }
        return active.sorted { ($0.targetDays ?? 0) < ($1.targetDays ?? 0) }.first
    }

    static func featuredProjectReward(for projectID: String, in workspace: Workspace) -> TodoReward? {
        let active = workspace.rewards.filter {
            $0.status == .active && $0.targetKind == .project && $0.targetId == projectID
        }
        guard !active.isEmpty else { return nil }
        return active.first(where: { progress(of: $0, in: workspace).unlocked }) ?? active.first
    }

    static func unlockedCount(in workspace: Workspace) -> Int {
        workspace.rewards.filter {
            $0.status == .active && progress(of: $0, in: workspace).unlocked
        }.count
    }

    static func upserting(_ input: TodoReward, in workspace: Workspace) throws -> Workspace {
        let existing = workspace.rewards.first { $0.id == input.id }
        if let existing, existing.status == .redeemed && input.status != .redeemed {
            throw WorkspaceError.invalid("已兑现的奖励不可撤销。")
        }
        var reward = input
        reward.title = reward.title.trimmingCharacters(in: .whitespacesAndNewlines)
        reward.note = reward.note.trimmingCharacters(in: .whitespacesAndNewlines)
        reward.targetTitle = reward.targetTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if reward.targetKind == .project {
            reward.targetDays = nil
        }
        if reward.status == .active {
            reward.redeemedOn = nil
        }
        if let targetID = reward.targetId {
            switch reward.targetKind {
            case .habit:
                if let habit = workspace.habits.first(where: { $0.id == targetID }) {
                    reward.targetTitle = habit.title
                }
            case .project:
                if let project = workspace.projects.first(where: { $0.id == targetID }) {
                    reward.targetTitle = project.title
                }
            }
        }
        try validateReward(reward, in: workspace)
        var next = workspace
        if let index = next.rewards.firstIndex(where: { $0.id == reward.id }) {
            next.rewards[index] = reward
        } else {
            guard next.rewards.count < 200 else {
                throw WorkspaceError.invalid("心愿奖励数量已达上限。")
            }
            next.rewards.append(reward)
        }
        try WorkspaceRules.validate(next)
        return next
    }

    static func redeeming(
        rewardID: String,
        on today: String,
        note: String? = nil,
        in workspace: Workspace
    ) throws -> Workspace {
        guard LocalDay.isValid(today) else {
            throw WorkspaceError.invalid("兑现日期无效。")
        }
        guard var reward = workspace.rewards.first(where: { $0.id == rewardID }) else {
            throw WorkspaceError.invalid("心愿奖励不存在。")
        }
        if reward.status == .redeemed {
            return workspace
        }
        let prog = progress(of: reward, in: workspace)
        guard prog.unlocked else {
            throw WorkspaceError.invalid("目标尚未达成，还不能兑现这项奖励。")
        }
        if let note {
            reward.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !prog.targetName.isEmpty {
            reward.targetTitle = prog.targetName
        }
        reward.status = .redeemed
        reward.redeemedOn = today
        return try upserting(reward, in: workspace)
    }

    static func deleting(_ id: String, in workspace: Workspace) throws -> Workspace {
        var next = workspace
        next.rewards.removeAll { $0.id == id }
        try WorkspaceRules.validate(next)
        return next
    }
}
