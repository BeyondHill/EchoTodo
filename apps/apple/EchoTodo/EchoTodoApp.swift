import SwiftUI
import UIKit

@main
@MainActor
struct EchoTodoApp: App {
    @StateObject private var store = WorkspaceStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isReady {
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
                } else if store.isLoading {
                    ProgressView("正在读取工作区…")
                } else {
                    ContentUnavailableView {
                        Label("暂时无法读取数据", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(store.loadError ?? "请重试打开你的任务清单。")
                    } actions: {
                        Button("重试读取") { Task { await store.reload() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .environmentObject(store)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(NotebookTheme.accent)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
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
    }
}
