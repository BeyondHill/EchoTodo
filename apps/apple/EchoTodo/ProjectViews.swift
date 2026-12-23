import SwiftUI

private enum ProjectFilterOption: String, CaseIterable {
    case active = "进行中"
    case paused = "暂歇"
    case completed = "已完成"
    case archived = "已归档"
    case all = "全部"
}

private enum ProjectDetailLayout: String, CaseIterable {
    case list = "清单"
    case kanban = "看板"
    case roadmap = "路线图"
}

@MainActor
struct ProjectsView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var editingProject: TodoProject?
    @State private var statusFilter: ProjectFilterOption = .active

    private var visibleProjects: [TodoProject] {
        let all = store.workspace.projects
        let effective: ProjectFilterOption =
            (statusFilter == .active && !all.contains { $0.status == .active } && !all.isEmpty) ? .all : statusFilter
        switch effective {
        case .all: return all
        case .active: return all.filter { $0.status == .active }
        case .paused: return all.filter { $0.status == .paused }
        case .completed: return all.filter { $0.status == .completed }
        case .archived: return all.filter { $0.status == .archived }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !store.workspace.projects.isEmpty {
                    Section {
                        Picker("状态筛选", selection: $statusFilter) {
                            ForEach(ProjectFilterOption.allCases, id: \.self) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .pickerStyle(.segmented)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }
                }

                Section {
                    if store.workspace.projects.isEmpty {
                        EmptyTasksView(title: "还没有项目", message: "为持续推进的目标建个项目，可从手帐模板快速起步。")
                    } else if visibleProjects.isEmpty {
                        Text("当前筛选条件下还没有项目。")
                            .font(.footnote)
                            .foregroundStyle(NotebookTheme.pencil)
                            .listRowBackground(NotebookTheme.page)
                    } else {
                        ForEach(visibleProjects) { project in
                            NavigationLink(value: project.id) { ProjectRowView(project: project).notebookCard() }
                                .listRowSeparator(.hidden)
                                .listRowBackground(NotebookTheme.page)
                        }
                    }
                } header: { NotebookHeading(title: "我的项目") }

                if store.isLoggedIn && !store.myTeamProjects.isEmpty {
                    Section {
                        ForEach(store.myTeamProjects) { item in
                            NavigationLink {
                                TeamsView(initialTeamID: item.teamId, initialProjectID: item.project.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Circle().fill(item.project.color.swiftUIColor).frame(width: 8, height: 8)
                                        Text(item.teamName)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(NotebookTheme.accent.opacity(0.14), in: Capsule())
                                            .foregroundStyle(NotebookTheme.accent)
                                        Spacer()
                                        Text("\(item.project.doneTasks) / \(item.project.totalTasks) 完成")
                                            .font(.caption)
                                            .foregroundStyle(NotebookTheme.pencil)
                                    }
                                    Text(item.project.title)
                                        .font(.headline)
                                        .foregroundStyle(NotebookTheme.ink)
                                    ProgressView(value: item.project.ratio)
                                        .tint(item.project.color.swiftUIColor)
                                }
                                .padding(.vertical, 4)
                                .notebookCard()
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                        }
                    } header: { NotebookHeading(title: "小队协作项目") }
                }

                LocalDataNote()
            }
            .notebookList()
            .navigationTitle("项目")
            .navigationDestination(for: String.self) { ProjectDetailView(projectID: $0) }
            .task {
                if store.isLoggedIn {
                    await store.refreshMyTeamProjects()
                }
            }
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
        let today = LocalDay.string()
        let health = ProjectAnalytics.health(of: project, in: store.workspace, today: today)
        let accent = project.color.swiftUIColor
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 9, height: 9)
                Text(project.status.label)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(accent.opacity(0.14), in: Capsule())
                    .foregroundStyle(accent)
                if let days = health.daysRemaining, project.status != .completed && project.status != .archived {
                    Text(days < 0 ? "逾期 \(abs(days)) 天" : (days == 0 ? "今天截止" : "剩 \(days) 天"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(days < 0 ? Color.red : NotebookTheme.pencil)
                }
                Spacer()
                if health.overdue > 0 {
                    Text("\(health.overdue) 逾期")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }
            Text(project.title).font(.headline).foregroundStyle(NotebookTheme.ink)
            Text("已完成 \(health.done) / \(health.total) 件" + (health.stagesTotal > 0 ? " · \(health.stagesDone)/\(health.stagesTotal) 阶段" : ""))
                .font(.caption).foregroundStyle(NotebookTheme.pencil)
            if health.total > 0 {
                ProgressView(value: health.ratio)
                    .tint(accent)
                    .accessibilityHidden(true)
            }
            if !project.description.isEmpty {
                Text(project.description).font(.subheadline).foregroundStyle(NotebookTheme.pencil).lineLimit(2)
            }
            if let next = health.nextStepTask {
                HStack(spacing: 6) {
                    Text("下一步")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                    Text(next.title)
                        .font(.caption)
                        .foregroundStyle(NotebookTheme.ink)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(NotebookTheme.page, in: RoundedRectangle(cornerRadius: 8))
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
    @State private var layout: ProjectDetailLayout = .list
    @State private var editingTask: TodoTask?
    @State private var editingProject: TodoProject?
    @State private var creatingReward = false
    @State private var editingReward: TodoReward?
    @State private var redeemingReward: TodoReward?
    @State private var notesDraft = ""
    @State private var newStageTitle = ""
    private var project: TodoProject? { store.workspace.projects.first { $0.id == projectID } }

    var body: some View {
        Group {
            if let project {
                let today = LocalDay.string()
                let reward = RewardRules.featuredProjectReward(for: project.id, in: store.workspace)
                List {
                    Section {
                        ProjectRowView(project: project)
                        if project.startOn != nil || project.dueOn != nil {
                            Text("计划时间：\(project.startOn ?? "未定") → \(project.dueOn ?? "未定")")
                                .font(.caption)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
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
                        Picker("视图切换", selection: $layout) {
                            ForEach(ProjectDetailLayout.allCases, id: \.self) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .pickerStyle(.segmented)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }

                    switch layout {
                    case .list:
                        listModeSections(project)
                    case .kanban:
                        kanbanModeSections(project)
                    case .roadmap:
                        roadmapModeSections(project, today: today)
                    }

                    Section {
                        TextField("记录项目背景、阶段总结或结项复盘…", text: $notesDraft, axis: .vertical)
                            .lineLimit(3...8)
                        Button("保存项目备忘") {
                            var updated = project
                            updated.notes = notesDraft
                            Task { try? await store.save(updated) }
                        }
                        .disabled(store.isSaving || notesDraft == project.notes)
                    } header: { NotebookHeading(title: "项目备忘 & 结项复盘") }
                }
                .notebookList()
                .navigationTitle(project.title)
                .onAppear { notesDraft = project.notes }
                .onChange(of: project.notes) { _, newValue in
                    if notesDraft.isEmpty { notesDraft = newValue }
                }
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Menu {
                            Button("添加普通任务") { editingTask = TodoTask(title: "", projectId: projectID) }
                            Button("添加总任务（阶段）") { editingTask = TodoTask(title: "", kind: .stage, projectId: projectID) }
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

    @ViewBuilder
    private func listModeSections(_ project: TodoProject) -> some View {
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

    @ViewBuilder
    private func kanbanModeSections(_ project: TodoProject) -> some View {
        let cols = ProjectAnalytics.kanban(for: project.id, in: store.workspace)
        kanbanSection(title: "待办（\(cols.todo.count)）", status: .todo, tasks: cols.todo)
        kanbanSection(title: "进行中（\(cols.doing.count)）", status: .doing, tasks: cols.doing)
        kanbanSection(title: "已完成（\(cols.done.count)）", status: .done, tasks: cols.done)
    }

    @ViewBuilder
    private func kanbanSection(title: String, status: TaskStatus, tasks: [TodoTask]) -> some View {
        Section {
            if tasks.isEmpty {
                Text("暂无任务").font(.footnote).foregroundStyle(NotebookTheme.pencil)
            } else {
                ForEach(tasks) { task in
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            editingTask = task
                        } label: {
                            Text(task.title)
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(task.status == .done)
                                .foregroundStyle(task.status == .done ? NotebookTheme.pencil : NotebookTheme.ink)
                        }
                        .buttonStyle(.plain)
                        HStack(spacing: 8) {
                            if status != .todo {
                                Button("退回待办") { store.moveTaskStatus(task, to: .todo) }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                            }
                            if status != .doing {
                                Button("进行中") { store.moveTaskStatus(task, to: .doing) }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                            }
                            if status != .done {
                                Button("完成 ✓") { store.moveTaskStatus(task, to: .done) }
                                    .font(.caption)
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.mini)
                            }
                        }
                        .disabled(store.isSaving)
                    }
                    .padding(.vertical, 3)
                }
            }
        } header: { NotebookHeading(title: title) }
    }

    @ViewBuilder
    private func roadmapModeSections(_ project: TodoProject, today: String) -> some View {
        let data = ProjectAnalytics.roadmap(of: project, in: store.workspace, today: today)
        let accent = project.color.swiftUIColor
        if data.stages.isEmpty && data.looseTasks.isEmpty {
            Section {
                Text("还没有阶段。可以在下方快速新建第一个阶段。")
                    .font(.footnote)
                    .foregroundStyle(NotebookTheme.pencil)
            }
        }
        ForEach(Array(data.stages.enumerated()), id: \.element.id) { idx, item in
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("阶段 \(idx + 1)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent)
                        if item.overdue {
                            Text("已逾期").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                        }
                        Spacer()
                        Text("\(item.completed) / \(item.total)")
                            .font(.caption.weight(.semibold))
                    }
                    if item.startOn != nil || item.dueOn != nil {
                        Text("\(item.startOn ?? "未定") → \(item.dueOn ?? "未定")")
                            .font(.caption2)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                    ProgressView(value: item.ratio).tint(item.overdue ? .red : accent)
                }
                ForEach(item.children) { child in
                    TaskRowView(task: child) { editingTask = child }
                }
                if project.status != .completed {
                    Button {
                        editingTask = TodoTask(title: "", projectId: project.id, parentId: item.stage.id)
                    } label: { Label("添加阶段步骤", systemImage: "plus") }
                }
            } header: { NotebookHeading(title: item.stage.title) }
        }
        if !data.looseTasks.isEmpty {
            Section {
                ForEach(data.looseTasks) { task in
                    TaskRowView(task: task) { editingTask = task }
                }
            } header: { NotebookHeading(title: "未归入阶段") }
        }
        if project.status != .completed {
            Section {
                HStack {
                    TextField("新增一个项目阶段…", text: $newStageTitle)
                    Button("新建阶段") {
                        let title = newStageTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !title.isEmpty else { return }
                        Task {
                            try? await store.save(TodoTask(title: title, kind: .stage, projectId: project.id))
                            newStageTitle = ""
                        }
                    }
                    .disabled(store.isSaving || newStageTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

@MainActor
struct ProjectEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TodoProject
    @State private var templateID = "blank"
    @State private var hasStart = false
    @State private var startDate = Date()
    @State private var hasDue = false
    @State private var dueDate = Date()
    @State private var error: String?

    private var isNew: Bool { !store.workspace.projects.contains { $0.id == draft.id } }

    init(project: TodoProject) {
        _draft = State(initialValue: project)
        if let s = project.startOn, let d = LocalDay.date(from: s) {
            _hasStart = State(initialValue: true)
            _startDate = State(initialValue: d)
        }
        if let u = project.dueOn, let d = LocalDay.date(from: u) {
            _hasDue = State(initialValue: true)
            _dueDate = State(initialValue: d)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if isNew {
                    Section("手帐模板") {
                        Picker("选择模板", selection: $templateID) {
                            ForEach(ProjectTemplates.all) { tpl in
                                Text(tpl.name).tag(tpl.id)
                            }
                        }
                        .onChange(of: templateID) { _, newValue in
                            if let tpl = ProjectTemplates.all.first(where: { $0.id == newValue }) {
                                draft.color = tpl.defaultColor
                            }
                        }
                        if let tpl = ProjectTemplates.all.first(where: { $0.id == templateID }) {
                            Text(tpl.summary)
                                .font(.caption)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                    }
                }
                Section("项目") {
                    TextField("项目名称", text: $draft.title, axis: .vertical)
                    TextField("说明（可选）", text: $draft.description, axis: .vertical).lineLimit(2...5)
                    Picker("主题色标", selection: $draft.color) {
                        ForEach(HabitColor.allCases, id: \.self) { c in
                            Text(c.label).tag(c)
                        }
                    }
                    Picker("项目状态", selection: $draft.status) {
                        ForEach(ProjectStatus.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section("计划起止日期（可选）") {
                    Toggle("设置开始日期", isOn: $hasStart)
                    if hasStart {
                        DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                    }
                    Toggle("设置目标截止", isOn: $hasDue)
                    if hasDue {
                        DatePicker("目标截止", selection: $dueDate, displayedComponents: .date)
                    }
                }
                Section("项目备忘 / 结项复盘（可选）") {
                    TextField("随时记录里程碑、参考资料或结项心得", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section {
                    Text("暂歇和归档保留任务，随时可以恢复。只有全部任务完成后，才可以结束项目。")
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
            .navigationTitle(isNew ? "新建项目" : "项目设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isSaving ? "保存中…" : "保存") {
                        var candidate = draft
                        candidate.startOn = hasStart ? LocalDay.string(from: startDate) : nil
                        candidate.dueOn = hasDue ? LocalDay.string(from: dueDate) : nil
                        Task {
                            do {
                                try await store.save(candidate, templateID: isNew ? templateID : nil)
                                dismiss()
                            } catch {
                                self.error = error.localizedDescription
                            }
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
