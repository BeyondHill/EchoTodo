import SwiftUI

extension HabitColor {
    var swiftUIColor: Color {
        switch self {
        case .ocean: return Color(red: 0.24, green: 0.43, blue: 0.57)
        case .amber: return Color(red: 0.71, green: 0.50, blue: 0.14)
        case .terracotta: return Color(red: 0.72, green: 0.36, blue: 0.27)
        case .sage: return Color(red: 0.30, green: 0.49, blue: 0.38)
        case .lavender: return Color(red: 0.46, green: 0.38, blue: 0.61)
        }
    }
}

/// Lightweight horizontal one-tap check-in strip shown on TodayView when active habits exist.
@MainActor
struct TodayHabitsStrip: View {
    @EnvironmentObject private var store: WorkspaceStore
    let day: String

    private var activeHabits: [TodoHabit] {
        store.workspace.habits.filter { $0.status == .active }
    }

    var body: some View {
        let active = activeHabits
        if !active.isEmpty {
            let checkedCount = active.filter { HabitRules.isChecked($0, on: day) }.count
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("今日打卡", systemImage: "checkmark.seal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NotebookTheme.ink)
                    Spacer()
                    Text("\(checkedCount) / \(active.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(NotebookTheme.pencil)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(active) { habit in
                            let checked = HabitRules.isChecked(habit, on: day)
                            let accent = habit.color.swiftUIColor
                            let pill = HStack(spacing: 6) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline)
                                    .foregroundStyle(checked ? accent : accent.opacity(0.75))
                                Text(habit.title)
                                    .font(.subheadline.weight(checked ? .semibold : .regular))
                                    .lineLimit(1)
                                    .foregroundStyle(checked ? accent : NotebookTheme.ink)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                checked ? accent.opacity(0.14) : NotebookTheme.page,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule()
                                    .stroke(checked ? accent.opacity(0.55) : NotebookTheme.line, lineWidth: 1)
                            }
                            if checked {
                                pill
                            } else {
                                Button {
                                    store.checkInHabit(habit, on: day)
                                } label: {
                                    pill
                                }
                                .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                                .disabled(store.isSaving)
                            }
                        }
                    }
                }
            }
            .notebookCard()
        }
    }
}

@MainActor
struct HabitsView: View {
    private enum HabitsTab: String, CaseIterable {
        case habits = "日常习惯"
        case rewards = "心愿奖励"
    }

    private enum HabitFilter: String, CaseIterable {
        case active = "进行中"
        case inactive = "暂歇与归档"
    }

    private struct RewardDraftTarget: Identifiable {
        let id = UUID()
        let kind: RewardTargetKind?
        let targetID: String?
    }

    @EnvironmentObject private var store: WorkspaceStore
    @State private var tab: HabitsTab = .habits
    @State private var filter: HabitFilter = .active
    @State private var editingHabit: TodoHabit?
    @State private var creatingHabit = false
    @State private var deletingHabit: TodoHabit?
    @State private var creatingRewardTarget: RewardDraftTarget?
    @State private var editingReward: TodoReward?
    @State private var redeemingReward: TodoReward?
    @State private var deletingReward: TodoReward?

    private var today: String { LocalDay.string() }

    private var activeHabits: [TodoHabit] {
        store.workspace.habits.filter { $0.status == .active }
    }

    private var inactiveHabits: [TodoHabit] {
        store.workspace.habits.filter { $0.status != .active }
    }

    private var visibleHabits: [TodoHabit] {
        filter == .active ? activeHabits : inactiveHabits
    }

    var body: some View {
        let summary = HabitRules.dailySummary(in: store.workspace, on: today)
        let monthCount = store.workspace.habits.reduce(0) { $0 + HabitRules.monthCount(for: $1, around: today) }
        let unlockedCount = RewardRules.unlockedCount(in: store.workspace)
        let redeemedCount = store.workspace.rewards.filter { $0.status == .redeemed }.count
        let recentDays = HabitRules.recentDays(endingOn: today, count: 14)

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        statTile(title: "今日已打卡", value: "\(summary.checked) / \(summary.total)")
                        statTile(title: "本月回响", value: "\(monthCount) 次")
                        statTile(
                            title: "心愿奖励",
                            value: unlockedCount > 0 ? "\(unlockedCount) 项待兑" : "\(redeemedCount) 项已兑"
                        )
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(NotebookTheme.page)

                    Picker("视图切换", selection: $tab) {
                        Text("日常习惯").tag(HabitsTab.habits)
                        Text(unlockedCount > 0 ? "🎁 心愿奖励 (\(unlockedCount))" : "🎁 心愿奖励").tag(HabitsTab.rewards)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                    .listRowBackground(NotebookTheme.page)

                    if tab == .habits {
                        Picker("习惯筛选", selection: $filter) {
                            ForEach(HabitFilter.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }
                }

                if tab == .habits {
                    if visibleHabits.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "leaf.circle")
                                .font(.system(size: 40))
                                .foregroundStyle(NotebookTheme.accent)
                            Text(filter == .active ? "还没有进行中的习惯" : "还没有暂歇或归档的习惯")
                                .font(.system(.title3, design: .serif).weight(.semibold))
                                .foregroundStyle(NotebookTheme.ink)
                            Text(filter == .active
                                 ? "建一件想坚持的小事，每天轻轻点一下，让念念不忘留下回响。"
                                 : "需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。")
                                .font(.subheadline)
                                .foregroundStyle(NotebookTheme.pencil)
                                .multilineTextAlignment(.center)
                            if filter == .active {
                                Button("新建习惯") { creatingHabit = true }
                                    .buttonStyle(.borderedProminent)
                                    .padding(.top, 6)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    } else {
                        ForEach(visibleHabits) { habit in
                            habitCard(habit, recentDays: recentDays)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(NotebookTheme.page)
                        }
                    }
                } else {
                    RewardsTabSection(
                        onCreate: { creatingRewardTarget = RewardDraftTarget(kind: nil, targetID: nil) },
                        onEdit: { editingReward = $0 },
                        onRedeem: { redeemingReward = $0 },
                        onDelete: { deletingReward = $0 }
                    )
                }
            }
            .notebookList()
            .navigationTitle("打卡")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        TeamsView()
                    } label: {
                        Label("小队", systemImage: "person.3")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if tab == .habits {
                            creatingHabit = true
                        } else {
                            creatingRewardTarget = RewardDraftTarget(kind: nil, targetID: nil)
                        }
                    } label: {
                        Label(tab == .habits ? "新建习惯" : "设定心愿奖励", systemImage: "plus")
                    }
                    .disabled(store.isSaving)
                }
            }
            .sheet(isPresented: $creatingHabit) {
                HabitEditorView(habit: nil)
            }
            .sheet(item: $editingHabit) { habit in
                HabitEditorView(habit: habit)
            }
            .sheet(item: $creatingRewardTarget) { draft in
                RewardEditorView(
                    reward: nil,
                    defaultTargetKind: draft.kind,
                    defaultTargetID: draft.targetID
                )
            }
            .sheet(item: $editingReward) { reward in
                RewardEditorView(reward: reward)
            }
            .sheet(item: $redeemingReward) { reward in
                RedeemRewardSheet(reward: reward)
            }
            .confirmationDialog(
                "删除这条习惯？",
                isPresented: Binding(
                    get: { deletingHabit != nil },
                    set: { if !$0 { deletingHabit = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let habit = deletingHabit {
                        Task {
                            try? await store.deleteHabit(habit.id)
                            deletingHabit = nil
                        }
                    }
                }
                Button("取消", role: .cancel) { deletingHabit = nil }
            } message: {
                if let habit = deletingHabit {
                    Text("「\(habit.title)」及其 \(habit.checkins.count) 天打卡记录会被删除。")
                }
            }
            .confirmationDialog(
                "删除这项心愿奖励？",
                isPresented: Binding(
                    get: { deletingReward != nil },
                    set: { if !$0 { deletingReward = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let reward = deletingReward {
                        Task {
                            try? await store.deleteReward(reward.id)
                            deletingReward = nil
                        }
                    }
                }
                Button("取消", role: .cancel) { deletingReward = nil }
            } message: {
                if let reward = deletingReward {
                    Text("心愿奖励「\(reward.title)」将被移除。")
                }
            }
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(NotebookTheme.pencil)
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(NotebookTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(NotebookTheme.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).stroke(NotebookTheme.line, lineWidth: 1)
        }
    }

    private func habitCard(_ habit: TodoHabit, recentDays: [String]) -> some View {
        let accent = habit.color.swiftUIColor
        let checkedToday = HabitRules.isChecked(habit, on: today)
        let weekCount = HabitRules.weekCount(for: habit, around: today)
        let weekGoal = HabitRules.weekGoal(for: habit)
        let monthCount = HabitRules.monthCount(for: habit, around: today)
        let total = habit.checkins.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(accent)
                    .frame(width: 10, height: 10)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(habit.title)
                            .font(.headline)
                            .foregroundStyle(NotebookTheme.ink)
                        Text(HabitRules.frequencyCaption(for: habit))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.14), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    if !habit.note.isEmpty {
                        Text(habit.note)
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                }
                Spacer()
                Menu {
                    Button("设定阶段奖励") {
                        creatingRewardTarget = RewardDraftTarget(kind: .habit, targetID: habit.id)
                    }
                    Button("编辑") { editingHabit = habit }
                    if habit.status == .active {
                        Button("暂歇") {
                            var updated = habit
                            updated.status = .paused
                            Task { try? await store.save(updated) }
                        }
                    } else {
                        Button("恢复进行") {
                            var updated = habit
                            updated.status = .active
                            Task { try? await store.save(updated) }
                        }
                    }
                    if habit.status != .archived {
                        Button("归档") {
                            var updated = habit
                            updated.status = .archived
                            Task { try? await store.save(updated) }
                        }
                    }
                    Button("删除", role: .destructive) { deletingHabit = habit }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }

            if habit.status == .active {
                if checkedToday {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                        Text("今日已打卡")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(accent)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.5), lineWidth: 1)
                    }
                } else {
                    Button {
                        store.checkInHabit(habit, on: today)
                    } label: {
                        HStack {
                            Image(systemName: "hand.tap")
                            Text("一键打卡")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(accent, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(Color.white)
                    }
                    .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                    .disabled(store.isSaving)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(recentDays, id: \.self) { day in
                    let checked = HabitRules.isChecked(habit, on: day)
                    let isToday = day == today
                    let cell = VStack(spacing: 3) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(checked ? accent : NotebookTheme.page)
                                .frame(height: 24)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isToday ? accent : (checked ? accent : NotebookTheme.line), lineWidth: isToday ? 1.8 : 1)
                                }
                            if checked {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        Text(String(Int(day.suffix(2)) ?? 0))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(isToday ? accent : NotebookTheme.pencil)
                    }
                    if isToday && habit.status == .active && !checked {
                        Button {
                            store.checkInHabit(habit, on: today)
                        } label: {
                            cell
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isSaving)
                    } else {
                        cell
                    }
                }
            }

            if let reward = RewardRules.featuredHabitReward(for: habit.id, in: store.workspace) {
                RewardBannerStrip(
                    reward: reward,
                    onRedeem: { redeemingReward = reward },
                    onEdit: { editingReward = reward }
                )
            }

            Divider()
            HStack(spacing: 12) {
                Text("累计 \(total) 天")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                Text("本周 \(weekCount)/\(weekGoal)")
                    .font(.caption)
                    .foregroundStyle(NotebookTheme.pencil)
                Text("本月 \(monthCount) 天")
                    .font(.caption)
                    .foregroundStyle(NotebookTheme.pencil)
                Spacer()
                Text(HabitRules.nextMilestoneHint(totalDays: total))
                    .font(.caption2)
                    .foregroundStyle(NotebookTheme.pencil)
                    .lineLimit(1)
            }
        }
        .notebookCard()
    }
}

@MainActor
struct HabitEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    let habit: TodoHabit?

    @State private var title: String
    @State private var note: String
    @State private var color: HabitColor
    @State private var frequency: HabitFrequency
    @State private var weeklyTarget: Int
    @State private var status: HabitStatus
    @State private var errorMessage: String?

    init(habit: TodoHabit?) {
        self.habit = habit
        _title = State(initialValue: habit?.title ?? "")
        _note = State(initialValue: habit?.note ?? "")
        _color = State(initialValue: habit?.color ?? .ocean)
        _frequency = State(initialValue: habit?.frequency ?? .daily)
        _weeklyTarget = State(initialValue: habit?.weeklyTarget ?? 3)
        _status = State(initialValue: habit?.status ?? .active)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("习惯信息") {
                    TextField("习惯名称（例如：早起喝温水）", text: $title)
                    TextField("一句初心（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("手帐色标") {
                    Picker("颜色", selection: $color) {
                        ForEach(HabitColor.allCases, id: \.self) { item in
                            HStack {
                                Circle().fill(item.swiftUIColor).frame(width: 10, height: 10)
                                Text(item.label)
                            }
                            .tag(item)
                        }
                    }
                }

                Section("打卡节奏") {
                    Picker("频率", selection: $frequency) {
                        ForEach(HabitFrequency.allCases, id: \.self) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    if frequency == .weekly {
                        Stepper("每周目标 \(weeklyTarget) 天", value: $weeklyTarget, in: 1...7)
                    }
                }

                if habit != nil {
                    Section("状态") {
                        Picker("状态", selection: $status) {
                            ForEach(HabitStatus.allCases, id: \.self) { item in
                                Text(item.label).tag(item)
                            }
                        }
                    }
                }
            }
            .navigationTitle(habit == nil ? "新建习惯" : "编辑习惯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(store.isSaving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .saveFailureAlert($errorMessage)
        }
    }

    private func save() {
        var next = habit ?? TodoHabit(title: title)
        next.title = title
        next.note = note
        next.color = color
        next.frequency = frequency
        next.weeklyTarget = weeklyTarget
        next.status = habit == nil ? .active : status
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
