import SwiftUI

@MainActor
struct ProjectsView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var editingProject: TodoProject?

    var body: some View {
        NavigationStack {
            List {
                let current = store.workspace.projects.filter { $0.status != .archived }
                let archived = store.workspace.projects.filter { $0.status == .archived }
                Section {
                    if current.isEmpty {
                        EmptyTasksView(title: "还没有项目", message: "为持续推进的目标建个项目；普通待办无需项目。")
                    }
                    ForEach(current) { project in
                        NavigationLink(value: project.id) { ProjectRowView(project: project).notebookCard() }
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                } header: { NotebookHeading(title: "我的项目") }
                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { project in
                            NavigationLink(value: project.id) { ProjectRowView(project: project) }
                        }
                    } header: { NotebookHeading(title: "已归档") }
                }
                LocalDataNote()
            }
            .notebookList()
            .navigationTitle("项目")
            .navigationDestination(for: String.self) { ProjectDetailView(projectID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        TeamsView()
                    } label: {
                        Label("小队", systemImage: "person.3")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editingProject = TodoProject(title: "") } label: { Image(systemName: "plus") }
                        .accessibilityLabel("新建项目")
                }
            }
            .sheet(item: $editingProject) { ProjectEditorView(project: $0) }
        }
    }
}

@MainActor
struct ProjectRowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    let project: TodoProject
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(project.title).font(.headline).foregroundStyle(NotebookTheme.ink)
            let tasks = store.workspace.tasks.filter { $0.projectId == project.id }
            let leaves = tasks.filter { task in !tasks.contains { $0.parentId == task.id } }
            let completed = leaves.filter { $0.status == .done }.count
            Text("\(project.status.label) · 已完成 \(completed) / \(leaves.count) 件")
                .font(.caption).foregroundStyle(NotebookTheme.pencil)
            if !leaves.isEmpty {
                ProgressView(value: Double(completed), total: Double(leaves.count))
                    .accessibilityHidden(true)
            }
            if !project.description.isEmpty {
                Text(project.description).font(.subheadline).foregroundStyle(NotebookTheme.pencil).lineLimit(2)
            }
            if let reward = RewardRules.featuredProjectReward(for: project.id, in: store.workspace) {
                let prog = RewardRules.progress(of: reward, in: store.workspace)
                Text("\(prog.unlocked ? "✨ 可兑现奖励" : "🎁 完工奖励")：\(reward.title)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(HabitColor.amber.swiftUIColor)
            }
        }
        .padding(.vertical, 4)
    }
}

@MainActor
struct ProjectDetailView: View {
    @EnvironmentObject private var store: WorkspaceStore
    let projectID: String
    @State private var editingTask: TodoTask?
    @State private var editingProject: TodoProject?
    @State private var creatingReward = false
    @State private var editingReward: TodoReward?
    @State private var redeemingReward: TodoReward?
    private var project: TodoProject? { store.workspace.projects.first { $0.id == projectID } }

    var body: some View {
        Group {
            if let project {
                let reward = RewardRules.featuredProjectReward(for: project.id, in: store.workspace)
                List {
                    Section {
                        ProjectRowView(project: project)
                        if let reward {
                            RewardBannerStrip(
                                reward: reward,
                                onRedeem: { redeemingReward = reward },
                                onEdit: { editingReward = reward }
                            )
                            .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                        } else if project.status != .archived {
                            Button {
                                creatingReward = true
                            } label: {
                                Label("设定项目完工奖励", systemImage: "gift")
                                    .foregroundStyle(HabitColor.amber.swiftUIColor)
                            }
                            .disabled(store.isSaving)
                        }
                        if project.status == .completed {
                            Text("继续添加任务或撤回完成前，请在项目设置中恢复为进行中。")
                                .font(.footnote).foregroundStyle(NotebookTheme.pencil)
                        }
                    }
                    Section {
                        let tasks = WorkspaceRules.sorted(store.workspace.tasks.filter { $0.projectId == projectID && $0.parentId == nil })
                        if tasks.isEmpty {
                            EmptyTasksView(title: "从一个阶段或小任务开始", message: "总任务可以拆成一级子任务，不会每天重复创建。")
                        }
                        ForEach(tasks) { task in
                            TaskRowView(task: task) { editingTask = task }
                            if task.kind == .stage {
                                ForEach(WorkspaceRules.sorted(store.workspace.tasks.filter { $0.parentId == task.id })) { child in
                                    TaskRowView(task: child) { editingTask = child }
                                        .padding(.leading, 20)
                                }
                                Button {
                                    editingTask = TodoTask(title: "", projectId: projectID, parentId: task.id)
                                } label: { Label("添加到「\(task.title)」", systemImage: "plus") }
                                .disabled(project.status == .completed)
                            }
                        }
                    } header: { NotebookHeading(title: "项目任务与阶段") }
                }
                .notebookList()
                .navigationTitle(project.title)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Menu {
                            Button("添加普通任务") { editingTask = TodoTask(title: "", projectId: projectID) }
                            Button("添加总任务") { editingTask = TodoTask(title: "", kind: .stage, projectId: projectID) }
                        } label: { Image(systemName: "plus") }
                        .disabled(project.status == .completed)
                        .accessibilityLabel("添加项目任务")
                        Button { editingProject = project } label: { Image(systemName: "slider.horizontal.3") }
                            .accessibilityLabel("项目设置")
                    }
                }
            } else {
                ContentUnavailableView("项目暂时找不到", systemImage: "folder.badge.questionmark")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingTask) { TaskEditorView(task: $0) }
        .sheet(item: $editingProject) { ProjectEditorView(project: $0) }
        .sheet(isPresented: $creatingReward) {
            RewardEditorView(reward: nil, defaultTargetKind: .project, defaultTargetID: projectID)
        }
        .sheet(item: $editingReward) { reward in
            RewardEditorView(reward: reward)
        }
        .sheet(item: $redeemingReward) { reward in
            RedeemRewardSheet(reward: reward)
        }
    }
}

@MainActor
struct ProjectEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TodoProject
    @State private var error: String?

    init(project: TodoProject) { _draft = State(initialValue: project) }

    var body: some View {
        NavigationStack {
            Form {
                Section("项目") {
                    TextField("项目名称", text: $draft.title, axis: .vertical)
                    TextField("说明（可选）", text: $draft.description, axis: .vertical).lineLimit(2...5)
                    Picker("项目状态", selection: $draft.status) {
                        ForEach(ProjectStatus.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    Text("暂歇和归档保留任务，随时可以恢复。只有全部任务完成后，才可以结束项目。")
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
            .navigationTitle(store.workspace.projects.contains { $0.id == draft.id } ? "项目设置" : "新建项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isSaving ? "保存中…" : "保存") {
                        Task {
                            do { try await store.save(draft); dismiss() }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                    .disabled(store.isSaving || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .saveFailureAlert($error)
            .interactiveDismissDisabled()
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(22)
    }
}
