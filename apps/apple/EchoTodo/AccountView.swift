import SwiftUI

@MainActor
struct AccountSettingsSection: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var isRegisterMode = false
    @State private var username = ""
    @State private var password = ""
    @State private var nickname = ""
    @State private var editNickname = ""
    @State private var showChangePassword = false
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var editingServer = false
    @State private var serverInput = ""
    @State private var localMessage: String?

    private var busy: Bool { store.authBusy || store.isLoading || store.isSaving }

    var body: some View {
        Group {
            if store.isLoggedIn, let user = store.currentUser {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: store.hasConflict ? "exclamationmark.triangle" : "cloud.fill")
                                .foregroundStyle(store.hasConflict ? .red : NotebookTheme.accent)
                            Text(user.nickname.isEmpty ? user.username : user.nickname)
                                .font(.headline)
                        }
                        Text("@\(user.username) · \(statusLabel)")
                            .font(.footnote)
                            .foregroundStyle(NotebookTheme.pencil)
                    }

                    if store.syncMode == .migration, let migration = store.pendingMigration {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("检测到本机原有 \(migration.local.projects.count) 个项目、\(migration.local.tasks.count) 项任务，而云端工作区目前为空。迁移前会自动备份本机数据，游客副本仍保留。")
                                .font(.footnote)
                                .foregroundStyle(NotebookTheme.pencil)
                            Button("备份并迁移本机记录到云端") {
                                Task { _ = await store.migrateLocalToCloud() }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(busy)
                            Button("保留本机，使用空白云端") {
                                Task { _ = await store.useCloudWorkspace() }
                            }
                            .disabled(busy)
                        }
                        .padding(.vertical, 4)
                    } else if store.hasConflict {
                        Button("刷新云端数据并核对") {
                            Task { await store.reload() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                    } else {
                        Button(store.isSyncing ? "同步中…" : "立即同步") {
                            Task { await store.syncFromCloud() }
                        }
                        .disabled(busy || store.isSyncing)
                    }

                    Button("退出登录", role: .destructive) {
                        Task { await store.logout() }
                    }
                    .disabled(busy)
                } header: {
                    NotebookHeading(title: "云端账号")
                } footer: {
                    statusFooter
                }

                Section {
                    HStack {
                        TextField("显示昵称", text: $editNickname)
                            .disabled(busy)
                        Button("保存") {
                            Task {
                                localMessage = nil
                                _ = await store.updateNickname(editNickname)
                            }
                        }
                        .disabled(busy || editNickname.trimmingCharacters(in: .whitespacesAndNewlines) == user.nickname)
                    }
                    .onAppear { editNickname = user.nickname }
                    .onChange(of: user.nickname) { next in editNickname = next }

                    DisclosureGroup("修改密码", isExpanded: $showChangePassword) {
                        SecureField("当前密码", text: $currentPassword).disabled(busy)
                        SecureField("新密码（至少 8 位）", text: $newPassword).disabled(busy)
                        SecureField("确认新密码", text: $confirmPassword).disabled(busy)
                        Button("确认修改密码") {
                            submitPasswordChange()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || currentPassword.isEmpty || newPassword.isEmpty)
                    }
                } header: {
                    NotebookHeading(title: "个人资料与安全")
                }
            } else {
                Section {
                    Picker("模式", selection: $isRegisterMode) {
                        Text("登录").tag(false)
                        Text("注册").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(busy)

                    TextField("用户名（3–64 位字母数字）", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(busy)

                    if isRegisterMode {
                        TextField("昵称", text: $nickname)
                            .disabled(busy)
                    }

                    SecureField("密码（至少 8 位）", text: $password)
                        .disabled(busy)

                    Button(busy ? "处理中…" : (isRegisterMode ? "创建账号并登录" : "登录云端工作区")) {
                        submitAuth()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy)
                } header: {
                    NotebookHeading(title: "云端账号")
                } footer: {
                    statusFooter
                }
            }

            Section {
                HStack {
                    Text(store.apiBaseURL)
                        .font(.footnote)
                        .foregroundStyle(NotebookTheme.pencil)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(editingServer ? "收起" : "修改") {
                        editingServer.toggle()
                        serverInput = store.apiBaseURL
                    }
                    .disabled(busy)
                }
                if editingServer {
                    TextField(defaultCloudAPIBaseURL, text: $serverInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .disabled(busy)
                    HStack {
                        Button("恢复默认") { serverInput = defaultCloudAPIBaseURL }
                            .disabled(busy)
                        Spacer()
                        Button("应用地址") {
                            Task {
                                if await store.updateAPIBaseURL(serverInput) {
                                    editingServer = false
                                    localMessage = nil
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                    }
                }
            } header: {
                NotebookHeading(title: "服务端地址")
            } footer: {
                Text("未登录保存在本机；登录后任务、项目与设置自动同步云端，反馈偏好保存在本机。")
            }
        }
    }

    @ViewBuilder
    private var statusFooter: some View {
        if let err = localMessage ?? store.authError {
            Text(err).foregroundStyle(.red)
        } else if let notice = store.syncNotice {
            Text(notice).foregroundStyle(NotebookTheme.pencil)
        } else {
            Text("登录即可与 Web / 桌面端共享同一份云端工作区。")
        }
    }

    private var statusLabel: String {
        if store.hasConflict { return "云端有新版本，请刷新核对" }
        if store.syncMode == .migration { return "等待确认迁移" }
        if store.isSyncing { return "同步中…" }
        if store.isSaving { return "保存中…" }
        return "云端已连接"
    }

    private func submitAuth() {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, !password.isEmpty else {
            localMessage = "请输入用户名和密码。"
            return
        }
        if isRegisterMode && nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            localMessage = "请输入昵称。"
            return
        }
        localMessage = nil
        Task {
            let ok: Bool
            if isRegisterMode {
                ok = await store.register(username: user, password: password, nickname: nickname)
            } else {
                ok = await store.login(username: user, password: password)
            }
            if ok { password = "" }
        }
    }

    private func submitPasswordChange() {
        guard newPassword.utf8.count >= 8, newPassword.utf8.count <= 72 else {
            localMessage = "新密码需为 8–72 字节。"
            return
        }
        guard newPassword == confirmPassword else {
            localMessage = "两次输入的新密码不一致。"
            return
        }
        localMessage = nil
        Task {
            if await store.changePassword(current: currentPassword, next: newPassword) {
                currentPassword = ""
                newPassword = ""
                confirmPassword = ""
                showChangePassword = false
            }
        }
    }
}
