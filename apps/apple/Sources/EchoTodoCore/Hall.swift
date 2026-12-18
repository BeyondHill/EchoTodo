import Foundation

public enum PublicHabitCategory: String, Codable, CaseIterable, Sendable {
    case morning
    case study
    case fitness
    case reading
    case life
    case other

    public var label: String {
        switch self {
        case .morning: return "早起"
        case .study: return "学习"
        case .fitness: return "运动"
        case .reading: return "阅读"
        case .life: return "生活"
        case .other: return "其他"
        }
    }
}

public enum PublicHabitVisibility: String, Codable, Sendable {
    case `public`
    case `private`
}

public struct PublicHabitSummary: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let note: String
    public let category: String
    public let color: String
    public let visibility: String
    public let maxMembers: Int
    public let ownerUserId: Int
    public let ownerUsername: String
    public let ownerNickname: String
    public let memberCount: Int
    public let checkedInTodayCount: Int
    public let totalCheckins: Int
    public let joined: Bool
    public let myRole: String?
    public let checkedInToday: Bool
    public let myTotalDays: Int
    public let createdAt: String
    public let updatedAt: String

    public var isOwner: Bool { myRole == "owner" }
    public var isPublic: Bool { visibility == "public" }
    public var isFull: Bool { !joined && maxMembers > 0 && memberCount >= maxMembers }
    public var categoryLabel: String { PublicHabitCategory(rawValue: category)?.label ?? "其他" }
    public var habitColor: HabitColor { HabitColor(rawValue: color) ?? .ocean }
    public var ownerDisplayName: String {
        let nick = ownerNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nick.isEmpty { return nick }
        return ownerUsername.isEmpty ? "伙伴" : "@\(ownerUsername)"
    }
    public var capacityText: String {
        maxMembers <= 0 ? "\(memberCount) 人参与" : "\(memberCount) / \(maxMembers) 人"
    }
}

public struct HallParticipant: Codable, Equatable, Identifiable, Sendable {
    public let userId: Int
    public let username: String
    public let nickname: String
    public let checkedAt: String
    public let echoCount: Int
    public let echoedByMe: Bool

    public var id: Int { userId }
    public var displayName: String {
        let nick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nick.isEmpty { return nick }
        return username.isEmpty ? "伙伴" : "@\(username)"
    }
}

public struct PublicHabitDetail: Codable, Equatable, Identifiable, Sendable {
    public let habit: PublicHabitSummary
    public let day: String
    public let todayParticipants: [HallParticipant]
    public let myRecentCheckins: [String]

    public var id: String { habit.id }
}

public struct HallListData: Codable, Equatable, Sendable {
    public let items: [PublicHabitSummary]
}

public enum HallSortOption: String, CaseIterable, Sendable {
    case active
    case members
    case newest

    public var label: String {
        switch self {
        case .active: return "今日活跃"
        case .members: return "参与最多"
        case .newest: return "最新发布"
        }
    }
}

public struct EchoInboxItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let source: String
    public let title: String
    public let actorName: String
    public let message: String
    public let habitId: String?
    public let teamId: String?
    public let createdAt: String
}

public struct EchoInbox: Codable, Equatable, Sendable {
    public let todayReceivedCount: Int
    public let items: [EchoInboxItem]

    public init(todayReceivedCount: Int = 0, items: [EchoInboxItem] = []) {
        self.todayReceivedCount = todayReceivedCount
        self.items = items
    }
}

public struct ReviewNotesData: Codable, Equatable, Sendable {
    public let notes: [String: String]
}
