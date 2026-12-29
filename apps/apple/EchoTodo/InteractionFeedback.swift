import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import AVFoundation

enum FeedbackPreferences {
    static let haptics = "echotodo.feedback.haptics"
    static let sound = "echotodo.feedback.sound"
}

@MainActor
enum TaskFeedback {
    // Retain the player until the short sound finishes. Ambient respects silent mode
    // and mixes with existing audio instead of interrupting it.
    private static var player: AVAudioPlayer?

    static func completed() {
        if UserDefaults.standard.object(forKey: FeedbackPreferences.haptics) as? Bool ?? true {
            #if os(iOS)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #elseif os(macOS)
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            #endif
        }
        if UserDefaults.standard.bool(forKey: FeedbackPreferences.sound) {
            _ = playSound()
        }
    }

    @discardableResult
    static func playSound() -> Bool {
        guard let asset = NSDataAsset(name: "TaskComplete") else { return false }
        do {
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            #endif
            player?.stop()
            let next = try AVAudioPlayer(data: asset.data)
            next.volume = 0.35
            next.prepareToPlay()
            player = next
            return next.play()
        } catch { return false }
    }
}

@MainActor
struct FeedbackSettingsView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FeedbackPreferences.haptics) private var haptics = true
    @AppStorage(FeedbackPreferences.sound) private var sound = false
    @State private var soundError = false
    @State private var saveError: String?
    var showsDismissButton = true

    var body: some View {
        NavigationStack {
            Form {
                AccountSettingsSection()
                Section {
                    Toggle("减少非必要动画", isOn: Binding(
                        get: { store.workspace.settings.reduceMotion },
                        set: { value in
                            Task {
                                do { try await store.setReduceMotion(value); saveError = nil }
                                catch { saveError = error.localizedDescription }
                            }
                        }
                    ))
                    .disabled(store.isSaving)
                    if let saveError { Text(saveError).foregroundStyle(.red) }
                } header: { NotebookHeading(title: "动画") } footer: {
                    #if os(macOS)
                    Text("同时遵循 macOS 的“减少动态效果”设置。")
                    #else
                    Text("同时遵循 iPhone 的“减少动态效果”设置。")
                    #endif
                }
                Section {
                    Toggle("完成时轻震动", isOn: $haptics)
                    Toggle("完成音效", isOn: $sound)
                    if sound {
                        Button("试听完成音效") { soundError = !TaskFeedback.playSound() }
                        if soundError { Text("音效暂时无法播放，请稍后重试。").foregroundStyle(NotebookTheme.pencil) }
                    }
                } header: { NotebookHeading(title: "完成反馈") } footer: {
                    #if os(macOS)
                    Text("仅在任务完成并保存成功后反馈。音效默认关闭，遵循系统音量；触觉反馈需在支持力度触控板的 Mac 上体验。")
                    #else
                    Text("仅在任务完成并保存成功后反馈。音效默认关闭，遵循静音模式和系统音量；震动需在真机体验。")
                    #endif
                }
            }
            .notebookFormStyle()
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
            .navigationTitle("账号与设置")
            .notebookInlineTitle()
            .toolbar {
                if showsDismissButton {
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                }
            }
        }
        .notebookSheetFrame(minWidth: 500, idealWidth: 540, minHeight: 460, idealHeight: 580)
    }
}
