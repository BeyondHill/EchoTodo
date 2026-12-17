import Foundation

protocol WorkspacePersistence {
    func load() throws -> Workspace
    func save(_ workspace: Workspace) throws
    func backup(_ workspace: Workspace) throws
}

extension WorkspacePersistence {
    func backup(_ workspace: Workspace) throws {}
}

struct FileWorkspacePersistence: WorkspacePersistence {
    let fileURL: URL

    static func applicationDefault() throws -> FileWorkspacePersistence {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false
        )
        return FileWorkspacePersistence(fileURL: directory.appendingPathComponent("EchoTodo/workspace.json"))
    }

    func load() throws -> Workspace {
        let data: Data
        do { data = try Data(contentsOf: fileURL) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return Workspace() }
        let workspace: Workspace
        do { workspace = try JSONDecoder().decode(Workspace.self, from: data) }
        catch { throw WorkspaceError.invalid("本地数据格式无法读取，未覆盖原文件。请保留数据后重试。") }
        try WorkspaceRules.validate(workspace)
        return workspace
    }

    func save(_ workspace: Workspace) throws {
        try WorkspaceRules.validate(workspace)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(workspace)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Atomically replace the file; a failed write must leave the prior snapshot intact.
        try data.write(to: fileURL, options: .atomic)
    }

    func backup(_ workspace: Workspace) throws {
        try WorkspaceRules.validate(workspace)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(workspace)
        let backupURL = fileURL.deletingLastPathComponent().appendingPathComponent("workspace.migration-backup.json")
        try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: backupURL, options: .atomic)
    }
}

final class WorkspaceRepository {
    private let persistence: any WorkspacePersistence
    private(set) var workspace = Workspace()
    private(set) var isReady = false

    init(persistence: any WorkspacePersistence) { self.persistence = persistence }

    func load() throws {
        isReady = false
        let loaded = try persistence.load()
        try WorkspaceRules.validate(loaded)
        workspace = loaded
        isReady = true
    }

    func commit(_ candidate: Workspace) throws {
        guard isReady else { throw WorkspaceError.invalid("数据尚未读取成功，不能覆盖本地文件。") }
        guard candidate.revision == workspace.revision else {
            throw WorkspaceError.invalid("数据已更新，请重新读取后再保存草稿。")
        }
        guard workspace.revision < Int.max else { throw WorkspaceError.invalid("本地数据版本已超出范围。") }
        var next = candidate
        next.revision = workspace.revision + 1
        try WorkspaceRules.validate(next)
        try persistence.save(next)
        workspace = next
    }

    func backupForMigration(expectedRevision: Int) throws {
        let current = try persistence.load()
        guard current.revision == expectedRevision else {
            throw WorkspaceError.invalid("本地记录已发生变化，请刷新并重新确认迁移；没有上传旧数据。")
        }
        try persistence.backup(current)
    }
}
