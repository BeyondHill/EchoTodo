import Foundation

enum TeamRole: String, Codable, Equatable {
    case owner
    case member
}

enum TeamTaskStatus: String, Codable, Equatable {
    case todo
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

struct TeamTask: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let note: String
    let status: TeamTaskStatus
    let scheduledOn: String?
    let assigneeUserId: String?
    let assigneeName: String?
    let completedByUserId: String?
    let completedByName: String?
    let completedAt: String?
    let createdBy: String
    let version: Int

    var isDone: Bool { status == .done }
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
    let tasks: [TeamTask]
    let rewards: [TeamReward]
    let echoes: [TeamEchoEvent]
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
