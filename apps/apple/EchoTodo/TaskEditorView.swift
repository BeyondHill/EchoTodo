import SwiftUI

@MainActor
struct TaskEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TodoTask
    @State private var error: String?
    @State private var editingChild: TodoTask?
    @FocusState private var titleFocused: Bool

    init(task: TodoTask) { _draft = State(initialValue: task) }

    private var hasChildren: Bool { store.workspace.tasks.contains { $0.parentId == draft.id } }
    private var isNew: Bool { !store.workspace.tasks.contains { $0.id == draft.id } }
    private var hasUnsavedChanges: Bool { store.workspace.tasks.first { $0.id == draft.id } != draft }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("任务标题", text: $draft.title, axis: .vertical)
                        .font(.headline)
                        .focused($titleFocused)
                    OptionalDayField(title: "安排日期", value: $draft.scheduledOn)
                }
                Section {
                    TextField("下一步从哪里开始？", text: $draft.nextStep, axis: .vertical)
                        .lineLimit(1...3)
                    TextField("说明（可选）", text: $draft.description, axis: .vertical)
                        .lineLimit(1...5)
                }
                Section {
                    OptionalDayField(title: "开始日期", value: $draft.startOn)
                    OptionalDayField(title: "截止日期", value: $draft.dueOn)
                } header: { NotebookHeading(title: "起止时间") }
                Section {
                    Picker("活动类型", selection: $draft.category) {
                        ForEach(TaskCategory.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Toggle("重要", isOn: $draft.important)
                    Toggle("紧急", isOn: $draft.urgent)
                    if draft.status != .done && !hasChildren {
                        Picker("执行状态", selection: $draft.status) {
                            Text("待办").tag(TaskStatus.todo)
                            Text("进行中").tag(TaskStatus.doing)
                        }
                    } else {
                        LabeledContent("状态", value: draft.status.label)
                    }
                } header: { NotebookHeading(title: "分类与重点") }
                Section {
                    if let parentID = draft.parentId {
                        LabeledContent("所属总任务", value: store.workspace.tasks.first { $0.id == parentID }?.title ?? "总任务不存在")
                        Text("子任务沿用总任务的项目归属，安排日期单独设置。")
                            .font(.footnote).foregroundStyle(NotebookTheme.pencil)
                    } else {
                        Picker("所属项目", selection: $draft.projectId) {
                            Text("个人待办").tag(Optional<String>.none)
                            ForEach(store.workspace.projects) { project in
                                Text("\(project.title)\(project.status == .active ? "" : "（\(project.status.label)）")")
                                    .tag(Optional(project.id))
                            }
                        }
                        if !hasChildren {
                            Picker("任务类型", selection: $draft.kind) {
                                ForEach(TaskKind.allCases, id: \.self) { Text($0.label).tag($0) }
                            }
                        } else {
                            Text("总任务的状态由子任务进度决定。")
                                .font(.footnote).foregroundStyle(NotebookTheme.pencil)
                        }
                    }
                } header: { NotebookHeading(title: "项目与阶段") } footer: {
                    Text("先保存总任务，再从项目详情或任务详情添加一级子任务。")
                }
                if draft.kind == .stage && !isNew {
                    Section {
                        let children = WorkspaceRules.sorted(store.workspace.tasks.filter { $0.parentId == draft.id })
                        ForEach(children) { child in
                            Button { editingChild = child } label: {
                                Label(child.title, systemImage: child.status == .done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(child.status == .done ? NotebookTheme.pencil : NotebookTheme.ink)
                            }
                            .disabled(hasUnsavedChanges)
                        }
                        Button(action: addChild) { Label("保存并添加子任务", systemImage: "plus") }
                    } header: { NotebookHeading(title: "子任务") } footer: {
                        Text("修改总任务后，先保存再编辑已有子任务；添加子任务会先保存当前总任务。")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
            .navigationTitle(isNew ? "添加任务" : "任务详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isSaving ? "保存中…" : "保存", action: save)
                        .disabled(store.isSaving || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .saveFailureAlert($error)
            .interactiveDismissDisabled()
            .sheet(item: $editingChild, onDismiss: refreshParent) { TaskEditorView(task: $0) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(22)
        .onAppear {
            if isNew && draft.title.isEmpty { titleFocused = true }
        }
    }

    private func save() {
        Task {
            do { try await store.save(draft); dismiss() }
            catch { self.error = error.localizedDescription }
        }
    }

    private func addChild() {
        Task {
            do {
                try await store.save(draft)
                refreshParent()
                editingChild = TodoTask(title: "", projectId: draft.projectId, parentId: draft.id)
                error = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    private func refreshParent() {
        if let saved = store.workspace.tasks.first(where: { $0.id == draft.id }) { draft = saved }
    }
}

struct OptionalDayField: View {
    let title: String
    @Binding var value: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(title, isOn: Binding(
                get: { value != nil },
                set: { value = $0 ? (value ?? LocalDay.string()) : nil }
            ))
            if value != nil {
                DatePicker(title, selection: Binding(
                    get: { value.flatMap { LocalDay.date(from: $0, timeZone: LocalDay.calendarTimeZone) } ?? Date() },
                    set: { value = LocalDay.string(from: $0, timeZone: LocalDay.calendarTimeZone) }
                ), displayedComponents: .date)
                .environment(\.calendar, Calendar(identifier: .gregorian))
                .environment(\.timeZone, LocalDay.calendarTimeZone)
            }
        }
    }
}
