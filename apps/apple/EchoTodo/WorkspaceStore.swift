import SwiftUI

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var workspace = Workspace()
    @Published private(set) var isReady = false
    @Published private(set) var loadError: String?
    @Published private(set) var lastSavedAt: Date?
    @Published var operationError: String?
    @Published private(set) var dateRefresh = Date()
    private var repository: WorkspaceRepository?

    init() { reload() }

    func refreshDate() { dateRefresh = Date() }

    func reload() {
        isReady = false
        do {
            if repository == nil {
                repository = WorkspaceRepository(persistence: try FileWorkspacePersistence.applicationDefault())
            }
            guard let repository else { return }
            try repository.load()
            workspace = repository.workspace
            isReady = true
            loadError = nil
        } catch {
            loadError = "无法读取本地数据，未覆盖原文件。\n\(error.localizedDescription)"
        }
    }

    func save(_ task: TodoTask) throws {
        try commit(WorkspaceRules.upserting(task, in: workspace))
    }

    func save(_ project: TodoProject) throws {
        try commit(WorkspaceRules.upserting(project, in: workspace))
    }

    func toggle(_ task: TodoTask) {
        perform {
            guard let current = workspace.tasks.first(where: { $0.id == task.id }) else {
                throw WorkspaceError.invalid("任务不存在。")
            }
            let done = current.status != .done
            try commit(WorkspaceRules.completing(current.id, done: done, in: workspace))
            if done { TaskFeedback.completed() }
        }
    }

    func setReduceMotion(_ enabled: Bool) throws {
        var candidate = workspace
        candidate.settings.reduceMotion = enabled
        try commit(candidate)
    }

    func schedule(_ task: TodoTask, on day: String?) {
        perform {
            guard var current = workspace.tasks.first(where: { $0.id == task.id }) else {
                throw WorkspaceError.invalid("任务不存在。")
            }
            current.scheduledOn = day
            try save(current)
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { operationError = error.localizedDescription }
    }

    private func commit(_ candidate: Workspace) throws {
        guard isReady, let repository else {
            throw WorkspaceError.invalid("数据尚未读取成功，请先重试读取。")
        }
        do { try repository.commit(candidate) }
        catch { throw WorkspaceError.invalid("修改尚未保存。\n\(error.localizedDescription)") }
        workspace = repository.workspace
        lastSavedAt = Date()
    }
}

extension Color {
    static var echotodoGreen: Color { NotebookTheme.accent }
}
