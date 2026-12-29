import SwiftUI

private let rewardAmber = Color(red: 0.71, green: 0.50, blue: 0.14)

@MainActor
struct RewardBannerStrip: View {
    @EnvironmentObject private var store: WorkspaceStore
    let reward: TodoReward
    var onRedeem: () -> Void
    var onEdit: (() -> Void)? = nil

    var body: some View {
        let prog = RewardRules.progress(of: reward, in: store.workspace)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(prog.unlocked ? "✨ 已达成可兑现" : "🎁 阶段奖励")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(rewardAmber.opacity(0.16), in: Capsule())
                    .foregroundStyle(rewardAmber)
                Text(reward.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(NotebookTheme.ink)
                    .lineLimit(1)
                Spacer()
                if reward.status == .active && prog.unlocked {
                    Button("兑现奖励") { onRedeem() }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(rewardAmber, in: Capsule())
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                        .disabled(store.isSaving)
                } else if let onEdit, reward.status == .active {
                    Button("调整") { onEdit() }
                        .font(.caption)
                        .foregroundStyle(NotebookTheme.pencil)
                        .buttonStyle(.plain)
                        .disabled(store.isSaving)
                }
            }
            HStack(spacing: 8) {
                ProgressView(value: prog.ratio)
                    .tint(rewardAmber)
                Text(prog.label)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(NotebookTheme.pencil)
            }
        }
        .padding(10)
        .background(
            rewardAmber.opacity(prog.unlocked ? 0.14 : 0.08),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(rewardAmber.opacity(prog.unlocked ? 0.5 : 0.24), lineWidth: 1)
        }
    }
}

@MainActor
struct RewardsTabSection: View {
    @EnvironmentObject private var store: WorkspaceStore
    var onCreate: () -> Void
    var onEdit: (TodoReward) -> Void
    var onRedeem: (TodoReward) -> Void
    var onDelete: (TodoReward) -> Void

    private var unlockedRewards: [TodoReward] {
        store.workspace.rewards.filter {
            $0.status == .active && RewardRules.progress(of: $0, in: store.workspace).unlocked
        }
    }

    private var pendingRewards: [TodoReward] {
        store.workspace.rewards.filter {
            $0.status == .active && !RewardRules.progress(of: $0, in: store.workspace).unlocked
        }
    }

    private var redeemedRewards: [TodoReward] {
        store.workspace.rewards
            .filter { $0.status == .redeemed }
            .sorted { ($0.redeemedOn ?? "") > ($1.redeemedOn ?? "") }
    }

    var body: some View {
        if store.workspace.rewards.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "gift.circle")
                    .font(.system(size: 40))
                    .foregroundStyle(rewardAmber)
                Text("还没有设定心愿奖励")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(NotebookTheme.ink)
                Text("给习惯打卡或正在推进的项目，留一份达成后的小犒劳。进度会随真实坚持自动解锁，兑现后收入回响纪念册。")
                    .font(.subheadline)
                    .foregroundStyle(NotebookTheme.pencil)
                    .multilineTextAlignment(.center)
                Button("设定第一个心愿奖励") { onCreate() }
                    .buttonStyle(.borderedProminent)
                    .tint(rewardAmber)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .listRowSeparator(.hidden)
            .listRowBackground(NotebookTheme.page)
        } else {
            if !unlockedRewards.isEmpty {
                Section {
                    ForEach(unlockedRewards) { reward in
                        rewardCard(reward, state: .unlocked)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                } header: {
                    NotebookHeading(title: "✨ 待兑现（\(unlockedRewards.count)）")
                }
            }

            if !pendingRewards.isEmpty {
                Section {
                    ForEach(pendingRewards) { reward in
                        rewardCard(reward, state: .pending)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                } header: {
                    NotebookHeading(title: "🌱 正在蓄力（\(pendingRewards.count)）")
                }
            }

            if !redeemedRewards.isEmpty {
                Section {
                    ForEach(redeemedRewards) { reward in
                        rewardCard(reward, state: .redeemed)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                    }
                } header: {
                    NotebookHeading(title: "🏅 已兑现的回响（\(redeemedRewards.count)）")
                }
            }
        }
    }

    private enum CardVisualState { case unlocked, pending, redeemed }

    private func rewardCard(_ reward: TodoReward, state: CardVisualState) -> some View {
        let prog = RewardRules.progress(of: reward, in: store.workspace)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(state == .redeemed ? "已兑现 · \(reward.redeemedOn ?? "")" : reward.targetKind.label)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                (state == .redeemed ? HabitColor.sage.swiftUIColor : rewardAmber).opacity(0.15),
                                in: Capsule()
                            )
                            .foregroundStyle(state == .redeemed ? HabitColor.sage.swiftUIColor : rewardAmber)
                        Text(reward.title)
                            .font(.headline)
                            .foregroundStyle(NotebookTheme.ink)
                    }
                    Text("\(state == .redeemed ? "来自" : "关联")「\(prog.targetName)」 · \(prog.label)")
                        .font(.caption)
                        .foregroundStyle(NotebookTheme.pencil)
                    if !reward.note.isEmpty {
                        Text(state == .redeemed ? "“\(reward.note)”" : reward.note)
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                }
                Spacer()
                Menu {
                    if state != .redeemed {
                        Button("编辑") { onEdit(reward) }
                    }
                    Button("删除", role: .destructive) { onDelete(reward) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }

            if state == .pending {
                ProgressView(value: prog.ratio)
                    .tint(rewardAmber)
            } else if state == .unlocked {
                Button {
                    onRedeem(reward)
                } label: {
                    HStack {
                        Image(systemName: "sparkles")
                        Text("兑现这份心愿")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(rewardAmber, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(store.isSaving)
            }
        }
        .notebookCard()
    }
}

@MainActor
struct RewardEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    let reward: TodoReward?
    let defaultTargetKind: RewardTargetKind?
    let defaultTargetID: String?

    @State private var targetKind: RewardTargetKind
    @State private var targetID: String
    @State private var targetDays: Int
    @State private var title: String
    @State private var note: String
    @State private var errorMessage: String?

    init(
        reward: TodoReward? = nil,
        defaultTargetKind: RewardTargetKind? = nil,
        defaultTargetID: String? = nil
    ) {
        self.reward = reward
        self.defaultTargetKind = defaultTargetKind
        self.defaultTargetID = defaultTargetID
        _targetKind = State(initialValue: reward?.targetKind ?? defaultTargetKind ?? .habit)
        _targetID = State(initialValue: reward?.targetId ?? defaultTargetID ?? "")
        _targetDays = State(initialValue: reward?.targetDays ?? 7)
        _title = State(initialValue: reward?.title ?? "")
        _note = State(initialValue: reward?.note ?? "")
    }

    private var availableProjects: [TodoProject] {
        store.workspace.projects.filter { $0.status != .archived || $0.id == reward?.targetId }
    }

    private var hasTarget: Bool {
        targetKind == .habit ? !store.workspace.habits.isEmpty : !availableProjects.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("关联目标") {
                    Picker("目标类型", selection: $targetKind) {
                        ForEach(RewardTargetKind.allCases, id: \.self) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(reward != nil)

                    if targetKind == .habit {
                        if store.workspace.habits.isEmpty {
                            Text("还没有习惯，请先新建一个习惯再设定阶段奖励。")
                                .font(.footnote)
                                .foregroundStyle(NotebookTheme.pencil)
                        } else {
                            Picker("选择习惯", selection: $targetID) {
                                ForEach(store.workspace.habits) { habit in
                                    Text("\(habit.title)（已打卡 \(habit.checkins.count) 天）")
                                        .tag(habit.id)
                                }
                            }
                            .disabled(reward != nil)
                        }
                    } else {
                        if availableProjects.isEmpty {
                            Text("还没有可用项目，请先新建项目再设定完工奖励。")
                                .font(.footnote)
                                .foregroundStyle(NotebookTheme.pencil)
                        } else {
                            Picker("选择项目", selection: $targetID) {
                                ForEach(availableProjects) { project in
                                    Text(project.title).tag(project.id)
                                }
                            }
                            .disabled(reward != nil)
                        }
                    }
                }

                if targetKind == .habit {
                    Section("达成条件") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(RewardRules.presetDays, id: \.self) { days in
                                    Button("\(days) 天") {
                                        targetDays = days
                                    }
                                    .font(.caption.weight(targetDays == days ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        targetDays == days ? rewardAmber.opacity(0.18) : NotebookTheme.page,
                                        in: Capsule()
                                    )
                                    .foregroundStyle(targetDays == days ? rewardAmber : NotebookTheme.ink)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Stepper("累计打卡 \(targetDays) 天", value: $targetDays, in: 1...3650)
                    }
                }

                Section("心愿奖励内容") {
                    TextField("达成后奖励自己什么？（例如：买一本想看的书）", text: $title)
                    TextField("备注 / 心愿说明（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }

                if let reward {
                    Section {
                        Button("删除这项奖励", role: .destructive) {
                            Task {
                                do {
                                    try await store.deleteReward(reward.id)
                                    dismiss()
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            }
                        }
                        .disabled(store.isSaving)
                    }
                }
            }
            .notebookFormStyle()
            .navigationTitle(reward == nil ? "设定心愿奖励" : "编辑心愿奖励")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(
                            store.isSaving
                                || !hasTarget
                                || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                }
            }
            .onAppear { syncDefaultTarget() }
            .onChange(of: targetKind) { _, _ in syncDefaultTarget() }
            .saveFailureAlert($errorMessage)
        }
        .notebookSheetFrame(minWidth: 480, idealWidth: 540, minHeight: 420, idealHeight: 560)
    }

    private func syncDefaultTarget() {
        guard reward == nil else { return }
        if targetKind == .habit {
            if !store.workspace.habits.contains(where: { $0.id == targetID }) {
                targetID = store.workspace.habits.first?.id ?? ""
            }
        } else {
            if !availableProjects.contains(where: { $0.id == targetID }) {
                targetID = availableProjects.first?.id ?? ""
            }
        }
    }

    private func save() {
        var next = reward ?? TodoReward(
            title: title,
            note: note,
            targetKind: targetKind,
            targetId: targetID.isEmpty ? nil : targetID,
            targetTitle: "",
            targetDays: targetKind == .habit ? targetDays : nil,
            status: .active,
            redeemedOn: nil
        )
        next.title = title
        next.note = note
        next.targetKind = targetKind
        next.targetId = targetID.isEmpty ? nil : targetID
        next.targetDays = targetKind == .habit ? targetDays : nil
        Task {
            do {
                try await store.save(next)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

@MainActor
struct RedeemRewardSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    let reward: TodoReward
    @State private var note: String
    @State private var errorMessage: String?

    init(reward: TodoReward) {
        self.reward = reward
        _note = State(initialValue: reward.note)
    }

    var body: some View {
        let prog = RewardRules.progress(of: reward, in: store.workspace)
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("念念不忘，必有回响")
                            .font(.caption)
                            .foregroundStyle(rewardAmber)
                        Text(reward.title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(NotebookTheme.ink)
                        Text("来自「\(prog.targetName)」 · \(prog.label)")
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                    .padding(.vertical, 4)
                }

                Section("兑现感言（可选）") {
                    TextField("记录一下此刻的心情，将收入回响纪念册", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Text("兑现后不可撤销，这份心愿将作为「心愿回响」永久保存在回响纪念册里。")
                        .font(.footnote)
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }
            .notebookFormStyle()
            .navigationTitle("✨ 兑现心愿")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后再兑") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isSaving ? "兑现中…" : "确认兑现") {
                        Task {
                            do {
                                try await store.redeemReward(reward.id, note: note)
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .disabled(store.isSaving)
                }
            }
            .saveFailureAlert($errorMessage)
        }
        .notebookSheetFrame(minWidth: 460, idealWidth: 500, minHeight: 360, idealHeight: 460)
    }
}
