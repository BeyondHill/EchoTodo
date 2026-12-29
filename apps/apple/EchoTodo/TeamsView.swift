import SwiftUI

private let teamRewardAmber = Color(red: 0.71, green: 0.50, blue: 0.14)

@MainActor
struct TodayTeamTasksStrip: View {
    @EnvironmentObject private var store: WorkspaceStore

    var body: some View {
        if store.isLoggedIn && !store.myTeamTasks.isEmpty {
            let pendingCount = store.myTeamTasks.filter { !$0.task.isDone }.count
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("小队待办", systemImage: "person.3")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NotebookTheme.ink)
                    Spacer()
                    Text(pendingCount > 0 ? "\(pendingCount) 件待完成" : "今日已完成")
                        .font(.caption)
                        .foregroundStyle(NotebookTheme.pencil)
                    NavigationLink("进入小队") {
                        TeamsView()
                    }
                    .font(.caption.weight(.semibold))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.myTeamTasks.prefix(6)) { item in
                            Button {
                                Task {
                                    _ = await store.updateTeamTask(
                                        teamID: item.teamId,
                                        taskID: item.task.id,
                                        status: item.task.isDone ? .todo : .done
                                    )
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: item.task.isDone ? "checkmark.circle.fill" : (item.task.isDoing ? "play.circle.fill" : "circle"))
                                        .foregroundStyle((item.task.isDone || item.task.isDoing) ? NotebookTheme.accent : NotebookTheme.pencil)
                                    Text(item.task.projectTitle.map { "\(item.task.title) · \(item.teamName)/\($0)" } ?? "\(item.task.title) · \(item.teamName)")
                                        .font(.caption)
                                        .strikethrough(item.task.isDone)
                                        .foregroundStyle(item.task.isDone ? NotebookTheme.pencil : NotebookTheme.ink)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    item.task.isDone ? NotebookTheme.accent.opacity(0.12) : NotebookTheme.page,
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule().stroke(NotebookTheme.line, lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(store.teamBusy)
                        }
                    }
                }
            }
            .notebookCard()
        }
    }
}

@MainActor
struct TeamsView: View {
    private enum TeamSectionTab: String, CaseIterable {
        case habits = "打卡"
        case projects = "项目"
        case tasks = "任务"
        case rewards = "心愿"
        case echoes = "动态"
    }

    let initialTeamID: String?
    let initialProjectID: String?

    init(initialTeamID: String? = nil, initialProjectID: String? = nil) {
        self.initialTeamID = initialTeamID
        self.initialProjectID = initialProjectID
        _sectionTab = State(initialValue: initialProjectID != nil ? .projects : .habits)
        _selectedProjectID = State(initialValue: initialProjectID)
    }

    @EnvironmentObject private var store: WorkspaceStore
    @State private var sectionTab: TeamSectionTab
    @State private var selectedProjectID: String?
    @State private var showingAccount = false
    @State private var showingCreateTeam = false
    @State private var editingTeam: TeamSummary?
    @State private var showingJoinTeam = false
    @State private var showingCreateHabit = false
    @State private var showingCreateProject = false
    @State private var editingTeamProject: TeamProject?
    @State private var showingCreateReward = false
    @State private var redeemingReward: TeamReward?
    @State private var pendingLeaveOrDelete: (team: TeamSummary, isDelete: Bool)?
    @State private var quickTaskTitle = ""
    @State private var quickAssignToMe = true
    @State private var projectTaskTitle = ""
    @State private var projectTaskStage = ""
    @State private var projectAssignToMe = false
    @State private var copiedCode = false

    private var myUserID: String { store.currentUser?.id ?? "" }

    var body: some View {
        Group {
            if !store.isLoggedIn {
                guestBody
            } else {
                loggedInBody
            }
        }
        .navigationTitle("小队")
        .notebookInlineTitle()
        .toolbar {
            if store.isLoggedIn {
                ToolbarItemGroup(placement: PlatformToolbarPlacement.trailing) {
                    Button { showingJoinTeam = true } label: {
                        Image(systemName: "key")
                    }
                    .accessibilityLabel("输入邀请码加入")
                    Button { showingCreateTeam = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新建小队")
                }
            }
        }
        .task {
            if store.isLoggedIn {
                await store.refreshTeams(selectTeamID: initialTeamID)
            }
        }
        .sheet(isPresented: $showingAccount) { FeedbackSettingsView() }
        .alert(
            pendingLeaveOrDelete?.isDelete == true ? "确认解散小队？" : "确认退出小队？",
            isPresented: Binding(
                get: { pendingLeaveOrDelete != nil },
                set: { if !$0 { pendingLeaveOrDelete = nil } }
            )
        ) {
            Button(pendingLeaveOrDelete?.isDelete == true ? "解散小队" : "退出小队", role: .destructive) {
                if let action = pendingLeaveOrDelete {
                    pendingLeaveOrDelete = nil
                    Task { _ = await store.leaveOrDeleteTeam(teamID: action.team.id, isDelete: action.isDelete) }
                }
            }
            Button("取消", role: .cancel) { pendingLeaveOrDelete = nil }
        } message: {
            if let action = pendingLeaveOrDelete {
                Text(action.isDelete ? "解散「\(action.team.name)」后，小队数据将不再展示。" : "确定退出「\(action.team.name)」吗？退出后可凭邀请码重新加入。")
            }
        }
        .sheet(isPresented: $showingCreateTeam) { TeamFormSheet(editing: nil) }
        .sheet(item: $editingTeam) { team in TeamFormSheet(editing: team) }
        .sheet(isPresented: $showingJoinTeam) { JoinTeamSheet() }
        .sheet(isPresented: $showingCreateHabit) {
            if let teamID = store.activeTeam?.team.id {
                TeamHabitFormSheet(teamID: teamID)
            }
        }
        .sheet(isPresented: $showingCreateProject) {
            if let teamID = store.activeTeam?.team.id {
                TeamProjectFormSheet(teamID: teamID, editing: nil)
            }
        }
        .sheet(item: $editingTeamProject) { proj in
            if let teamID = store.activeTeam?.team.id {
                TeamProjectFormSheet(teamID: teamID, editing: proj)
            }
        }
        .sheet(isPresented: $showingCreateReward) {
            if let detail = store.activeTeam {
                TeamRewardFormSheet(detail: detail)
            }
        }
        .sheet(item: $redeemingReward) { reward in
            if let teamID = store.activeTeam?.team.id {
                TeamRewardRedeemSheet(teamID: teamID, reward: reward)
            }
        }
    }

    private var guestBody: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 42))
                .foregroundStyle(NotebookTheme.accent)
            Text("小队回响 · 结伴同行")
                .font(.system(.title3, design: .serif).weight(.semibold))
            Text("登录后即可用 6 位邀请码创建或加入 2～12 人小队，和朋友一起一键打卡、认领共同任务、攒齐小队心愿。")
                .font(.subheadline)
                .foregroundStyle(NotebookTheme.pencil)
                .multilineTextAlignment(.center)
            Button("登录云端账号") { showingAccount = true }
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NotebookTheme.page)
    }

    private var loggedInBody: some View {
        List {
            if let err = store.teamError {
                Section {
                    Text(err).font(.footnote).foregroundStyle(.red)
                }
            }
            if let notice = store.teamNotice {
                Section {
                    Text(notice).font(.footnote).foregroundStyle(NotebookTheme.accent)
                }
            }

            if store.teamLoading && store.teams.isEmpty {
                ProgressView("正在读取小队…")
                    .frame(maxWidth: .infinity)
                    .listRowBackground(NotebookTheme.page)
            } else if store.teams.isEmpty {
                VStack(spacing: 10) {
                    Text("还没有加入任何小队").font(.headline)
                    Text("新建一个小队分享 6 位邀请码给搭子，或点击右上角钥匙图标输入邀请码加入。")
                        .font(.footnote)
                        .foregroundStyle(NotebookTheme.pencil)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button("新建小队") { showingCreateTeam = true }
                            .buttonStyle(.borderedProminent)
                        Button("输入邀请码") { showingJoinTeam = true }
                            .buttonStyle(.bordered)
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .listRowBackground(NotebookTheme.page)
            } else {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.teams) { item in
                                let selected = store.activeTeam?.team.id == item.id
                                Button {
                                    Task { await store.selectTeam(item.id) }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(item.name)
                                            .font(.subheadline.weight(selected ? .semibold : .regular))
                                        Text("\(item.memberCount)人")
                                            .font(.caption2)
                                            .foregroundStyle(NotebookTheme.pencil)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        selected ? NotebookTheme.accent.opacity(0.16) : NotebookTheme.paper,
                                        in: Capsule()
                                    )
                                    .overlay {
                                        Capsule().stroke(selected ? NotebookTheme.accent : NotebookTheme.line, lineWidth: 1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(NotebookTheme.page)
                }

                if let detail = store.activeTeam {
                    teamBannerSection(detail)
                    Section {
                        Picker("小队板块", selection: $sectionTab) {
                            ForEach(TeamSectionTab.allCases, id: \.self) { t in
                                Text(t.rawValue).tag(t)
                            }
                        }
                        .pickerStyle(.segmented)
                        .listRowSeparator(.hidden)
                        .listRowBackground(NotebookTheme.page)
                    }

                    switch sectionTab {
                    case .habits:
                        habitsSection(detail)
                    case .projects:
                        projectsSection(detail)
                    case .tasks:
                        tasksSection(detail)
                    case .rewards:
                        rewardsSection(detail)
                    case .echoes:
                        echoesSection(detail)
                    }
                }
            }
        }
        .notebookList()
        .refreshable { await store.refreshTeams() }
    }

    @ViewBuilder
    private func teamBannerSection(_ detail: TeamDetail) -> some View {
        let team = detail.team
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(team.name).font(.headline)
                            Text(team.isOwner ? "队长" : "队员")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(NotebookTheme.accent.opacity(0.15), in: Capsule())
                                .foregroundStyle(NotebookTheme.accent)
                        }
                        if !team.motto.isEmpty {
                            Text(team.motto).font(.caption).foregroundStyle(NotebookTheme.pencil)
                        }
                    }
                    Spacer()
                    Menu {
                        if team.isOwner {
                            Button("编辑小队") { editingTeam = team }
                            Button("刷新邀请码") {
                                Task { _ = await store.rotateTeamInviteCode(teamID: team.id) }
                            }
                            Button("解散小队", role: .destructive) {
                                pendingLeaveOrDelete = (team, true)
                            }
                        } else {
                            Button("退出小队", role: .destructive) {
                                pendingLeaveOrDelete = (team, false)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(NotebookTheme.pencil)
                    }
                }

                Button {
                    PlatformClipboard.copy(team.inviteCode)
                    copiedCode = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc")
                        Text("邀请码 \(team.inviteCode) · \(copiedCode ? "已复制" : "点击复制")")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(NotebookTheme.page, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(detail.members) { m in
                            HStack(spacing: 4) {
                                Image(systemName: m.isOwner ? "star.fill" : "person")
                                    .font(.caption2)
                                    .foregroundStyle(m.isOwner ? teamRewardAmber : NotebookTheme.pencil)
                                Text(m.displayName).font(.caption)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(NotebookTheme.page, in: Capsule())
                        }
                    }
                }
            }
            .notebookCard()
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(NotebookTheme.page)
        }
    }

    @ViewBuilder
    private func habitsSection(_ detail: TeamDetail) -> some View {
        Section {
            Button { showingCreateHabit = true } label: {
                Label("新建组队习惯", systemImage: "plus.circle")
            }
            if detail.habits.isEmpty {
                Text("还没有组队习惯。新建一个和搭子每天一起点亮吧。")
                    .font(.footnote)
                    .foregroundStyle(NotebookTheme.pencil)
            } else {
                ForEach(detail.habits) { habit in
                    let accent = habit.color.swiftUIColor
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Circle().fill(accent).frame(width: 9, height: 9)
                            Text(habit.title).font(.headline)
                            Spacer()
                            if habit.myCheckedToday {
                                Text("✓ 今日已打卡")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                            } else {
                                Button("一键打卡") {
                                    Task { _ = await store.checkInTeamHabit(teamID: detail.team.id, habitID: habit.id) }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent)
                                .controlSize(.small)
                                .disabled(store.teamBusy)
                            }
                        }
                        Text("今日点亮 \(habit.todayCheckins.count)/\(detail.team.memberCount) 人 · 小队累计 \(habit.totalCheckins) 人次")
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                        if !habit.todayCheckins.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(habit.todayCheckins) { c in
                                        let isMe = c.userId == myUserID
                                        HStack(spacing: 6) {
                                            Text("✓ \(c.displayName)").font(.caption)
                                            if !isMe {
                                                Button(c.echoedByMe ? "✨ \(c.echoCount)" : "✨ 回响") {
                                                    Task {
                                                        _ = await store.echoTeamHabitCheckin(
                                                            teamID: detail.team.id,
                                                            habitID: habit.id,
                                                            targetUserID: c.userId
                                                        )
                                                    }
                                                }
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(c.echoedByMe ? teamRewardAmber : accent)
                                                .disabled(c.echoedByMe || store.teamBusy)
                                            }
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(accent.opacity(0.1), in: Capsule())
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            NotebookHeading(title: "今日 \(detail.team.checkedInTodayCount)/\(detail.team.memberCount) 人点亮")
        }
    }

    @ViewBuilder
    private func projectsSection(_ detail: TeamDetail) -> some View {
        if let activeProjID = selectedProjectID,
           let proj = detail.projects.first(where: { $0.id == activeProjID }) {
            let projTasks = detail.tasks.filter { $0.projectId == proj.id }
            Section {
                HStack {
                    Button("← 返回项目列表") { selectedProjectID = nil }
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("👥 邀请(\(detail.team.inviteCode))") {
                        PlatformClipboard.copy(detail.team.inviteCode)
                        copiedCode = true
                    }
                    .font(.caption.weight(.semibold))
                    Button("编辑") { editingTeamProject = proj }
                        .font(.caption)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Circle().fill(proj.color.swiftUIColor).frame(width: 9, height: 9)
                        Text(proj.title).font(.headline)
                        Spacer()
                        Text(proj.status.label).font(.caption).foregroundStyle(proj.color.swiftUIColor)
                    }
                    if !proj.description.isEmpty {
                        Text(proj.description).font(.caption).foregroundStyle(NotebookTheme.pencil)
                    }
                    ProgressView(value: proj.ratio).tint(proj.color.swiftUIColor)
                    Text("已完成 \(proj.doneTasks)/\(proj.totalTasks) · 进行中 \(proj.doingTasks)")
                        .font(.caption2).foregroundStyle(NotebookTheme.pencil)
                }
            }
            Section {
                TextField("给协作项目添加任务…", text: $projectTaskTitle)
                TextField("阶段标签（可选）", text: $projectTaskStage)
                Toggle("我来认领", isOn: $projectAssignToMe).font(.caption)
                Button("添加任务") {
                    let title = projectTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    Task {
                        let ok = await store.createTeamTask(
                            teamID: detail.team.id,
                            projectID: proj.id,
                            title: title,
                            stageTitle: projectTaskStage.trimmingCharacters(in: .whitespacesAndNewlines),
                            assignToMe: projectAssignToMe
                        )
                        if ok { projectTaskTitle = "" }
                    }
                }
                .disabled(store.teamBusy || projectTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ForEach([TeamTaskStatus.todo, .doing, .done], id: \.self) { colStatus in
                let colTasks = projTasks.filter { $0.status == colStatus }
                let label = colStatus == .todo ? "待办" : (colStatus == .doing ? "进行中" : "已完成")
                Section {
                    if colTasks.isEmpty {
                        Text("暂无任务").font(.footnote).foregroundStyle(NotebookTheme.pencil)
                    } else {
                        ForEach(colTasks) { task in
                            let mine = task.assigneeUserId == myUserID
                            VStack(alignment: .leading, spacing: 6) {
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold))
                                    .strikethrough(task.isDone)
                                    .foregroundStyle(task.isDone ? NotebookTheme.pencil : NotebookTheme.ink)
                                HStack(spacing: 8) {
                                    if !task.stageTitle.isEmpty {
                                        Text(task.stageTitle).font(.caption2).foregroundStyle(NotebookTheme.pencil)
                                    }
                                    Text(task.assigneeName.map { "认领：\($0)" } ?? "未认领")
                                        .font(.caption2)
                                        .foregroundStyle(task.assigneeName != nil ? NotebookTheme.accent : NotebookTheme.pencil)
                                }
                                HStack(spacing: 6) {
                                    if !task.isDone {
                                        Button(mine ? "取消认领" : "认领") {
                                            Task {
                                                _ = await store.updateTeamTask(teamID: detail.team.id, taskID: task.id, claim: !mine, unclaim: mine)
                                            }
                                        }
                                        .buttonStyle(.bordered).controlSize(.mini)
                                    }
                                    if colStatus != .todo {
                                        Button("待办") {
                                            Task { _ = await store.updateTeamTask(teamID: detail.team.id, taskID: task.id, status: .todo) }
                                        }
                                        .buttonStyle(.bordered).controlSize(.mini)
                                    }
                                    if colStatus != .doing {
                                        Button("进行中") {
                                            Task { _ = await store.updateTeamTask(teamID: detail.team.id, taskID: task.id, status: .doing) }
                                        }
                                        .buttonStyle(.bordered).controlSize(.mini)
                                    }
                                    if colStatus != .done {
                                        Button("完成 ✓") {
                                            Task { _ = await store.updateTeamTask(teamID: detail.team.id, taskID: task.id, status: .done) }
                                        }
                                        .buttonStyle(.borderedProminent).controlSize(.mini)
                                    }
                                }
                                .disabled(store.teamBusy)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                } header: { NotebookHeading(title: "\(label)（\(colTasks.count)）") }
            }
        } else {
            Section {
                Button { showingCreateProject = true } label: {
                    Label("新建协作项目", systemImage: "folder.badge.plus")
                }
                if detail.projects.isEmpty {
                    Text("还没有小队协作项目。新建一个（可套用模板），把目标拆给搭子们认领。")
                        .font(.footnote)
                        .foregroundStyle(NotebookTheme.pencil)
                } else {
                    ForEach(detail.projects) { proj in
                        Button {
                            selectedProjectID = proj.id
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Circle().fill(proj.color.swiftUIColor).frame(width: 9, height: 9)
                                    Text(proj.title).font(.headline).foregroundStyle(NotebookTheme.ink)
                                    Spacer()
                                    Text(proj.status.label).font(.caption).foregroundStyle(proj.color.swiftUIColor)
                                }
                                if !proj.description.isEmpty {
                                    Text(proj.description).font(.caption).foregroundStyle(NotebookTheme.pencil).lineLimit(2)
                                }
                                ProgressView(value: proj.ratio).tint(proj.color.swiftUIColor)
                                Text("\(proj.doneTasks) / \(proj.totalTasks) 完成 · \(proj.doingTasks) 进行中")
                                    .font(.caption2).foregroundStyle(NotebookTheme.pencil)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: { NotebookHeading(title: "小队协作项目（\(detail.projects.count)）") }
        }
    }

    @ViewBuilder
    private func tasksSection(_ detail: TeamDetail) -> some View {
        Section {
            HStack {
                TextField("添加小队共享任务…", text: $quickTaskTitle)
                Button("添加") {
                    let title = quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    Task {
                        let ok = await store.createTeamTask(
                            teamID: detail.team.id,
                            title: title,
                            scheduledOn: LocalDay.string(),
                            assignToMe: quickAssignToMe
                        )
                        if ok { quickTaskTitle = "" }
                    }
                }
                .disabled(store.teamBusy || quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Toggle("默认由我认领（联动到今天页）", isOn: $quickAssignToMe)
                .font(.caption)
        }

        Section {
            if detail.tasks.isEmpty {
                Text("还没有共享任务。")
                    .font(.footnote)
                    .foregroundStyle(NotebookTheme.pencil)
            } else {
                ForEach(detail.tasks) { task in
                    let mine = task.assigneeUserId == myUserID
                    HStack(spacing: 10) {
                        Button {
                            Task {
                                _ = await store.updateTeamTask(
                                    teamID: detail.team.id,
                                    taskID: task.id,
                                    status: task.isDone ? .todo : .done
                                )
                            }
                        } label: {
                            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(task.isDone ? NotebookTheme.accent : NotebookTheme.pencil)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(task.title)
                                .strikethrough(task.isDone)
                                .foregroundStyle(task.isDone ? NotebookTheme.pencil : NotebookTheme.ink)
                            HStack(spacing: 6) {
                                if let pt = task.projectTitle {
                                    Text("项目：\(pt)").font(.caption2).foregroundStyle(NotebookTheme.accent)
                                }
                                if task.isDoing {
                                    Text("进行中").font(.caption2.weight(.semibold)).foregroundStyle(NotebookTheme.accent)
                                }
                                if let assignee = task.assigneeName {
                                    Text("认领：\(assignee)")
                                        .font(.caption2)
                                        .foregroundStyle(NotebookTheme.pencil)
                                }
                            }
                        }
                        Spacer()
                        if !task.isDone {
                            Button(task.isDoing ? "暂停" : "开始") {
                                Task {
                                    _ = await store.updateTeamTask(
                                        teamID: detail.team.id,
                                        taskID: task.id,
                                        status: task.isDoing ? .todo : .doing
                                    )
                                }
                            }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(NotebookTheme.pencil)
                            Button(mine ? "取消认领" : "我来认领") {
                                Task {
                                    _ = await store.updateTeamTask(
                                        teamID: detail.team.id,
                                        taskID: task.id,
                                        claim: !mine,
                                        unclaim: mine
                                    )
                                }
                            }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(NotebookTheme.accent)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rewardsSection(_ detail: TeamDetail) -> some View {
        Section {
            Button { showingCreateReward = true } label: {
                Label("设定小队共同心愿", systemImage: "gift")
                    .foregroundStyle(teamRewardAmber)
            }
            if detail.rewards.isEmpty {
                Text("还没有小队共同心愿。")
                    .font(.footnote)
                    .foregroundStyle(NotebookTheme.pencil)
            } else {
                ForEach(detail.rewards) { reward in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(reward.title).font(.headline)
                            Spacer()
                            if reward.isRedeemed {
                                Text("已兑现 · \(reward.redeemedOn ?? "")")
                                    .font(.caption2)
                                    .foregroundStyle(HabitColor.sage.swiftUIColor)
                            } else if reward.unlocked {
                                Button("✨ 兑现") { redeemingReward = reward }
                                    .buttonStyle(.borderedProminent)
                                    .tint(teamRewardAmber)
                                    .controlSize(.small)
                            }
                        }
                        Text("\(reward.targetKind.label)：\(reward.currentCount) / \(reward.targetCount)")
                            .font(.caption)
                            .foregroundStyle(NotebookTheme.pencil)
                        if !reward.isRedeemed {
                            ProgressView(value: reward.ratio).tint(teamRewardAmber)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func echoesSection(_ detail: TeamDetail) -> some View {
        Section {
            if detail.echoes.isEmpty {
                Text("小队还没有动态。").font(.footnote).foregroundStyle(NotebookTheme.pencil)
            } else {
                ForEach(detail.echoes) { event in
                    HStack(spacing: 8) {
                        Text(event.actorName).font(.subheadline.weight(.semibold))
                        Text(event.message).font(.subheadline).foregroundStyle(NotebookTheme.pencil)
                    }
                }
            }
        }
    }
}

@MainActor
private struct TeamFormSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let editing: TeamSummary?
    @State private var name: String
    @State private var motto: String

    init(editing: TeamSummary?) {
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _motto = State(initialValue: editing?.motto ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("小队名称（例如：早起小分队）", text: $name)
                TextField("小队口号（可选）", text: $motto, axis: .vertical).lineLimit(2...4)
            }
            .notebookFormStyle()
            .navigationTitle(editing == nil ? "新建小队" : "编辑小队")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            let ok = if let editing {
                                await store.updateTeam(teamID: editing.id, name: name, motto: motto)
                            } else {
                                await store.createTeam(name: name, motto: motto)
                            }
                            if ok { dismiss() }
                        }
                    }
                    .disabled(store.teamBusy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .notebookSheetFrame(minWidth: 440, idealWidth: 480, minHeight: 260, idealHeight: 340)
    }
}

@MainActor
private struct JoinTeamSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var inviteCode = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("输入 6 位小队邀请码", text: $inviteCode)
                    .notebookAutocapitalization(.characters)
            }
            .notebookFormStyle()
            .navigationTitle("加入小队")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加入") {
                        Task {
                            if await store.joinTeam(inviteCode: inviteCode) { dismiss() }
                        }
                    }
                    .disabled(store.teamBusy || inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).count < 6)
                }
            }
        }
        .notebookSheetFrame(minWidth: 420, idealWidth: 460, minHeight: 220, idealHeight: 280)
    }
}

@MainActor
private struct TeamHabitFormSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let teamID: String
    @State private var title = ""
    @State private var note = ""
    @State private var color: HabitColor = .sage

    var body: some View {
        NavigationStack {
            Form {
                TextField("习惯名称", text: $title)
                TextField("说明（可选）", text: $note)
                Picker("色标", selection: $color) {
                    ForEach(HabitColor.allCases, id: \.self) { c in
                        Text(c.label).tag(c)
                    }
                }
            }
            .notebookFormStyle()
            .navigationTitle("新建组队习惯")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        Task {
                            if await store.createTeamHabit(teamID: teamID, title: title, note: note, color: color) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(store.teamBusy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .notebookSheetFrame(minWidth: 440, idealWidth: 480, minHeight: 280, idealHeight: 360)
    }
}

@MainActor
private struct TeamRewardFormSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let detail: TeamDetail
    @State private var kind: TeamRewardTargetKind = .habitCheckins
    @State private var habitID = ""
    @State private var targetCount = 20
    @State private var title = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("达成方式", selection: $kind) {
                    ForEach(TeamRewardTargetKind.allCases, id: \.self) { k in
                        Text(k.label).tag(k)
                    }
                }
                if kind == .habitCheckins && !detail.habits.isEmpty {
                    Picker("统计范围", selection: $habitID) {
                        Text("全队全部习惯").tag("")
                        ForEach(detail.habits) { h in
                            Text(h.title).tag(h.id)
                        }
                    }
                }
                Stepper("目标数值：\(targetCount)", value: $targetCount, in: 1...10000)
                TextField("达成后一起兑现什么心愿？", text: $title)
                TextField("备注（可选）", text: $note)
            }
            .notebookFormStyle()
            .navigationTitle("设定小队心愿")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            let ok = await store.createTeamReward(
                                teamID: detail.team.id,
                                title: title,
                                note: note,
                                targetKind: kind,
                                habitID: kind == .habitCheckins && !habitID.isEmpty ? habitID : nil,
                                targetCount: targetCount
                            )
                            if ok { dismiss() }
                        }
                    }
                    .disabled(store.teamBusy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .notebookSheetFrame(minWidth: 460, idealWidth: 500, minHeight: 340, idealHeight: 440)
    }
}

@MainActor
private struct TeamRewardRedeemSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let teamID: String
    let reward: TeamReward
    @State private var note: String

    init(teamID: String, reward: TeamReward) {
        self.teamID = teamID
        self.reward = reward
        _note = State(initialValue: reward.note)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(reward.title).font(.headline) }
                Section("全队兑现感言（可选）") {
                    TextField("记录这份属于大家的回响", text: $note, axis: .vertical).lineLimit(3...6)
                }
            }
            .notebookFormStyle()
            .navigationTitle("✨ 兑现小队心愿")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("稍后再兑") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认兑现") {
                        Task {
                            if await store.redeemTeamReward(teamID: teamID, rewardID: reward.id, note: note) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(store.teamBusy)
                }
            }
        }
        .notebookSheetFrame(minWidth: 440, idealWidth: 480, minHeight: 300, idealHeight: 380)
    }
}

@MainActor
private struct TeamProjectFormSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let teamID: String
    let editing: TeamProject?
    @State private var title: String
    @State private var description: String
    @State private var color: HabitColor
    @State private var status: ProjectStatus
    @State private var notes: String
    @State private var templateID = "blank"

    init(teamID: String, editing: TeamProject?) {
        self.teamID = teamID
        self.editing = editing
        _title = State(initialValue: editing?.title ?? "")
        _description = State(initialValue: editing?.description ?? "")
        _color = State(initialValue: editing?.color ?? .ocean)
        _status = State(initialValue: editing?.status ?? .active)
        _notes = State(initialValue: editing?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil {
                    Section("手帐模板（可选）") {
                        Picker("选择模板", selection: $templateID) {
                            ForEach(ProjectTemplates.all) { tpl in
                                Text(tpl.name).tag(tpl.id)
                            }
                        }
                        .onChange(of: templateID) { _, v in
                            if let tpl = ProjectTemplates.all.first(where: { $0.id == v }) {
                                color = tpl.defaultColor
                            }
                        }
                    }
                }
                Section("协作项目") {
                    TextField("项目名称", text: $title)
                    TextField("说明（可选）", text: $description, axis: .vertical).lineLimit(2...4)
                    Picker("主题色标", selection: $color) {
                        ForEach(HabitColor.allCases, id: \.self) { c in Text(c.label).tag(c) }
                    }
                    if editing != nil {
                        Picker("状态", selection: $status) {
                            ForEach(ProjectStatus.allCases, id: \.self) { s in Text(s.label).tag(s) }
                        }
                    }
                }
                Section("项目备忘（可选）") {
                    TextField("记录共同约定或复盘", text: $notes, axis: .vertical).lineLimit(2...5)
                }
            }
            .notebookFormStyle()
            .navigationTitle(editing == nil ? "新建协作项目" : "编辑协作项目")
            .notebookInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            let ok: Bool
                            if let editing {
                                ok = await store.updateTeamProject(
                                    teamID: teamID,
                                    projectID: editing.id,
                                    title: title,
                                    description: description,
                                    color: color,
                                    status: status,
                                    notes: notes
                                )
                            } else {
                                ok = await store.createTeamProject(
                                    teamID: teamID,
                                    title: title,
                                    description: description,
                                    color: color,
                                    notes: notes,
                                    templateID: templateID
                                )
                            }
                            if ok { dismiss() }
                        }
                    }
                    .disabled(store.teamBusy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .notebookSheetFrame(minWidth: 480, idealWidth: 520, minHeight: 400, idealHeight: 520)
    }
}
