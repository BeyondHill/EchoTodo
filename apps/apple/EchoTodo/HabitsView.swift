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

/// Lightweight horizontal one-tap check-in strip shown on TodayView when active habits or joined hall habits exist.
@MainActor
struct TodayHabitsStrip: View {
    @EnvironmentObject private var store: WorkspaceStore
    let day: String

    private var activeHabits: [TodoHabit] {
        store.workspace.habits.filter { $0.status == .active }
    }

    private var hallHabits: [PublicHabitSummary] {
        day == LocalDay.string() ? store.myHallHabits : []
    }

    var body: some View {
        let active = activeHabits
        let hall = hallHabits
        let totalCount = active.count + hall.count
        if totalCount > 0 {
            let checkedCount = active.filter { HabitRules.isChecked($0, on: day) }.count
                + hall.filter { $0.checkedInToday }.count
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("今日打卡", systemImage: "checkmark.seal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NotebookTheme.ink)
                    Spacer()
                    Text("\(checkedCount) / \(totalCount)")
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

                        ForEach(hall) { item in
                            let checked = item.checkedInToday
                            let accent = item.habitColor.swiftUIColor
                            let pill = HStack(spacing: 6) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline)
                                    .foregroundStyle(checked ? accent : accent.opacity(0.75))
                                Text(item.title)
                                    .font(.subheadline.weight(checked ? .semibold : .regular))
                                    .lineLimit(1)
                                    .foregroundStyle(checked ? accent : NotebookTheme.ink)
                                Text("大厅")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(accent.opacity(0.14), in: Capsule())
                                    .foregroundStyle(accent)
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
                                    Task { await store.checkInHallHabit(item.id, day: day) }
                                } label: {
                                    pill
                                }
                                .buttonStyle(NotebookPressStyle(reduceMotion: store.workspace.settings.reduceMotion))
                                .disabled(store.hallBusy)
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
        case hall = "打卡大厅"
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
    @State private var creatingPublicHabit = false
    @State private var deletingHabit: TodoHabit?
    @State private var creatingRewardTarget: RewardDraftTarget?
    @State private var editingReward: TodoReward?
    @State private var redeemingReward: TodoReward?
    @State private var deletingReward: TodoReward?
    @State private var hallCategory: String = ""
    @State private var hallQuery: String = ""
    @State private var hallSort: HallSortOption = .active
    @State private var hallJoinedOnly: Bool = false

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
        let hallChecked = store.myHallHabits.filter { $0.checkedInToday }.count
        let totalTodayChecked = summary.checked + hallChecked
        let totalTodayCount = summary.total + store.myHallHabits.count
        let monthCount = store.workspace.habits.reduce(0) { $0 + HabitRules.monthCount(for: $1, around: today) }
        let unlockedCount = RewardRules.unlockedCount(in: store.workspace)
        let redeemedCount = store.workspace.rewards.filter { $0.status == .redeemed }.count
        let recentDays = HabitRules.recentDays(endingOn: today, count: 14)

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        statTile(title: "今日已打卡", value: "\(totalTodayChecked) / \(totalTodayCount)")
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
                        Text("打卡大厅").tag(HabitsTab.hall)
                        Text(unlockedCount > 0 ? "心愿奖励(\(unlockedCount))" : "心愿奖励").tag(HabitsTab.rewards)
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
                    if filter == .active && !store.myHallHabits.isEmpty {
                        Section("我加入的大厅打卡") {
                            ForEach(store.myHallHabits) { item in
                                joinedHallCard(item)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(NotebookTheme.page)
                            }
                        }
                    }

                    if visibleHabits.isEmpty {
                        if filter == .active && !store.myHallHabits.isEmpty {
                            EmptyView()
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "leaf.circle")
                                    .font(.system(size: 40))
                                    .foregroundStyle(NotebookTheme.accent)
                                Text(filter == .active ? "还没有进行中的习惯" : "还没有暂歇或归档的习惯")
                                    .font(.system(.title3, design: .serif).weight(.semibold))
                                    .foregroundStyle(NotebookTheme.ink)
                                Text(filter == .active
                                     ? "建一件想坚持的小事，每天轻轻点一下，也可选择公开到打卡大厅与大家一起做。"
                                     : "需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。")
                                    .font(.subheadline)
                                    .foregroundStyle(NotebookTheme.pencil)
                                    .multilineTextAlignment(.center)
                                if filter == .active {
                                    HStack(spacing: 10) {
                                        Button("新建习惯") {
                                            creatingPublicHabit = false
                                            creatingHabit = true
                                        }
                                        .buttonStyle(.borderedProminent)
                                        Button("逛逛打卡大厅") {
                                            tab = .hall
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                    .padding(.top, 6)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .listRowSeparator(.hidden)
                            .listRowBackground(NotebookTheme.page)
                        }
                    } else {
                        ForEach(visibleHabits) { habit in
                            habitCard(habit, recentDays: recentDays)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(NotebookTheme.page)
                        }
                    }
                } else if tab == .hall {
                    hallSection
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
            .onChange(of: tab) { newTab in
                if newTab == .hall {
                    Task {
                        await store.refreshHabitHall(
                            day: today,
                            category: hallCategory,
                            query: hallQuery,
                            sort: hallSort.rawValue,
                            joinedOnly: hallJoinedOnly
                        )
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: PlatformToolbarPlacement.leading) {
                    NavigationLink {
                        TeamsView()
                    } label: {
                        Label("小队", systemImage: "person.3")
                    }
                }
                ToolbarItem(placement: PlatformToolbarPlacement.trailing) {
                    Button {
                        switch tab {
                        case .habits:
                            creatingPublicHabit = false
                            creatingHabit = true
                        case .hall:
                            creatingPublicHabit = true
                            creatingHabit = true
                        case .rewards:
                            creatingRewardTarget = RewardDraftTarget(kind: nil, targetID: nil)
                        }
                    } label: {
                        Label(
                            tab == .rewards ? "设定心愿奖励" : (tab == .hall ? "发起公开打卡" : "新建习惯"),
                            systemImage: "plus"
                        )
                    }
                    .disabled(store.isSaving || store.hallBusy)
                }
            }
            .sheet(isPresented: $creatingHabit) {
                HabitEditorView(habit: nil, initialPublic: creatingPublicHabit)
            }
            .sheet(item: $editingHabit) { habit in
                HabitEditorView(habit: habit)
            }
            .sheet(item: Binding(
                get: { store.activeHallDetail },
                set: { if $0 == nil { store.closeHallDetail() } }
            )) { detail in
                HallHabitDetailSheet(detail: detail, day: today)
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

    @ViewBuilder
    private var hallSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        hallCategoryChip(value: "", label: "全部")
                        ForEach(PublicHabitCategory.allCases, id: \.self) { cat in
                            hallCategoryChip(value: cat.rawValue, label: cat.label)
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("搜索公开打卡标题或初心…", text: $hallQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            Task {
                                await store.refreshHabitHall(
                                    day: today,
                                    category: hallCategory,
                                    query: hallQuery,
                                    sort: hallSort.rawValue,
                                    joinedOnly: hallJoinedOnly
                                )
                            }
                        }
                    Button("搜索") {
                        Task {
                            await store.refreshHabitHall(
                                day: today,
                                category: hallCategory,
                                query: hallQuery,
                                sort: hallSort.rawValue,
                                joinedOnly: hallJoinedOnly
                            )
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.hallLoading)
                }

                HStack(spacing: 10) {
                    Picker("排序", selection: $hallSort) {
                        ForEach(HallSortOption.allCases, id: \.self) { opt in
                            Text(opt.label).tag(opt)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: hallSort) { next in
                        Task {
                            await store.refreshHabitHall(
                                day: today,
                                category: hallCategory,
                                query: hallQuery,
                                sort: next.rawValue,
                                joinedOnly: hallJoinedOnly
                            )
                        }
                    }
                }

                if store.isLoggedIn {
                    Toggle("只看我已加入", isOn: $hallJoinedOnly)
                        .font(.caption)
                        .onChange(of: hallJoinedOnly) { next in
                            Task {
                                await store.refreshHabitHall(
                                    day: today,
                                    category: hallCategory,
                                    query: hallQuery,
                                    sort: hallSort.rawValue,
                                    joinedOnly: next
                                )
                            }
                        }
                }

                if let err = store.hallError, !err.isEmpty {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                } else if let notice = store.hallNotice, !notice.isEmpty {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(NotebookTheme.accent)
                }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(NotebookTheme.page)
        }

        if store.hallLoading && store.hallItems.isEmpty {
            ProgressView("正在加载打卡大厅…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .listRowSeparator(.hidden)
                .listRowBackground(NotebookTheme.page)
        } else if store.hallItems.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "person.2.wave.2")
                    .font(.system(size: 38))
                    .foregroundStyle(NotebookTheme.accent)
                Text("大厅还没有符合条件的公开打卡")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(NotebookTheme.ink)
                Text("你可以发起第一个公开打卡，让同频的伙伴一起坚持。")
                    .font(.subheadline)
                    .foregroundStyle(NotebookTheme.pencil)
                    .multilineTextAlignment(.center)
                Button("发起公开打卡") {
                    creatingPublicHabit = true
                    creatingHabit = true
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .listRowSeparator(.hidden)
            .listRowBackground(NotebookTheme.page)
        } else {
            ForEach(store.hallItems) { item in
                hallCard(item)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(NotebookTheme.page)
            }
        }
    }

    private func hallCategoryChip(value: String, label: String) -> some View {
        let active = hallCategory == value
        return Button {
            hallCategory = value
            Task {
                await store.refreshHabitHall(
                    day: today,
                    category: value,
                    query: hallQuery,
                    sort: hallSort.rawValue,
                    joinedOnly: hallJoinedOnly
                )
            }
        } label: {
            Text(label)
                .font(.caption.weight(active ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? NotebookTheme.accent.opacity(0.16) : NotebookTheme.paper, in: Capsule())
                .foregroundStyle(active ? NotebookTheme.accent : NotebookTheme.ink)
                .overlay {
                    Capsule().stroke(active ? NotebookTheme.accent : NotebookTheme.line, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private func joinedHallCard(_ item: PublicHabitSummary) -> some View {
        let accent = item.habitColor.swiftUIColor
        return HStack(spacing: 12) {
            Circle()
                .fill(accent)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NotebookTheme.ink)
                    Text("大厅 · \(item.categoryLabel)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.14), in: Capsule())
                        .foregroundStyle(accent)
                }
                Text("今日 \(item.checkedInTodayCount) 人已点亮 · 已累计 \(item.myTotalDays) 天")
                    .font(.caption)
                    .foregroundStyle(NotebookTheme.pencil)
            }
            Spacer()
            if item.checkedInToday {
                Button("今日墙") {
                    Task { await store.openHallHabitDetail(item.id, day: today) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button("一键打卡") {
                    Task { await store.checkInHallHabit(item.id, day: today) }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(store.hallBusy)
            }
        }
        .notebookCard()
    }

    private func hallCard(_ item: PublicHabitSummary) -> some View {
        let accent = item.habitColor.swiftUIColor
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(accent)
                    .frame(width: 10, height: 10)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.headline)
                            .foregroundStyle(NotebookTheme.ink)
                        Text(item.categoryLabel)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.14), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                    Text("发起人：\(item.ownerDisplayName) · \(item.capacityText) · 今日 \(item.checkedInTodayCount) 人点亮")
                        .font(.caption2)
                        .foregroundStyle(NotebookTheme.pencil)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                if item.joined {
                    if item.checkedInToday {
                        Label("今日已打卡", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
                            .foregroundStyle(accent)
                    } else {
                        Button("一键打卡") {
                            Task { await store.checkInHallHabit(item.id, day: today) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .controlSize(.small)
                        .disabled(store.hallBusy)
                    }
                } else {
                    Button(item.isFull ? "已满员" : "加入一起做") {
                        Task { await store.joinHallHabit(item.id, day: today) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                    .disabled(store.hallBusy || item.isFull)
                }

                Button("今日墙") {
                    Task { await store.openHallHabitDetail(item.id, day: today) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.hallBusy)

                Spacer()
                if item.joined {
                    Text("累计 \(item.myTotalDays) 天")
                        .font(.caption2)
                        .foregroundStyle(NotebookTheme.pencil)
                }
            }
        }
        .notebookCard()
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
struct HallHabitDetailSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    let detail: PublicHabitDetail
    let day: String

    @State private var confirmDelete = false
    @State private var editingOwnerHabit = false
    @State private var editTitle = ""
    @State private var editNote = ""
    @State private var editCategory: PublicHabitCategory = .life
    @State private var editColor: HabitColor = .ocean
    @State private var editMaxMembers = 50

    private var habit: PublicHabitSummary { detail.habit }
    private var accent: Color { habit.habitColor.swiftUIColor }
    private var recent14Days: [String] { HabitRules.recentDays(endingOn: day, count: 14) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Circle().fill(accent).frame(width: 10, height: 10)
                            Text(habit.title)
                                .font(.headline)
                                .foregroundStyle(NotebookTheme.ink)
                            Text(habit.categoryLabel)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.14), in: Capsule())
                                .foregroundStyle(accent)
                        }
                        if !habit.note.isEmpty {
                            Text(habit.note)
                                .font(.subheadline)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                        Text("发起人：\(habit.ownerDisplayName) · \(habit.capacityText) · 今日 \(habit.checkedInTodayCount) 人点亮")
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    }

                    HStack(spacing: 10) {
                        if habit.joined {
                            if habit.checkedInToday {
                                Label("今日已打卡（不可取消）", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(accent)
                            } else {
                                Button("一键打卡") {
                                    Task { await store.checkInHallHabit(habit.id, day: day) }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent)
                                .disabled(store.hallBusy)
                            }
                        } else {
                            Button(habit.isFull ? "已满员" : "加入一起做") {
                                Task { await store.joinHallHabit(habit.id, day: day) }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .disabled(store.hallBusy || habit.isFull)
                        }
                        Spacer()
                    }
                }

                if habit.joined {
                    Section("我的近 14 天轨迹（累计 \(habit.myTotalDays) 天）") {
                        let checkedSet = Set(detail.myRecentCheckins)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                            ForEach(recent14Days, id: \.self) { d in
                                let checked = checkedSet.contains(d)
                                let isToday = d == day
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(checked ? accent : NotebookTheme.page)
                                        .frame(height: 26)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(isToday ? accent : (checked ? accent : NotebookTheme.line), lineWidth: isToday ? 1.6 : 1)
                                        }
                                    Text(String(Int(d.suffix(2)) ?? 0))
                                        .font(.caption2.monospacedDigit().weight(checked || isToday ? .semibold : .regular))
                                        .foregroundStyle(checked ? .white : (isToday ? accent : NotebookTheme.pencil))
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("今日打卡墙（\(detail.todayParticipants.count) 人）") {
                    if detail.todayParticipants.isEmpty {
                        Text("今天还没有人点亮，来做第一个开启回响的人吧。")
                            .font(.subheadline)
                            .foregroundStyle(NotebookTheme.pencil)
                    } else {
                        ForEach(detail.todayParticipants) { participant in
                            let isSelf = String(participant.userId) == store.currentUser?.id
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(participant.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(NotebookTheme.ink)
                                    Text("已点亮今日 · 收到 \(participant.echoCount) 次回响")
                                        .font(.caption)
                                        .foregroundStyle(NotebookTheme.pencil)
                                }
                                Spacer()
                                if store.isLoggedIn && !isSelf {
                                    Button(participant.echoedByMe ? "已回响 ✨" : "✨ 给个回响") {
                                        Task {
                                            await store.echoHallParticipant(
                                                habitID: habit.id,
                                                targetUserID: participant.userId,
                                                day: day
                                            )
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(participant.echoedByMe || store.hallBusy)
                                }
                            }
                        }
                    }
                }

                if habit.joined {
                    Section("管理") {
                        if habit.isOwner {
                            Button(editingOwnerHabit ? "收起编辑" : "编辑公开打卡信息") {
                                if !editingOwnerHabit {
                                    editTitle = habit.title
                                    editNote = habit.note
                                    editCategory = PublicHabitCategory(rawValue: habit.category) ?? .other
                                    editColor = habit.habitColor
                                    editMaxMembers = habit.maxMembers
                                }
                                editingOwnerHabit.toggle()
                            }
                            .disabled(store.hallBusy)

                            if editingOwnerHabit {
                                TextField("标题", text: $editTitle)
                                TextField("初心说明", text: $editNote, axis: .vertical)
                                Picker("分类", selection: $editCategory) {
                                    ForEach(PublicHabitCategory.allCases, id: \.self) { cat in
                                        Text(cat.label).tag(cat)
                                    }
                                }
                                Picker("人数上限", selection: $editMaxMembers) {
                                    Text("50 人").tag(50)
                                    Text("100 人").tag(100)
                                    Text("不限人数").tag(0)
                                }
                                Button("保存修改") {
                                    Task {
                                        if await store.updateHallHabit(
                                            habit.id,
                                            title: editTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                                            note: editNote.trimmingCharacters(in: .whitespacesAndNewlines),
                                            category: editCategory,
                                            color: editColor,
                                            maxMembers: editMaxMembers,
                                            day: day
                                        ) {
                                            editingOwnerHabit = false
                                        }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(store.hallBusy || editTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }

                            Button(habit.isPublic ? "改为不公开（仅已加入成员可见）" : "重新公开到打卡大厅") {
                                Task { await store.toggleHallHabitVisibility(habit, day: day) }
                            }
                            .disabled(store.hallBusy)

                            Button("删除该公开打卡", role: .destructive) {
                                confirmDelete = true
                            }
                            .disabled(store.hallBusy)
                        } else {
                            Button("退出该公开打卡", role: .destructive) {
                                Task {
                                    await store.leaveHallHabit(habit.id)
                                    dismiss()
                                }
                            }
                            .disabled(store.hallBusy)
                        }
                    }
                }
            }
            .navigationTitle("打卡墙")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .confirmationDialog("删除该公开打卡？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    Task {
                        await store.deleteHallHabit(habit.id)
                        dismiss()
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后所有成员将不再看到这条公开打卡。")
            }
        }
        .notebookSheetFrame(minWidth: 500, idealWidth: 560, minHeight: 460, idealHeight: 620)
    }
}

@MainActor
struct HabitEditorView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    let habit: TodoHabit?
    let initialPublic: Bool

    @State private var title: String
    @State private var note: String
    @State private var color: HabitColor
    @State private var frequency: HabitFrequency
    @State private var weeklyTarget: Int
    @State private var status: HabitStatus
    @State private var isPublicHall: Bool
    @State private var hallCategory: PublicHabitCategory = .life
    @State private var hallMaxMembers: Int = 50
    @State private var errorMessage: String?

    init(habit: TodoHabit?, initialPublic: Bool = false) {
        self.habit = habit
        self.initialPublic = initialPublic
        _title = State(initialValue: habit?.title ?? "")
        _note = State(initialValue: habit?.note ?? "")
        _color = State(initialValue: habit?.color ?? .ocean)
        _frequency = State(initialValue: habit?.frequency ?? .daily)
        _weeklyTarget = State(initialValue: habit?.weeklyTarget ?? 3)
        _status = State(initialValue: habit?.status ?? .active)
        _isPublicHall = State(initialValue: habit == nil && initialPublic)
    }

    var body: some View {
        NavigationStack {
            Form {
                if habit == nil {
                    Section {
                        Picker("参与方式", selection: $isPublicHall) {
                            Text("仅自己打卡").tag(false)
                            Text("公开到打卡大厅").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Text(isPublicHall
                             ? "公开后大家可以在打卡大厅看到并一键加入，互相点亮并送上温柔回响。"
                             : "仅保存在你的个人工作区，按自己的节奏安静坚持。")
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                    } header: {
                        Text("公开或私密")
                    }
                }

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

                if isPublicHall && habit == nil {
                    Section("大厅设置") {
                        Picker("分类", selection: $hallCategory) {
                            ForEach(PublicHabitCategory.allCases, id: \.self) { item in
                                Text(item.label).tag(item)
                            }
                        }
                        Picker("人数上限", selection: $hallMaxMembers) {
                            Text("50 人").tag(50)
                            Text("100 人").tag(100)
                            Text("不限人数").tag(0)
                        }
                        if !store.isLoggedIn {
                            Text("提示：发布到打卡大厅需要先在「设置与账号」中登录云端账号。")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                } else {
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
            .notebookFormStyle()
            .navigationTitle(habit == nil ? (isPublicHall ? "发起公开打卡" : "新建习惯") : "编辑习惯")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isPublicHall && habit == nil ? "发布" : "保存") { save() }
                        .disabled(store.isSaving || store.hallBusy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .saveFailureAlert($errorMessage)
        }
        .notebookSheetFrame(minWidth: 480, idealWidth: 540, minHeight: 420, idealHeight: 560)
    }

    private func save() {
        if habit == nil && isPublicHall {
            Task {
                do {
                    try await store.createHallHabit(
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                        category: hallCategory,
                        color: color,
                        maxMembers: hallMaxMembers
                    )
                    dismiss()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }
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
