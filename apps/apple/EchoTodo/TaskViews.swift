import SwiftUI

@MainActor
struct TodayView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var editingTask: TodoTask?
    @State private var showingFeedbackSettings = false
    @State private var selectedDay: String?
    @State private var showCompleted = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                let today = LocalDay.string()
                let day = selectedDay ?? today
                let tasks = WorkspaceRules.select(.today, in: store.workspace, today: day)
                let earlier = day == today ? WorkspaceRules.select(.overdue, in: store.workspace, today: today) : []
                List {
                    Section {
                        WeekStrip(day: day, today: today, tasks: tasks, showSettings: {
                            showingFeedbackSettings = true
                        }) { newDay in
                            selectedDay = newDay == today ? nil : newDay
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                        if day == today && (store.workspace.habits.contains(where: { $0.status == .active }) || !store.myHallHabits.isEmpty) {
                            TodayHabitsStrip(day: today)
                                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(NotebookTheme.page)
                        }
                        if day == today && store.isLoggedIn && !store.myTeamTasks.isEmpty {
                            TodayTeamTasksStrip()
                                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(NotebookTheme.page)
                        }
                        QuickCaptureView(scheduledOn: day)
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                    if tasks.isEmpty {
                        VStack(spacing: 8) {
                            Image("PaperLetter")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 132)
                                .accessibilityHidden(true)
                            Text(day == today ? "今天还没有安排" : "这天还没有安排")
                                .font(.system(.title3, design: .serif).weight(.semibold))
                                .foregroundStyle(NotebookTheme.ink)
                            Text("写下要做的事，或点右下角添加任务。")
                                .font(.subheadline)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }
                    group("正在进行", tasks.filter { $0.status == .doing })
                    group(day == today ? "今日重点" : "当天重点", tasks.filter { $0.status == .todo && $0.important })
                    group(day == today ? "今日待办" : "当天待办", tasks.filter { $0.status == .todo && !$0.important })
                    group("此前未完成", earlier, showSchedule: true)
                    completedGroup(tasks.filter { $0.status == .done })
                    LocalDataNote()
                }
                .notebookList()
                .onChange(of: day) { _, _ in showCompleted = false }
                .onChange(of: today) { _, newDay in
                    if selectedDay == newDay { selectedDay = nil }
                }
                .floatingTaskButton(label: day == today ? "添加今天的任务" : "添加 \(day) 的任务") {
                    editingTask = TodoTask(title: "", scheduledOn: day)
                }
            }
            .notebookHideNavigationBar()
            .sheet(item: $editingTask) { TaskEditorView(task: $0) }
            .sheet(isPresented: $showingFeedbackSettings) { FeedbackSettingsView() }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ tasks: [TodoTask], showSchedule: Bool = false) -> some View {
        if !tasks.isEmpty {
            Section {
                ForEach(tasks) { task in
                    TaskRowView(task: task, showSchedule: showSchedule) { editingTask = task }
                }
            } header: {
                NotebookHeading(title: "\(title) · \(tasks.count)")
            }
        }
    }

    @ViewBuilder
    private func completedGroup(_ tasks: [TodoTask]) -> some View {
        if !tasks.isEmpty {
            Section {
                Button {
                    withAnimation(store.workspace.settings.reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                        showCompleted.toggle()
                    }
                } label: {
                    HStack {
                        NotebookHeading(title: "已完成 · \(tasks.count)")
                        Spacer()
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(showCompleted ? 0 : -90))
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showCompleted ? "已展开" : "已收起")
                .listRowBackground(NotebookTheme.page)
                if showCompleted {
                    ForEach(tasks) { task in
                        TaskRowView(task: task, showSchedule: false) { editingTask = task }
                    }
                }
            }
        }
    }
}

// Dates are calendar labels. Keep arithmetic in the same fixed zone as OptionalDayField.
@MainActor
private struct WeekStrip: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: String
    let today: String
    let tasks: [TodoTask]
    let showSettings: () -> Void
    let select: (String) -> Void

    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LocalDay.calendarTimeZone
        calendar.firstWeekday = 2
        return calendar
    }

    private var markedDays: Set<String> {
        let parents = Set(store.workspace.tasks.compactMap(\.parentId))
        return Set(store.workspace.tasks.compactMap { parents.contains($0.id) ? nil : $0.scheduledOn })
    }

    private var completion: Int { tasks.filter { $0.status == .done }.count }
    private var transition: Animation? {
        reduceMotion || store.workspace.settings.reduceMotion ? nil : .easeOut(duration: 0.18)
    }

    var body: some View {
        if let date = LocalDay.date(from: day, timeZone: calendar.timeZone),
           let monday = calendar.dateInterval(of: .weekOfYear, for: date)?.start {
            let marked = markedDays
            VStack(spacing: 0) {
                coastHeader(date)
                HStack(spacing: 0) {
                    weekButton("chevron.left", label: "上一周", from: date, offset: -7)
                    ForEach(0..<7, id: \.self) { index in
                        if let item = calendar.date(byAdding: .day, value: index, to: monday) {
                            dayButton(item, index: index, markedDays: marked)
                        }
                    }
                    weekButton("chevron.right", label: "下一周", from: date, offset: 7)
                }
                .padding(.vertical, 6)
                .background {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(NotebookTheme.paper)
                        .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(NotebookTheme.line)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24).onEnded { value in
                        let delta = value.translation
                        guard abs(delta.width) > 36, abs(delta.width) > abs(delta.height) * 1.5 else { return }
                        move(from: date, days: delta.width < 0 ? 7 : -7)
                    }
                )
                .padding(.horizontal, 16)
                .padding(.top, -16)
                HStack(spacing: 14) {
                    ProgressView(value: Double(completion), total: Double(max(1, tasks.count)))
                        .accessibilityHidden(true)
                    Text("完成 \(completion) / \(tasks.count)")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(NotebookTheme.accent)
                        .layoutPriority(1)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .animation(transition, value: completion)
            }
            .foregroundStyle(NotebookTheme.ink)
        }
    }

    private func coastHeader(_ date: Date) -> some View {
        let label = "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
        let weekday = "星期\(weekdays[(calendar.component(.weekday, from: date) + 5) % 7])"
        return ZStack(alignment: .topLeading) {
            Color.clear.aspectRatio(2.27, contentMode: .fit).frame(maxHeight: 228)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(day == today ? "今天" : label)
                            .font(.system(.largeTitle, design: .serif).weight(.bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(day == today ? "\(label)  \(weekday)" : weekday)
                            .font(.subheadline.weight(.semibold))
                            .shadow(color: .black.opacity(0.65), radius: 1, y: 1)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                    if day != today {
                        Button { select(today) } label: {
                            Text("回到今天")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(NotebookTheme.paper, in: Capsule())
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)
                Spacer(minLength: 0)
                Button(action: showSettings) {
                    Image(systemName: "gearshape")
                        .font(.body.weight(.medium))
                        .frame(width: 36, height: 36)
                        .background(NotebookTheme.paper, in: Circle())
                        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("交互设置")
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .background {
            GeometryReader { area in
                let sea = Color(red: 0.05, green: 0.2, blue: 0.37)
                Image("Coast")
                    .resizable()
                    .scaledToFill()
                    .frame(width: area.size.width, height: area.size.height, alignment: .trailing)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: sea.opacity(0.7), location: 0),
                                .init(color: sea.opacity(0.63), location: 0.39),
                                .init(color: .clear, location: 0.64)
                            ],
                            startPoint: .leading, endPoint: .trailing
                        )
                    }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }

    private func dayButton(_ date: Date, index: Int, markedDays: Set<String>) -> some View {
        let key = LocalDay.string(from: date, timeZone: calendar.timeZone)
        let selected = key == day
        let marked = markedDays.contains(key)
        return Button { select(key) } label: {
            VStack(spacing: 3) {
                Text(weekdays[index]).font(.caption).foregroundStyle(NotebookTheme.pencil)
                Text("\(calendar.component(.day, from: date))")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 34, minHeight: 34)
                    .foregroundStyle(selected ? NotebookTheme.seal : NotebookTheme.ink)
                    .background {
                        if selected || key == today {
                            Circle().fill(selected ? NotebookTheme.softSeal : NotebookTheme.softBlue)
                                .overlay {
                                    if selected {
                                        InkLoop()
                                            .stroke(NotebookTheme.seal, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                                            .padding(-1)
                                    }
                                }
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                Circle().fill(marked ? NotebookTheme.accent : Color.clear).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(key) 星期\(weekdays[index])\(key == today ? " 今天" : "")")
        .accessibilityValue(marked ? "有安排" : "无安排")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func weekButton(_ icon: String, label: String, from day: Date, offset: Int) -> some View {
        Button { move(from: day, days: offset) } label: {
            Image(systemName: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(NotebookTheme.pencil)
                .frame(minWidth: 28, maxWidth: 36, minHeight: 58)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func move(from date: Date, days: Int) {
        guard let next = calendar.date(byAdding: .day, value: days, to: date),
              calendar.component(.era, from: next) == 1,
              (1...9999).contains(calendar.component(.year, from: next)) else { return }
        select(LocalDay.string(from: next, timeZone: calendar.timeZone))
    }
}

@MainActor
private struct FloatingTaskButton: ViewModifier {
    @EnvironmentObject private var store: WorkspaceStore
    let label: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, 80, for: .scrollContent)
            .overlay(alignment: .bottomTrailing) {
                Button(action: action) {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .frame(width: 56, height: 56)
                        .foregroundStyle(NotebookTheme.onAccent)
                        .background(NotebookTheme.accent, in: Circle())
                        .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
                }
                .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                .accessibilityLabel(label)
                .padding(.trailing, 20)
                .padding(.bottom, 14)
            }
    }
}

private extension View {
    @MainActor
    func floatingTaskButton(label: String, action: @escaping () -> Void) -> some View {
        modifier(FloatingTaskButton(label: label, action: action))
    }
}

@MainActor
struct TasksView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var filter: TaskListFilter = .all
    @State private var projectFilter: String? = nil
    @State private var showAllCompleted = false
    @State private var query = ""
    @State private var editingTask: TodoTask?
    private let filters: [TaskListFilter] = [.all, .inbox, .future]

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var activeProjectTitle: String {
        guard let projectFilter else { return "全部项目" }
        if projectFilter == "__none__" { return "个人待办" }
        return store.workspace.projects.first { $0.id == projectFilter }?.title ?? "全部项目"
    }

    private func matchingTasks() -> [TodoTask] {
        var tasks = WorkspaceRules.select(filter, in: store.workspace, today: LocalDay.string())
        if filter == .all, let pf = projectFilter {
            if pf == "__none__" {
                tasks = tasks.filter { $0.projectId == nil }
            } else if store.workspace.projects.contains(where: { $0.id == pf }) {
                tasks = tasks.filter { $0.projectId == pf }
            }
        }
        let term = searchTerm
        if term.isEmpty { return tasks }
        let projects = Set(store.workspace.projects.filter { $0.title.localizedStandardContains(term) }.map(\.id))
        return tasks.filter { task in
            task.title.localizedStandardContains(term) ||
            task.description.localizedStandardContains(term) ||
            task.nextStep.localizedStandardContains(term) ||
            projects.contains(task.projectId ?? "")
        }
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: Date(), by: 60)) { _ in
                let tasks = matchingTasks()
                let pendingTasks = tasks.filter { $0.status != .done }
                let doneTasks = tasks.filter { $0.status == .done }
                let doingCount = pendingTasks.filter { $0.status == .doing }.count
                List {
                    Section {
                        Picker("任务范围", selection: $filter) {
                            ForEach(filters, id: \.self) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        if filter == .all {
                            HStack(spacing: 8) {
                                Label("待办 \(pendingTasks.count)", systemImage: "circle")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(NotebookTheme.accent)
                                if doingCount > 0 {
                                    Text("进行中 \(doingCount)")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                                Text("已完成 \(doneTasks.count)")
                                    .font(.caption)
                                    .foregroundStyle(NotebookTheme.pencil)
                                Spacer()
                                Menu {
                                    Button("全部项目") { projectFilter = nil }
                                    Button("个人待办（未归属项目）") { projectFilter = "__none__" }
                                    if !store.workspace.projects.isEmpty {
                                        Divider()
                                        ForEach(store.workspace.projects) { p in
                                            Button(p.title) { projectFilter = p.id }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder")
                                        Text(activeProjectTitle).lineLimit(1)
                                        Image(systemName: "chevron.down").font(.caption2)
                                    }
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(NotebookTheme.paper, in: Capsule())
                                    .overlay(Capsule().stroke(NotebookTheme.line, lineWidth: 1))
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                        }
                        QuickCaptureView(scheduledOn: nil)
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                    if filter == .all {
                        Section {
                            if pendingTasks.isEmpty {
                                if !doneTasks.isEmpty && searchTerm.isEmpty {
                                    VStack(spacing: 10) {
                                        Image(systemName: "sparkles")
                                            .font(.title2)
                                            .foregroundStyle(NotebookTheme.accent)
                                        Text("手头待办已全部清空")
                                            .font(.system(.headline, design: .serif).weight(.semibold))
                                            .foregroundStyle(NotebookTheme.ink)
                                        Text("已累计完成 \(doneTasks.count) 件事，念念不忘，必有回响。")
                                            .font(.subheadline)
                                            .foregroundStyle(NotebookTheme.pencil)
                                            .multilineTextAlignment(.center)
                                        HStack(spacing: 10) {
                                            Button("记一件新事") { editingTask = TodoTask(title: "") }
                                                .buttonStyle(.borderedProminent)
                                                .controlSize(.small)
                                            Button(showAllCompleted ? "收起已完成" : "查看已完成 (\(doneTasks.count))") {
                                                withAnimation(store.workspace.settings.reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                                                    showAllCompleted.toggle()
                                                }
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                        }
                                        .padding(.top, 4)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(NotebookTheme.paper)
                                } else if searchTerm.isEmpty {
                                    EmptyTasksView(title: "这里还没有任务", message: "未确定时间的事，可以先记在待安排。")
                                } else {
                                    EmptyTasksView(title: "没有匹配的任务", message: "换个关键词，或切换筛选条件。")
                                }
                            }
                            ForEach(pendingTasks) { task in
                                TaskRowView(task: task) { editingTask = task }
                            }
                        } header: { NotebookHeading(title: "待办任务 · \(pendingTasks.count) 件") }
                        if !doneTasks.isEmpty {
                            let expanded = showAllCompleted || !searchTerm.isEmpty
                            Section {
                                Button {
                                    withAnimation(store.workspace.settings.reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                                        showAllCompleted.toggle()
                                    }
                                } label: {
                                    HStack {
                                        NotebookHeading(title: "已完成 · \(doneTasks.count) 件")
                                        Spacer()
                                        Image(systemName: "chevron.down")
                                            .rotationEffect(.degrees(expanded ? 0 : -90))
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityValue(expanded ? "已展开" : "已收起")
                                .listRowBackground(NotebookTheme.page)
                                if expanded {
                                    ForEach(doneTasks) { task in
                                        TaskRowView(task: task) { editingTask = task }
                                    }
                                }
                            }
                        }
                    } else {
                        Section {
                            if tasks.isEmpty {
                                if searchTerm.isEmpty {
                                    EmptyTasksView(title: "这里还没有任务", message: "未确定时间的事，可以先记在待安排。")
                                } else {
                                    EmptyTasksView(title: "没有匹配的任务", message: "换个关键词，或切换到全部任务。")
                                }
                            }
                            ForEach(tasks) { task in
                                TaskRowView(task: task) { editingTask = task }
                            }
                        } header: { NotebookHeading(title: "\(filter.label) · \(tasks.count) 件") }
                    }
                    LocalDataNote()
                }
                .notebookList()
            }
            .navigationTitle("任务")
            .searchable(text: $query, prompt: "搜索任务、项目或说明")
            .floatingTaskButton(label: "添加任务") { editingTask = TodoTask(title: "") }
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

    private var destination: String {
        guard let scheduledOn else { return "待安排" }
        return scheduledOn == LocalDay.string() ? "今天" : scheduledOn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "pencil.line").foregroundStyle(NotebookTheme.accent).accessibilityHidden(true)
                TextField(scheduledOn == nil ? "记一件事，稍后安排" : "为\(destination)添加任务", text: $title)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .accessibilityLabel("快速添加任务标题")
                if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: add) {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                    .accessibilityLabel("加入\(destination)")
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(minHeight: 46)
        .padding(.horizontal, 12)
        .background(NotebookTheme.paper, in: PaperOutline())
        .overlay { PaperOutline().stroke(NotebookTheme.line, lineWidth: 1.2).allowsHitTesting(false) }
    }

    private func add() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !store.isSaving else { return }
        Task {
            do {
                try await store.save(TodoTask(title: trimmed, scheduledOn: scheduledOn))
                title = ""
                error = nil
            } catch { self.error = error.localizedDescription }
        }
    }
}

@MainActor
struct TaskRowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var showingDatePicker = false
    let task: TodoTask
    let showSchedule: Bool
    let edit: () -> Void

    init(task: TodoTask, showSchedule: Bool = true, edit: @escaping () -> Void) {
        self.task = task
        self.showSchedule = showSchedule
        self.edit = edit
    }

    private var hasChildren: Bool { store.workspace.tasks.contains { $0.parentId == task.id } }
    private var done: Bool { task.status == .done }
    private var completionAnimation: Animation? {
        systemReduceMotion || store.workspace.settings.reduceMotion ? nil : .easeOut(duration: 0.18)
    }

    private var detail: String {
        var labels: [String] = []
        if task.urgent && !done { labels.append("紧急") }
        if task.status == .doing { labels.append("进行中") }
        if let due = task.dueOn, !done { labels.append("\(due) 截止") }
        if showSchedule, let day = task.scheduledOn { labels.append(day) }
        if let parent = store.workspace.tasks.first(where: { $0.id == task.parentId }) {
            labels.append(parent.title)
        } else if let project = store.workspace.projects.first(where: { $0.id == task.projectId }) {
            labels.append(project.title)
        }
        labels.append(task.category.label)
        return labels.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if hasChildren {
                Image(systemName: "square.stack.3d.up")
                    .foregroundStyle(NotebookTheme.accent)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            } else {
                Button { store.toggle(task) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(task.status == .todo ? NotebookTheme.pencil : NotebookTheme.accent)
                        .overlay {
                            if task.status == .doing {
                                Circle().fill(NotebookTheme.accent).frame(width: 8, height: 8)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .animation(completionAnimation, value: task.status)
                }
                .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                .accessibilityLabel("\(done ? "撤回完成" : "完成任务")，\(task.title)")
                .accessibilityValue(task.status.label)
            }
            Button(action: edit) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(task.title)
                            .font(.body.weight(.medium))
                            .lineLimit(2)
                            .strikethrough(done)
                            .foregroundStyle(done ? NotebookTheme.pencil : NotebookTheme.ink)
                            .animation(completionAnimation, value: task.status)
                        if task.important && !done {
                            Image(systemName: "star.fill")
                                .foregroundStyle(NotebookTheme.butter)
                                .overlay {
                                    Image(systemName: "star")
                                        .foregroundStyle(NotebookTheme.accent)
                                        .accessibilityHidden(true)
                                }
                                .font(.caption)
                                .accessibilityLabel("重要")
                        }
                    }
                    if !task.nextStep.isEmpty && !done {
                        Text(task.nextStep)
                            .lineLimit(1)
                            .font(.subheadline)
                            .foregroundStyle(NotebookTheme.accent)
                            .accessibilityLabel("下一步，\(task.nextStep)")
                    }
                    Text(detail).font(.caption).foregroundStyle(NotebookTheme.pencil).lineLimit(1)
                    if hasChildren {
                        let progress = WorkspaceRules.progress(of: task.id, in: store.workspace)
                        HStack {
                            ProgressView(value: progress.ratio)
                                .animation(completionAnimation, value: progress.completed)
                                .accessibilityHidden(true)
                            Text("\(progress.completed) / \(progress.total)")
                                .font(.caption).foregroundStyle(NotebookTheme.pencil)
                                .accessibilityLabel("已完成 \(progress.completed) / \(progress.total) 个步骤")
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
            .accessibilityHint("打开任务详情")
            Menu {
                Button("编辑任务", action: edit)
                if !done {
                    Button("改期") { showingDatePicker = true }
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
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            #if os(macOS)
            .menuStyle(.borderlessButton)
            .frame(width: 44)
            #endif
            .accessibilityLabel("\(task.title)的操作")
        }
        .padding(.vertical, 8)
        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
        .listRowSeparatorTint(NotebookTheme.line)
        .listRowBackground(task.status == .doing ? NotebookTheme.softBlue : NotebookTheme.paper)
        .swipeActions(edge: .leading) {
            if !hasChildren {
                Button { store.toggle(task) } label: {
                    Label(done ? "撤回" : "完成", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(NotebookTheme.accent)
            }
        }
        .swipeActions(edge: .trailing) {
            if !done {
                Button { showingDatePicker = true } label: {
                    Label("改期", systemImage: "calendar")
                }
                .tint(NotebookTheme.pencil)
            }
        }
        .sheet(isPresented: $showingDatePicker) {
            ScheduleSheet(task: task)
        }
    }
}

@MainActor
private struct ScheduleSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let task: TodoTask
    @State private var selection: Date
    @State private var error: String?

    init(task: TodoTask) {
        self.task = task
        let initial = task.scheduledOn ?? LocalDay.string()
        _selection = State(initialValue: LocalDay.date(from: initial, timeZone: LocalDay.calendarTimeZone) ?? Date())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("安排日期", selection: $selection, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.calendar, Calendar(identifier: .gregorian))
                    .environment(\.timeZone, LocalDay.calendarTimeZone)
                    .padding(.horizontal)
            }
            .navigationTitle("改期")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isSaving ? "保存中…" : "保存") {
                        guard var current = store.workspace.tasks.first(where: { $0.id == task.id }) else {
                            error = "任务不存在。"
                            return
                        }
                        current.scheduledOn = LocalDay.string(from: selection, timeZone: LocalDay.calendarTimeZone)
                        Task {
                            do { try await store.save(current); dismiss() }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                    .disabled(store.isSaving)
                }
            }
            .saveFailureAlert($error)
        }
        .notebookSheetFrame(minWidth: 380, idealWidth: 420, minHeight: 420, idealHeight: 460)
        .presentationDetents([.height(454), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(22)
    }
}

struct EmptyTasksView: View {
    let title: String
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "checklist").font(.title2).foregroundStyle(NotebookTheme.accent).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(NotebookTheme.pencil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .notebookCard()
        .listRowSeparator(.hidden)
        .listRowBackground(NotebookTheme.page)
    }
}

@MainActor
struct LocalDataNote: View {
    @EnvironmentObject private var store: WorkspaceStore
    var body: some View {
        Section {
            if store.hasConflict {
                Label("云端已有更新，请先在设置中刷新核对", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.red)
            } else if store.syncMode == .migration {
                Label("已登录云端，请到设置确认本地记录迁移", systemImage: "icloud.and.arrow.up")
                    .font(.footnote).foregroundStyle(NotebookTheme.accent)
            } else if store.isCloudMode, let user = store.currentUser {
                let name = user.nickname.isEmpty ? user.username : user.nickname
                Label(store.isSyncing ? "正在同步云端…" : "已连接云端 · \(name)", systemImage: "icloud")
                    .font(.footnote).foregroundStyle(NotebookTheme.pencil)
            } else {
                Label(store.lastSavedAt == nil ? "数据仅保存在这台设备" : "已保存在这台设备", systemImage: "internaldrive")
                    .font(.footnote).foregroundStyle(NotebookTheme.pencil)
            }
        } header: { EmptyView() } footer: {
            if store.isCloudMode {
                Text("项目、任务与工作区设置保存在云端，并会定时及返回前台自动同步。")
            } else {
                Text("未登录保存在本机；可在“今天”页右上角设置中登录云端工作区。卸载 App 可能丢失本机数据。")
            }
        }
    }
}
