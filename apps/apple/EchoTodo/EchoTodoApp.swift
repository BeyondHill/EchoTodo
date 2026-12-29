import SwiftUI

#if os(macOS)
private enum AppSection: String, CaseIterable, Identifiable {
    case today
    case tasks
    case habits
    case projects
    case echoes

    var id: Self { self }

    var title: String {
        switch self {
        case .today: return "今天"
        case .tasks: return "任务"
        case .habits: return "打卡"
        case .projects: return "项目"
        case .echoes: return "回响"
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.max"
        case .tasks: return "checklist"
        case .habits: return "checkmark.seal"
        case .projects: return "folder"
        case .echoes: return "sparkles"
        }
    }
}
#endif

@main
@MainActor
struct EchoTodoApp: App {
    @StateObject private var store = WorkspaceStore()
    #if os(macOS)
    @State private var selectedSection: AppSection? = .today
    @State private var showingMacSettings = false
    @State private var quickNewTask: TodoTask?
    #endif

    var body: some Scene {
        #if os(macOS)
        WindowGroup {
            rootContent
        }
        .defaultSize(width: 1020, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建今日任务") {
                    guard store.isReady else { return }
                    quickNewTask = TodoTask(title: "", scheduledOn: LocalDay.string())
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("新建待安排任务") {
                    guard store.isReady else { return }
                    quickNewTask = TodoTask(title: "", scheduledOn: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("导航") {
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) {
                        selectedSection = section
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                if store.isLoggedIn {
                    Divider()
                    Button("立即同步云端") {
                        Task { await store.syncFromCloud() }
                    }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(store.isSyncing || store.isSaving)
                }
            }
        }

        Settings {
            FeedbackSettingsView(showsDismissButton: false)
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(NotebookTheme.accent)
                .frame(minWidth: 500, idealWidth: 520, minHeight: 520, idealHeight: 560)
        }
        #else
        WindowGroup {
            rootContent
        }
        #endif
    }

    private var rootContent: some View {
        Group {
            if store.isReady {
                #if os(macOS)
                macWorkspaceView
                #else
                iosTabView
                #endif
            } else if store.isLoading {
                ProgressView("正在读取工作区…")
                    #if os(macOS)
                    .frame(minWidth: 680, minHeight: 460)
                    #endif
            } else {
                ContentUnavailableView {
                    Label("暂时无法读取数据", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(store.loadError ?? "请重试打开你的任务清单。")
                } actions: {
                    Button("重试读取") { Task { await store.reload() } }
                        .buttonStyle(.borderedProminent)
                }
                #if os(macOS)
                .frame(minWidth: 680, minHeight: 460)
                #endif
            }
        }
        .environmentObject(store)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .tint(NotebookTheme.accent)
        .onReceive(NotificationCenter.default.publisher(for: PlatformLifecycle.didBecomeActiveNotification)) { _ in
            // TimelineView recalculates date-based lists when the app becomes active.
            if store.isReady { store.refreshDate() }
        }
        .alert("修改尚未保存", isPresented: Binding(
            get: { store.operationError != nil },
            set: { if !$0 { store.operationError = nil } }
        )) {
            Button("知道了", role: .cancel) { store.operationError = nil }
        } message: {
            Text(store.operationError ?? "")
        }
    }

    #if os(macOS)
    private var macWorkspaceView: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $selectedSection) { section in
                Label(section.title, systemImage: section.icon)
                    .badge(section == .habits ? RewardRules.unlockedCount(in: store.workspace) : 0)
            }
            .navigationSplitViewColumnWidth(min: 176, ideal: 196, max: 236)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Divider()
                    Button {
                        showingMacSettings = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: store.isLoggedIn ? "icloud.fill" : "person.crop.circle")
                                .foregroundStyle(NotebookTheme.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(store.currentUser.map { $0.nickname.isEmpty ? $0.username : $0.nickname } ?? "本机工作区")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(NotebookTheme.ink)
                                    .lineLimit(1)
                                Text(store.isLoggedIn ? (store.hasConflict ? "版本冲突 · 点击处理" : "云端已连接 · 设置") : "账号与设置")
                                    .font(.caption2)
                                    .foregroundStyle(store.hasConflict ? .red : NotebookTheme.pencil)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "gearshape")
                                .font(.caption)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .background(.regularMaterial)
            }
        } detail: {
            switch selectedSection ?? .today {
            case .today:
                TodayView()
            case .tasks:
                TasksView()
            case .habits:
                HabitsView()
            case .projects:
                ProjectsView()
            case .echoes:
                EchoesView()
            }
        }
        .frame(minWidth: 780, minHeight: 540)
        .sheet(isPresented: $showingMacSettings) {
            FeedbackSettingsView()
        }
        .sheet(item: $quickNewTask) { task in
            TaskEditorView(task: task)
        }
    }
    #else
    private var iosTabView: some View {
        TabView {
            TodayView()
                .tabItem { Label("今天", systemImage: "sun.max") }
            TasksView()
                .tabItem { Label("任务", systemImage: "checklist") }
            HabitsView()
                .tabItem { Label("打卡", systemImage: "checkmark.seal") }
                .badge(RewardRules.unlockedCount(in: store.workspace))
            ProjectsView()
                .tabItem { Label("项目", systemImage: "folder") }
            EchoesView()
                .tabItem { Label("回响", systemImage: "sparkles") }
        }
    }
    #endif
}
