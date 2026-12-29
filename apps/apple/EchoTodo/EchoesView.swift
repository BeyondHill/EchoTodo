import SwiftUI

@MainActor
struct EchoesView: View {
    private enum TrendSpan: String, CaseIterable {
        case week = "近 7 天"
        case month = "本月"
    }

    @EnvironmentObject private var store: WorkspaceStore
    @State private var span: TrendSpan = .week
    @State private var selectedDay: String?
    @State private var editingTask: TodoTask?
    @State private var showingInbox = false
    @State private var noteDraft = ""
    @State private var noteSavedNotice: String?

    private var today: String { LocalDay.string() }
    private var activeDay: String { selectedDay ?? today }

    var body: some View {
        let weekly = EchoAnalytics.weeklyTrend(in: store.workspace, endingOn: today)
        let monthly = EchoAnalytics.monthlySummary(in: store.workspace, monthDay: today)
        let milestones = EchoAnalytics.milestones(in: store.workspace)
            + EchoAnalytics.hallMilestones(from: store.myHallHabits)
        let dayCompleted = EchoAnalytics.completedTasks(in: store.workspace, on: activeDay)
        let habitSummary = HabitRules.dailySummary(in: store.workspace, on: activeDay)

        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("念念不忘，必有回响")
                                    .font(.caption)
                                    .foregroundStyle(NotebookTheme.pencil)
                                Text(span == .week ? "近 7 天推进" : "本月回响 · \(monthly.month)")
                                    .font(.headline)
                            }
                            Spacer()
                            Picker("回顾周期", selection: $span) {
                                ForEach(TrendSpan.allCases, id: \.self) { item in
                                    Text(item.rawValue).tag(item)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 148)
                        }

                        if span == .week {
                            HStack(spacing: 12) {
                                statTile(title: "近 7 天完成", value: "\(weekly.totalCompleted) 件")
                                statTile(title: "有推进的天数", value: "\(weekly.activeDays) / 7 天")
                                if habitSummary.total > 0 {
                                    statTile(title: "当天打卡", value: "\(habitSummary.checked)/\(habitSummary.total)")
                                }
                            }

                            HStack(alignment: .bottom, spacing: 6) {
                                ForEach(weekly.days) { point in
                                    let ratio = weekly.maxCompleted > 0
                                        ? max(point.completedCount > 0 ? 0.16 : 0.06, Double(point.completedCount) / Double(weekly.maxCompleted))
                                        : 0.06
                                    let isSelected = point.day == activeDay
                                    Button {
                                        selectedDay = point.day == today ? nil : point.day
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(point.completedCount > 0 ? "\(point.completedCount)" : " ")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(NotebookTheme.pencil)
                                            ZStack(alignment: .bottom) {
                                                RoundedRectangle(cornerRadius: 5)
                                                    .fill(NotebookTheme.page)
                                                    .frame(height: 68)
                                                RoundedRectangle(cornerRadius: 5)
                                                    .fill(isSelected ? NotebookTheme.accent : NotebookTheme.accent.opacity(0.62))
                                                    .frame(height: CGFloat(68 * ratio))
                                            }
                                            Text(point.label)
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(isSelected ? NotebookTheme.accent : NotebookTheme.pencil)
                                        }
                                        .padding(.vertical, 6)
                                        .padding(.horizontal, 2)
                                        .frame(maxWidth: .infinity)
                                        .background(
                                            isSelected ? NotebookTheme.accent.opacity(0.1) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 8)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(point.day)，完成 \(point.completedCount) 件")
                                }
                            }
                            Text("点选任意一天查看完成清单；不以连续打卡惩罚。")
                                .font(.caption)
                                .foregroundStyle(NotebookTheme.pencil)
                        } else {
                            HStack(spacing: 12) {
                                statTile(title: "本月完成", value: "\(monthly.totalCompleted) 件")
                                statTile(title: "推进天数", value: "\(monthly.activeDays) 天")
                                statTile(title: "成果纪念", value: "\(monthly.milestonesCount) 项")
                            }

                            VStack(spacing: 8) {
                                ForEach(monthly.byCategory) { stat in
                                    HStack(spacing: 8) {
                                        Text(stat.category.label)
                                            .font(.caption)
                                            .frame(width: 34, alignment: .leading)
                                        ProgressView(
                                            value: monthly.totalCompleted > 0
                                                ? Double(stat.count) / Double(monthly.totalCompleted)
                                                : 0
                                        )
                                        .tint(NotebookTheme.accent)
                                        Text("\(stat.count) 件")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(NotebookTheme.pencil)
                                            .frame(width: 40, alignment: .trailing)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    NotebookHeading(title: "周 / 月回顾趋势")
                }

                if span == .week {
                    Section {
                        if dayCompleted.isEmpty {
                            Text("\(activeDay) 还没有完成记录。")
                                .font(.subheadline)
                                .foregroundStyle(NotebookTheme.pencil)
                        } else {
                            ForEach(dayCompleted) { task in
                                Button {
                                    editingTask = task
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(NotebookTheme.accent)
                                        Text(task.title)
                                            .foregroundStyle(NotebookTheme.ink)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(NotebookTheme.pencil)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        NotebookHeading(title: "\(activeDay == today ? "今天" : activeDay) 完成清单（\(dayCompleted.count)）")
                    }
                }

                if store.isLoggedIn {
                    Section {
                        TextField("留给明天的一句话…", text: $noteDraft, axis: .vertical)
                            .lineLimit(2...5)
                        HStack {
                            if let notice = noteSavedNotice {
                                Text(notice)
                                    .font(.caption)
                                    .foregroundStyle(NotebookTheme.pencil)
                            }
                            Spacer()
                            Button("保存感想") {
                                Task {
                                    if await store.saveReviewNote(day: activeDay, note: noteDraft) {
                                        noteSavedNotice = "已同步到云端"
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } header: {
                        NotebookHeading(title: "\(activeDay == today ? "今日" : activeDay) 回顾感想")
                    }
                    .onAppear {
                        noteDraft = store.reviewNotes[activeDay] ?? ""
                    }
                    .onChange(of: activeDay) { nextDay in
                        noteDraft = store.reviewNotes[nextDay] ?? ""
                        noteSavedNotice = nil
                    }
                }

                Section {
                    if milestones.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("念念不忘，必有回响")
                                .font(.subheadline.weight(.semibold))
                            Text("完成一个跨天总任务、项目，累计打卡达到 7 / 21 / 50 / 100 天，或兑现心愿奖励后，这里会为你留下温暖的成果纪念。")
                                .font(.footnote)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                        .padding(.vertical, 6)
                    } else {
                        ForEach(milestones) { item in
                            if (item.kind == .project || item.kind == .reward), let projectID = item.projectId {
                                NavigationLink {
                                    ProjectDetailView(projectID: projectID)
                                } label: {
                                    milestoneRow(item)
                                }
                            } else if item.kind == .habit || item.kind == .reward {
                                milestoneRow(item)
                            } else {
                                Button {
                                    if let task = store.workspace.tasks.first(where: { $0.id == item.id }) {
                                        editingTask = task
                                    }
                                } label: {
                                    milestoneRow(item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } header: {
                    NotebookHeading(title: "回响纪念册（\(milestones.count)）")
                }
            }
            .notebookGroupedList()
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
            .navigationTitle("回响")
            .toolbar {
                if store.isLoggedIn {
                    ToolbarItem(placement: PlatformToolbarPlacement.trailing) {
                        Button {
                            showingInbox = true
                        } label: {
                            Label("回响动态", systemImage: store.echoInbox.todayReceivedCount > 0 ? "bell.badge" : "bell")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingInbox) {
                EchoInboxSheet()
            }
            .sheet(item: $editingTask) { TaskEditorView(task: $0) }
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(NotebookTheme.pencil)
            Text(value).font(.title3.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(NotebookTheme.page, in: RoundedRectangle(cornerRadius: 10))
    }

    private func milestoneRow(_ item: EchoMilestone) -> some View {
        let badgeColor: Color = {
            switch item.kind {
            case .project: return NotebookTheme.accent
            case .stage: return .orange
            case .habit: return HabitColor.sage.swiftUIColor
            case .reward: return HabitColor.amber.swiftUIColor
            }
        }()
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.kind.badge)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(badgeColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(badgeColor)
                Spacer()
                Text(item.achievedOn.isEmpty ? "已达成" : item.achievedOn)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(NotebookTheme.pencil)
            }
            Text(item.title)
                .font(.headline)
                .foregroundStyle(NotebookTheme.ink)
            Text(milestoneMeta(item))
                .font(.caption)
                .foregroundStyle(NotebookTheme.pencil)
        }
        .padding(.vertical, 4)
    }

    private func milestoneMeta(_ item: EchoMilestone) -> String {
        if item.kind == .habit {
            var parts = ["累计打卡 \(item.completedCount) 天"]
            if let span = item.spanDays { parts.append("跨越 \(span) 天") }
            return parts.joined(separator: " · ")
        }
        if item.kind == .reward {
            var parts = ["来自「\(item.projectTitle ?? "已达成目标")」"]
            if let note = item.note, !note.isEmpty { parts.append(note) }
            return parts.joined(separator: " · ")
        }
        var parts = ["完成 \(item.completedCount) 件事项"]
        if let span = item.spanDays { parts.append("历时 \(span) 天") }
        if item.kind == .stage, let projectTitle = item.projectTitle {
            parts.append(projectTitle)
        }
        return parts.joined(separator: " · ")
    }
}

@MainActor
struct EchoInboxSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let err = store.inboxError {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
                if store.inboxLoading && store.echoInbox.items.isEmpty {
                    ProgressView("正在读取回响动态…")
                } else if store.echoInbox.items.isEmpty {
                    Text("暂时还没有新的动态。加入公开打卡或小队后，伙伴送来的回响会安静停在这里。")
                        .font(.subheadline)
                        .foregroundStyle(NotebookTheme.pencil)
                } else {
                    ForEach(store.echoInbox.items) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.source == "hall_echo" ? "大厅回响" : (item.title.isEmpty ? "小队动态" : item.title))
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(NotebookTheme.accent.opacity(0.14), in: Capsule())
                                    .foregroundStyle(NotebookTheme.accent)
                                Text(item.actorName)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }
                            Text(item.message)
                                .font(.caption)
                                .foregroundStyle(NotebookTheme.pencil)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .navigationTitle("回响动态")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                await store.refreshEchoInbox()
            }
        }
        .notebookSheetFrame(minWidth: 460, idealWidth: 520, minHeight: 380, idealHeight: 500)
    }
}
