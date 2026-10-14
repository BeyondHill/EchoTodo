import SwiftUI

@MainActor
struct TodayView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var editingTask: TodoTask?
    @State private var showingFeedbackSettings = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: Date(), by: 60)) { _ in
                let date = Date()
                let today = LocalDay.string(from: date)
                let tasks = WorkspaceRules.select(.today, in: store.workspace, today: today)
                let earlier = WorkspaceRules.select(.overdue, in: store.workspace, today: today)
                List {
                    Section {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("一件一件来")
                                    .font(.system(.title2, design: .serif).weight(.semibold))
                                    .foregroundStyle(NotebookTheme.ink)
                                    .background(alignment: .bottom) {
                                        Rectangle().fill(NotebookTheme.butter).frame(height: 9).offset(y: 2)
                                    }
                                Text(date.formatted(.dateTime.month(.wide).day().weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text("已完成 \(tasks.filter { $0.status == .done }.count) / \(tasks.count) 件")
                                    .font(.title3.weight(.semibold)).monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            SproutBuddy().frame(width: 88, height: 88)
                        }
                        .notebookCard()
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }
                    Section {
                        QuickCaptureView(scheduledOn: today)
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                    Section {
                        if tasks.isEmpty {
                            EmptyTasksView(title: "今天还没有安排", message: "记下一件小事，就从这里开始。")
                        }
                        ForEach(tasks) { task in
                            TaskRowView(task: task) { editingTask = task }
                        }
                    } header: { NotebookHeading(title: "今日安排") }
                    if !earlier.isEmpty {
                        Section {
                            ForEach(earlier) { task in
                                TaskRowView(task: task) { editingTask = task }
                            }
                        } header: { NotebookHeading(title: "此前未完成 · \(earlier.count) 件") } footer: {
                            Text("保留原安排日期，是否改期由你决定。")
                        }
                    }
                    LocalDataNote()
                }
                .notebookList()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showingFeedbackSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("交互设置")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            editingTask = TodoTask(title: "", scheduledOn: LocalDay.string())
                        } label: { Image(systemName: "plus") }
                        .accessibilityLabel("添加今天的任务")
                    }
                }
            }
            .navigationTitle("Taskloom")
            .sheet(item: $editingTask) { TaskEditorView(task: $0) }
            .sheet(isPresented: $showingFeedbackSettings) { FeedbackSettingsView() }
        }
    }
}

@MainActor
struct TasksView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var filter: TaskListFilter = .all
    @State private var editingTask: TodoTask?
    private let filters: [TaskListFilter] = [.all, .inbox, .future, .done]

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: Date(), by: 60)) { _ in
                let tasks = WorkspaceRules.select(filter, in: store.workspace, today: LocalDay.string())
                List {
                    Section {
                        Picker("任务范围", selection: $filter) {
                            ForEach(filters, id: \.self) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        QuickCaptureView(scheduledOn: nil)
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                    Section {
                        if tasks.isEmpty {
                            EmptyTasksView(title: "这里还没有任务", message: "未确定时间的事，可以先记在待安排。")
                        }
                        ForEach(tasks) { task in
                            TaskRowView(task: task) { editingTask = task }
                        }
                    } header: { NotebookHeading(title: "\(filter == .all ? "全部任务" : filter.label) · \(tasks.count) 件") }
                    LocalDataNote()
                }
                .notebookList()
            }
            .navigationTitle("任务")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editingTask = TodoTask(title: "") } label: { Image(systemName: "plus") }
                        .accessibilityLabel("添加任务")
                }
            }
            .sheet(item: $editingTask) { TaskEditorView(task: $0) }
        }
    }
}

@MainActor
struct QuickCaptureView: View {
    @EnvironmentObject private var store: WorkspaceStore
    let scheduledOn: String?
    @State private var title = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(scheduledOn == nil ? "记一件事，稍后安排" : "今天要做什么？", text: $title)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .accessibilityLabel("快速添加任务标题")
                Button(action: add) {
                    Image(systemName: "plus.circle.fill").font(.title2)
                        .frame(minWidth: 44, minHeight: 44)
                }
                    .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel(scheduledOn == nil ? "收进待安排" : "加入今天")
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .padding(12)
        .background(NotebookTheme.paper, in: RoundedRectangle(cornerRadius: 10))
        .overlay { PencilBorder().stroke(NotebookTheme.line, lineWidth: 1) }
    }

    private func add() {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            try store.save(TodoTask(title: title, scheduledOn: scheduledOn == nil ? nil : LocalDay.string()))
            title = ""
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
struct TaskRowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    let task: TodoTask
    let edit: () -> Void

    private var children: [TodoTask] { store.workspace.tasks.filter { $0.parentId == task.id } }
    private var completionAnimation: Animation? {
        systemReduceMotion || store.workspace.settings.reduceMotion ? nil : .easeOut(duration: 0.18)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if children.isEmpty {
                Button { store.toggle(task) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(task.status == .done ? NotebookTheme.butter : NotebookTheme.page)
                        PencilBorder().stroke(NotebookTheme.pencil, lineWidth: 1.4)
                        if task.status == .done {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(NotebookTheme.ink)
                                .transition(.scale(scale: 0.7).combined(with: .opacity))
                        } else if task.status == .doing {
                            Circle().fill(NotebookTheme.accent).frame(width: 7, height: 7)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .frame(minWidth: 44, minHeight: 44)
                    .animation(completionAnimation, value: task.status)
                }
                .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                .accessibilityLabel("\(task.status == .done ? "撤回完成" : "完成任务")：\(task.title)")
                .accessibilityValue(task.status.label)
            } else {
                Image(systemName: "square.stack.3d.up")
                    .foregroundStyle(Color.taskloomGreen)
                    .frame(width: 32, height: 44)
                    .accessibilityHidden(true)
            }
            Button(action: edit) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(task.title).foregroundStyle(NotebookTheme.ink)
                        .strikethrough(task.status == .done)
                        .opacity(task.status == .done ? 0.65 : 1)
                        .animation(completionAnimation, value: task.status)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(task.category.label) · \(task.status.label)\(task.important ? " · 重要" : "")\(task.urgent ? " · 紧急" : "")")
                        .font(.caption).foregroundStyle(.secondary)
                    if let parent = store.workspace.tasks.first(where: { $0.id == task.parentId }) {
                        Text("来自：\(parent.title)").font(.caption).foregroundStyle(.secondary)
                    } else if let project = store.workspace.projects.first(where: { $0.id == task.projectId }) {
                        Text(project.title).font(.caption).foregroundStyle(.secondary)
                    }
                    if let day = task.scheduledOn {
                        Text("安排：\(day)").font(.caption).foregroundStyle(.secondary)
                    }
                    if let due = task.dueOn {
                        Text("截止：\(due)").font(.caption).foregroundStyle(.secondary)
                    }
                    if !task.nextStep.isEmpty && task.status != .done {
                        Text("下一步：\(task.nextStep)").font(.subheadline).foregroundStyle(Color.taskloomGreen)
                    }
                    if !children.isEmpty {
                        let progress = WorkspaceRules.progress(of: task.id, in: store.workspace)
                        ProgressView(value: progress.ratio)
                            .animation(completionAnimation, value: progress.completed)
                        Text("已完成 \(progress.completed) / \(progress.total) 个步骤")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
            .accessibilityHint("打开任务详情")
            Menu {
                Button("编辑任务", action: edit)
                if task.status != .done {
                    Button("安排到今天") { store.schedule(task, on: LocalDay.string()) }
                    Button("安排到明天") {
                        var calendar = Calendar(identifier: .gregorian)
                        calendar.timeZone = .current
                        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) {
                            store.schedule(task, on: LocalDay.string(from: tomorrow))
                        }
                    }
                    Button("移至待安排") { store.schedule(task, on: nil) }
                }
            } label: {
                Image(systemName: "ellipsis").frame(minWidth: 32, minHeight: 44)
            }
            .accessibilityLabel("\(task.title)的操作")
        }
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { NotebookRule() }
        .listRowSeparator(.hidden)
        .listRowBackground(NotebookTheme.page)
    }
}

struct EmptyTasksView: View {
    let title: String
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .listRowSeparator(.hidden)
        .listRowBackground(NotebookTheme.page)
    }
}

@MainActor
struct LocalDataNote: View {
    @EnvironmentObject private var store: WorkspaceStore
    var body: some View {
        Section {
            Label(store.lastSavedAt == nil ? "数据仅保存在这台设备" : "已保存在这台设备", systemImage: "internaldrive")
                .font(.footnote).foregroundStyle(.secondary)
        } header: { EmptyView() } footer: {
            Text("当前为本地试用版，没有跨设备同步。卸载 App 可能丢失数据，重要事项请另留副本。")
        }
    }
}
