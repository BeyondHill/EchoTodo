import Foundation

enum CloudChangesBuilder {
    private static let maxSafeVersion = 9_007_199_254_740_991

    private static func writableVersion(_ version: Int?) throws -> Int {
        guard let version, version >= 0, version < maxSafeVersion else {
            throw WorkspaceError.invalid("云端记录版本无法保存，请重新读取工作区。")
        }
        return version
    }

    private static func diff<T: Codable & Equatable & Identifiable>(
        current: [T],
        candidate: [T],
        versions: [String: Int]
    ) throws -> [RecordChange<T>] where T.ID == String {
        let before = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        let after = Dictionary(uniqueKeysWithValues: candidate.map { ($0.id, $0) })
        var changes: [RecordChange<T>] = []

        for item in current {
            let next = after[item.id]
            if next == nil || next != item {
                changes.append(
                    RecordChange(
                        id: item.id,
                        expectedVersion: try writableVersion(versions[item.id]),
                        value: next
                    )
                )
            }
        }
        for item in candidate where before[item.id] == nil {
            changes.append(
                RecordChange(
                    id: item.id,
                    expectedVersion: try writableVersion(versions[item.id] ?? 0),
                    value: item
                )
            )
        }
        return changes
    }

    static func build(
        current: Workspace,
        candidate: Workspace,
        recordVersions: RecordVersions,
        expectedServerRevision: Int? = nil
    ) throws -> WorkspaceChanges {
        try WorkspaceRules.validate(current)
        try WorkspaceRules.validate(candidate)
        let validatedVersions = try recordVersions.validated(against: current)
        let projectChanges = try diff(
            current: current.projects,
            candidate: candidate.projects,
            versions: validatedVersions.projects
        )
        let taskChanges = try diff(
            current: current.tasks,
            candidate: candidate.tasks,
            versions: validatedVersions.tasks
        )
        let habitChanges = try diff(
            current: current.habits,
            candidate: candidate.habits,
            versions: validatedVersions.habits
        )
        let rewardChanges = try diff(
            current: current.rewards,
            candidate: candidate.rewards,
            versions: validatedVersions.rewards
        )
        let settingsChange: SettingsChange? = current.settings == candidate.settings
            ? nil
            : SettingsChange(
                expectedVersion: try writableVersion(validatedVersions.settings),
                value: candidate.settings
            )
        let revision = try expectedServerRevision.map { try writableVersion($0) }
        return WorkspaceChanges(
            projects: projectChanges,
            tasks: taskChanges,
            habits: habitChanges,
            rewards: rewardChanges,
            settings: settingsChange,
            expectedServerRevision: revision
        )
    }
}
