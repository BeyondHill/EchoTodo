import Foundation
import XCTest
@testable import EchoTodoCore

final class WorkspaceTests: XCTestCase {
    private let today = "2026-10-10"
    private let instant = Date(timeIntervalSince1970: 1_791_590_400)

    func testCompletionDerivesStageAndUndoDoesNotDuplicateProgress() throws {
        let stage = TodoTask(title: "作品集", kind: .stage)
        let child = TodoTask(title: "首页", nextStep: "做卡片", parentId: stage.id)
        var state = Workspace(tasks: [stage, child])
        XCTAssertEqual(WorkspaceRules.progress(of: stage.id, in: state).completed, 0)
        state = try WorkspaceRules.completing(child.id, done: true, in: state, now: instant)
        let completion = state.tasks.first { $0.id == stage.id }?.completedAt
        XCTAssertEqual(state.tasks.first { $0.id == stage.id }?.status, .done)
        state = try WorkspaceRules.completing(child.id, done: true, in: state, now: instant.addingTimeInterval(60))
        XCTAssertEqual(WorkspaceRules.progress(of: stage.id, in: state).completed, 1)
        XCTAssertEqual(state.tasks.first { $0.id == stage.id }?.completedAt, completion)
        state = try WorkspaceRules.completing(child.id, done: false, in: state)
        XCTAssertEqual(state.tasks.first { $0.id == stage.id }?.status, .todo)
        XCTAssertNil(state.tasks.first { $0.id == stage.id }?.completedAt)
        XCTAssertThrowsError(try WorkspaceRules.completing(stage.id, done: true, in: state))
    }

    func testDailyViewsDoNotCopyStagesOrRescheduleEarlierTasks() {
        let stage = TodoTask(title: "总任务", kind: .stage, scheduledOn: today)
        let child = TodoTask(title: "步骤", parentId: stage.id, scheduledOn: today)
        let earlier = TodoTask(title: "此前", scheduledOn: "2026-10-09")
        let second = TodoTask(title: "第二件", scheduledOn: today)
        let inbox = TodoTask(title: "待安排")
        let future = TodoTask(title: "明天", scheduledOn: "2026-10-11")
        let state = Workspace(tasks: [stage, child, earlier, second, inbox, future])
        XCTAssertEqual(Set(WorkspaceRules.select(.today, in: state, today: today).map(\.id)), [child.id, second.id])
        XCTAssertEqual(WorkspaceRules.select(.overdue, in: state, today: today).map(\.id), [earlier.id])
        XCTAssertEqual(WorkspaceRules.select(.inbox, in: state, today: today).map(\.id), [inbox.id])
        XCTAssertEqual(WorkspaceRules.select(.future, in: state, today: today).map(\.id), [future.id])
        XCTAssertEqual(state.tasks.first { $0.id == earlier.id }?.scheduledOn, "2026-10-09")
    }

    func testRejectsInvalidDatesAndReversedRange() {
        XCTAssertNil(LocalDay.date(from: "2026-02-30"))
        XCTAssertNil(LocalDay.date(from: "2026-1-01"))
        XCTAssertNotNil(LocalDay.date(from: "2028-02-29"))
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "错误日期", scheduledOn: "2026-02-30"), in: Workspace()))
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "日期倒置", startOn: "2026-10-11", dueOn: today), in: Workspace()))
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "  \n "), in: Workspace()))
    }

    func testLocalDayUsesGregorianDateInSpecifiedTimeZone() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 8 * 3600))
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-09T17:00:00Z"))
        XCTAssertEqual(LocalDay.string(from: date, timeZone: zone), today)
        XCTAssertEqual(LocalDay.string(from: try XCTUnwrap(LocalDay.date(from: today, timeZone: zone)), timeZone: zone), today)
    }

    func testStoredCalendarDateRemainsValidInATimeZoneThatSkippedTheDay() throws {
        let apia = try XCTUnwrap(TimeZone(identifier: "Pacific/Apia"))
        // Samoa skipped this local day, but the stored Gregorian date is still valid.
        XCTAssertNil(LocalDay.date(from: "2011-12-30", timeZone: apia))
        XCTAssertTrue(LocalDay.isValid("2011-12-30"))
        let previousZone = NSTimeZone.default
        NSTimeZone.default = apia
        defer { NSTimeZone.default = previousZone }
        let state = try WorkspaceRules.upserting(TodoTask(title: "历史安排", scheduledOn: "2011-12-30"), in: Workspace())
        try WorkspaceRules.validate(state)
        XCTAssertEqual(state.tasks.first?.scheduledOn, "2011-12-30")
    }

    func testOnlyAllowsOneLevelWithMatchingProject() throws {
        let project = TodoProject(title: "学习")
        let stage = TodoTask(title: "第一阶段", kind: .stage, projectId: project.id)
        let child = TodoTask(title: "步骤", projectId: project.id, parentId: stage.id)
        let state = Workspace(projects: [project], tasks: [stage, child])
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "孙任务", projectId: project.id, parentId: child.id), in: state))
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "错误归属", parentId: stage.id), in: state))
        var changed = stage
        changed.kind = .task
        XCTAssertThrowsError(try WorkspaceRules.upserting(changed, in: state))
        changed = stage
        changed.projectId = nil
        let moved = try WorkspaceRules.upserting(changed, in: state)
        XCTAssertNil(moved.tasks.first { $0.id == child.id }?.projectId)
    }

    func testDoingChildDerivesDoingStageWithoutCompletingIt() throws {
        let stage = TodoTask(title: "阶段", kind: .stage)
        var child = TodoTask(title: "步骤", parentId: stage.id)
        child.status = .doing
        let state = try WorkspaceRules.upserting(child, in: Workspace(tasks: [stage]))
        XCTAssertEqual(state.tasks.first { $0.id == stage.id }?.status, .doing)
        XCTAssertEqual(WorkspaceRules.progress(of: stage.id, in: state).ratio, 0)
    }

    func testProjectMustFinishTasksAndBeRestoredBeforeUndo() throws {
        var project = TodoProject(title: "项目")
        let task = TodoTask(title: "待办", projectId: project.id)
        var state = Workspace(projects: [project], tasks: [task])
        project.status = .completed
        XCTAssertThrowsError(try WorkspaceRules.upserting(project, in: state))
        state = try WorkspaceRules.completing(task.id, done: true, in: state)
        state = try WorkspaceRules.upserting(project, in: state)
        XCTAssertThrowsError(try WorkspaceRules.completing(task.id, done: false, in: state))
        XCTAssertThrowsError(try WorkspaceRules.upserting(TodoTask(title: "新待办", projectId: project.id), in: state))
        project.status = .active
        state = try WorkspaceRules.upserting(project, in: state)
        state = try WorkspaceRules.completing(task.id, done: false, in: state)
        XCTAssertEqual(state.tasks.first?.status, .todo)
    }

    func testPausedAndArchivedProjectsKeepTasks() throws {
        var project = TodoProject(title: "项目")
        let task = TodoTask(title: "任务", projectId: project.id)
        var state = Workspace(projects: [project], tasks: [task])
        for status in [ProjectStatus.paused, .archived, .active] {
            project.status = status
            state = try WorkspaceRules.upserting(project, in: state)
            XCTAssertEqual(state.tasks, [task])
        }
    }

    func testFileStorageRoundTripsAndRepositoryCommitsRevisionAfterSave() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = FileWorkspacePersistence(fileURL: directory.appendingPathComponent("workspace.json"))
        let repository = WorkspaceRepository(persistence: persistence)
        try repository.load()
        XCTAssertTrue(repository.isReady)
        XCTAssertTrue(repository.workspace.tasks.isEmpty)
        let candidate = try WorkspaceRules.upserting(TodoTask(title: "保存", scheduledOn: today), in: repository.workspace)
        try repository.commit(candidate)
        XCTAssertEqual(repository.workspace.revision, 1)
        let reopened = WorkspaceRepository(persistence: persistence)
        try reopened.load()
        XCTAssertEqual(reopened.workspace, repository.workspace)
    }

    func testFailedWriteLeavesSavedSnapshotAndFileIntact() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("workspace.json")
        let disk = FileWorkspacePersistence(fileURL: fileURL)
        let saved = Workspace(tasks: [TodoTask(title: "旧任务")])
        try disk.save(saved)
        let repository = WorkspaceRepository(persistence: RefusingWrites(disk: disk))
        try repository.load()
        let candidate = try WorkspaceRules.upserting(TodoTask(title: "新任务"), in: repository.workspace)
        XCTAssertThrowsError(try repository.commit(candidate))
        XCTAssertEqual(repository.workspace, saved)
        XCTAssertEqual(try disk.load(), saved)
    }

    func testUnreadableSnapshotCannotBeReplacedByAnEmptyWorkspace() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("workspace.json")
        let broken = Data("{broken".utf8)
        try broken.write(to: fileURL)
        let repository = WorkspaceRepository(persistence: FileWorkspacePersistence(fileURL: fileURL))
        XCTAssertThrowsError(try repository.load())
        XCTAssertFalse(repository.isReady)
        XCTAssertThrowsError(try repository.commit(Workspace()))
        XCTAssertEqual(try Data(contentsOf: fileURL), broken)
    }

    func testValidationRejectsUnknownSchemaDuplicateIDsAndBrokenReferences() {
        var state = Workspace(tasks: [TodoTask(title: "失效项目", projectId: "missing")])
        XCTAssertThrowsError(try WorkspaceRules.validate(state))
        state = Workspace()
        state.schemaVersion = 2
        XCTAssertThrowsError(try WorkspaceRules.validate(state))
        let task = TodoTask(title: "重复")
        state = Workspace(tasks: [task, task])
        XCTAssertThrowsError(try WorkspaceRules.validate(state))
    }

    func testStoredStageStatusMustMatchChildren() {
        var stage = TodoTask(title: "阶段", kind: .stage)
        let child = TodoTask(title: "未完成步骤", parentId: stage.id)
        stage.status = .done
        stage.completedAt = "2026-10-10T00:00:00Z"
        XCTAssertThrowsError(try WorkspaceRules.validate(Workspace(tasks: [stage, child])))
    }

    func testStoredCompletionTimestampMustAgreeWithStatus() {
        var task = TodoTask(title: "错误记录")
        task.completedAt = "2026-10-10T00:00:00Z"
        XCTAssertThrowsError(try WorkspaceRules.validate(Workspace(tasks: [task])))
        task.status = .done
        task.completedAt = "not-a-time"
        XCTAssertThrowsError(try WorkspaceRules.validate(Workspace(tasks: [task])))
    }

    func testRepositoryRejectsAnOlderCandidateWithoutReplacingFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = FileWorkspacePersistence(fileURL: directory.appendingPathComponent("workspace.json"))
        let repository = WorkspaceRepository(persistence: disk)
        try repository.load()
        let older = try WorkspaceRules.upserting(TodoTask(title: "旧草稿"), in: repository.workspace)
        let latest = try WorkspaceRules.upserting(TodoTask(title: "已保存任务"), in: repository.workspace)
        try repository.commit(latest)
        XCTAssertThrowsError(try repository.commit(older))
        XCTAssertEqual(repository.workspace.tasks.map(\.title), ["已保存任务"])
        XCTAssertEqual(try disk.load(), repository.workspace)
    }

    func testCloudChangesBuilderOnlyEmitsDiffsAndExplicitNullForDeletes() throws {
        let keep = TodoTask(id: "t1", title: "保持不变")
        let edited = TodoTask(id: "t2", title: "原标题")
        let removed = TodoTask(id: "t3", title: "将删除")
        let added = TodoTask(id: "t4", title: "新增")
        let current = Workspace(revision: 3, tasks: [keep, edited, removed])
        var editedNext = edited
        editedNext.title = "新标题"
        let candidate = Workspace(revision: 3, tasks: [keep, editedNext, added])
        let versions = RecordVersions(projects: [:], tasks: ["t1": 1, "t2": 2, "t3": 3], settings: 1)

        let changes = try CloudChangesBuilder.build(current: current, candidate: candidate, recordVersions: versions)
        XCTAssertTrue(changes.projects.isEmpty)
        XCTAssertNil(changes.settings)
        XCTAssertEqual(changes.tasks.count, 3)

        let encoded = try JSONEncoder().encode(changes)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let tasksJSON = try XCTUnwrap(json["tasks"] as? [[String: Any]])
        let deleteEntry = try XCTUnwrap(tasksJSON.first { ($0["id"] as? String) == "t3" })
        XCTAssertTrue(deleteEntry["value"] is NSNull)
        XCTAssertEqual(deleteEntry["expectedVersion"] as? Int, 3)
    }

    func testResolveWorkspaceSyncModeTriggersMigrationWhenRemoteEmptyAndLocalHasData() throws {
        let emptyRemote = ServerSnapshot(
            serverRevision: 0,
            workspace: try ServerWorkspacePayload(workspace: Workspace()),
            recordVersions: RecordVersions(projects: [:], tasks: [:], settings: 0)
        )
        let localWithTask = Workspace(tasks: [TodoTask(title: "本地待办")])
        XCTAssertEqual(resolveWorkspaceSyncMode(local: localWithTask, remote: emptyRemote, loggedIn: true), .migration)
        XCTAssertEqual(resolveWorkspaceSyncMode(local: Workspace(), remote: emptyRemote, loggedIn: true), .cloud)
        XCTAssertEqual(resolveWorkspaceSyncMode(local: localWithTask, remote: emptyRemote, loggedIn: false), .local)
    }

    func testCloudClientSerializesTokenRefreshAcrossConcurrentRequests() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let storage = MemoryCloudSessionStorage(
            baseURL: "https://api.example.test/api/v1",
            session: CloudSession(
                id: "s1",
                user: CloudUser(id: "7", username: "hua", nickname: "小花"),
                tokens: AuthTokens(
                    accessToken: "expiring",
                    refreshToken: "refresh-v1",
                    tokenType: "Bearer",
                    accessExpiresAt: ISO8601DateFormatter().string(from: fixedNow.addingTimeInterval(10)),
                    refreshExpiresAt: ISO8601DateFormatter().string(from: fixedNow.addingTimeInterval(86_400))
                )
            )
        )
        let transport = MockCloudTransport(now: fixedNow)
        let client = CloudClient(storage: storage, transport: transport, now: { fixedNow })

        async let first = client.getWorkspace()
        async let second = client.getWorkspace()
        let snapshots = try await [first, second]
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(transport.refreshCount, 1)
        let updatedSession = await client.currentSession()
        XCTAssertEqual(updatedSession?.tokens.refreshToken, "refresh-v2")
    }

    func testBackupForMigrationWritesBackupFileAndGuardsRevision() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("workspace.json")
        let disk = FileWorkspacePersistence(fileURL: fileURL)
        let repository = WorkspaceRepository(persistence: disk)
        try repository.load()
        try repository.commit(try WorkspaceRules.upserting(TodoTask(title: "原任务"), in: repository.workspace))

        XCTAssertThrowsError(try repository.backupForMigration(expectedRevision: 0))
        try repository.backupForMigration(expectedRevision: 1)
        let backupURL = directory.appendingPathComponent("workspace.migration-backup.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))
    }

    func testEchoAnalyticsMilestonesAndTrendsAvoidDoubleCountingParentStage() throws {
        let utc = TimeZone(secondsFromGMT: 0)!
        let completedProject = TodoProject(id: "p1", title: "完成个人站", status: .completed, building: .lighthouse)
        let stage = TodoTask(
            id: "s1",
            title: "上线准备阶段",
            kind: .stage,
            status: .done,
            category: .work,
            projectId: "p1",
            scheduledOn: "2026-12-10",
            startOn: "2026-12-10",
            dueOn: "2026-12-15",
            completedAt: "2026-12-15T10:00:00Z"
        )
        let child1 = TodoTask(
            id: "c1",
            title: "配置域名",
            kind: .task,
            status: .done,
            category: .work,
            projectId: "p1",
            parentId: "s1",
            scheduledOn: "2026-12-12",
            completedAt: "2026-12-12T08:00:00Z"
        )
        let child2 = TodoTask(
            id: "c2",
            title: "回归验收",
            kind: .task,
            status: .done,
            category: .work,
            projectId: "p1",
            parentId: "s1",
            scheduledOn: "2026-12-15",
            completedAt: "2026-12-15T09:30:00Z"
        )
        let leaf = TodoTask(
            id: "t1",
            title: "阅读一章书",
            kind: .task,
            status: .done,
            category: .study,
            scheduledOn: "2026-12-17",
            completedAt: "2026-12-17T06:00:00Z"
        )
        let ws = Workspace(projects: [completedProject], tasks: [stage, child1, child2, leaf])

        let milestones = EchoAnalytics.milestones(in: ws, timeZone: utc)
        XCTAssertEqual(milestones.count, 2)
        XCTAssertEqual(milestones[0].kind, .project)
        XCTAssertEqual(milestones[0].completedCount, 2)
        XCTAssertEqual(milestones[0].spanDays, 4)
        XCTAssertEqual(milestones[1].kind, .stage)
        XCTAssertEqual(milestones[1].completedCount, 2)
        XCTAssertEqual(milestones[1].spanDays, 6)

        let week = EchoAnalytics.weeklyTrend(in: ws, endingOn: "2026-12-17", timeZone: utc)
        XCTAssertEqual(week.days.count, 7)
        XCTAssertEqual(week.totalCompleted, 3)
        XCTAssertEqual(week.activeDays, 3)

        let month = EchoAnalytics.monthlySummary(in: ws, monthDay: "2026-12-17", timeZone: utc)
        XCTAssertEqual(month.month, "2026-12")
        XCTAssertEqual(month.totalCompleted, 3)
        XCTAssertEqual(month.milestonesCount, 2)
        XCTAssertEqual(month.byCategory.first { $0.category == .work }?.count, 2)
        XCTAssertEqual(month.byCategory.first { $0.category == .study }?.count, 1)
    }

    func testHabitRulesCheckinMilestonesAndCloudChanges() throws {
        var ws = Workspace()
        let habit = TodoHabit(id: "h-water", title: "早起喝温水", color: .sage, frequency: .weekly, weeklyTarget: 5)
        ws = try HabitRules.upserting(habit, in: ws)
        for day in 1...7 {
            let dayString = String(format: "2026-12-%02d", day)
            ws = try HabitRules.checkingIn(
                habitID: "h-water",
                on: dayString,
                today: dayString,
                in: ws
            )
        }
        XCTAssertEqual(ws.habits.first?.checkins.count, 7)
        XCTAssertEqual(HabitRules.dailySummary(in: ws, on: "2026-12-07"), DailyHabitSummary(checked: 1, total: 1))

        let milestones = EchoAnalytics.milestones(in: ws)
        XCTAssertEqual(milestones.count, 1)
        XCTAssertEqual(milestones[0].kind, .habit)
        XCTAssertEqual(milestones[0].achievedOn, "2026-12-07")

        // 打卡成功后再次打卡不可取消
        let unchanged = try HabitRules.checkingIn(
            habitID: "h-water",
            on: "2026-12-07",
            today: "2026-12-07",
            in: ws
        )
        XCTAssertEqual(unchanged.habits.first?.checkins.count, 7)
        XCTAssertThrowsError(
            try HabitRules.checkingIn(
                habitID: "h-water",
                on: "2026-12-06",
                today: "2026-12-07",
                in: ws
            )
        )
        let nextDay = try HabitRules.checkingIn(
            habitID: "h-water",
            on: "2026-12-08",
            today: "2026-12-08",
            in: ws
        )
        let versions = RecordVersions(projects: [:], tasks: [:], habits: ["h-water": 2], settings: 1)
        let changes = try CloudChangesBuilder.build(current: ws, candidate: nextDay, recordVersions: versions)
        XCTAssertEqual(changes.habits.count, 1)
        XCTAssertEqual(changes.habits[0].expectedVersion, 2)
        XCTAssertEqual(changes.habits[0].value?.checkins.count, 8)
    }

    func testRewardRulesLifecycleProjectCompletionAndCloudChanges() throws {
        var ws = Workspace()
        let habit = TodoHabit(id: "h-read", title: "睡前阅读")
        ws = try HabitRules.upserting(habit, in: ws)

        let r1 = TodoReward(
            id: "r-2",
            title: "买一本新书",
            targetKind: .habit,
            targetId: "h-read",
            targetDays: 2
        )
        let r2 = TodoReward(
            id: "r-7",
            title: "去书店泡一下午",
            targetKind: .habit,
            targetId: "h-read",
            targetDays: 7
        )
        ws = try RewardRules.upserting(r2, in: ws)
        ws = try RewardRules.upserting(r1, in: ws)
        XCTAssertEqual(RewardRules.featuredHabitReward(for: "h-read", in: ws)?.id, "r-2")
        XCTAssertEqual(RewardRules.unlockedCount(in: ws), 0)
        XCTAssertThrowsError(try RewardRules.redeeming(rewardID: "r-2", on: "2026-12-18", in: ws))

        ws = try HabitRules.checkingIn(habitID: "h-read", on: "2026-12-17", today: "2026-12-17", in: ws)
        ws = try HabitRules.checkingIn(habitID: "h-read", on: "2026-12-18", today: "2026-12-18", in: ws)
        XCTAssertEqual(RewardRules.unlockedCount(in: ws), 1)

        let beforeRedeem = ws
        ws = try RewardRules.redeeming(rewardID: "r-2", on: "2026-12-18", note: "兑现啦", in: ws)
        XCTAssertEqual(RewardRules.unlockedCount(in: ws), 0)
        XCTAssertEqual(RewardRules.featuredHabitReward(for: "h-read", in: ws)?.id, "r-7")

        let milestone = EchoAnalytics.milestones(in: ws).first { $0.kind == .reward }
        XCTAssertEqual(milestone?.title, "买一本新书")
        XCTAssertEqual(milestone?.note, "兑现啦")

        let versions = RecordVersions(
            projects: [:],
            tasks: [:],
            habits: ["h-read": 2],
            rewards: ["r-2": 1, "r-7": 1],
            settings: 1
        )
        let changes = try CloudChangesBuilder.build(current: beforeRedeem, candidate: ws, recordVersions: versions)
        XCTAssertEqual(changes.rewards.count, 1)
        XCTAssertEqual(changes.rewards[0].id, "r-2")
        XCTAssertEqual(changes.rewards[0].value?.status, .redeemed)

        // 删除习惯后，清理未兑现奖励并保留已兑现快照
        ws = try HabitRules.deleting("h-read", in: ws)
        XCTAssertEqual(ws.rewards.count, 1)
        XCTAssertEqual(ws.rewards[0].id, "r-2")
        XCTAssertNil(ws.rewards[0].targetId)
        XCTAssertEqual(ws.rewards[0].targetTitle, "睡前阅读")
    }

    func testTeamModelsDecodeSummaryHabitsTasksAndRewards() throws {
        let json = """
        {
          "team": {
            "id": "tm_1",
            "name": "早起打卡小分队",
            "motto": "念念不忘，必有回响",
            "inviteCode": "E7K9M2",
            "myRole": "owner",
            "memberCount": 2,
            "checkedInTodayCount": 2,
            "pendingTaskCount": 1,
            "unlockedRewardCount": 1
          },
          "day": "2026-12-18",
          "members": [
            {"userId": "1", "username": "hua", "nickname": "小花", "role": "owner", "joinedAt": "2026-12-18T00:00:00Z"}
          ],
          "habits": [
            {
              "id": "th_1",
              "title": "早起喝温水",
              "note": "",
              "color": "sage",
              "status": "active",
              "createdBy": "1",
              "totalCheckins": 2,
              "myCheckedToday": true,
              "myTotalDays": 1,
              "todayCheckins": [
                {"userId": "1", "username": "hua", "nickname": "小花", "day": "2026-12-18", "echoCount": 1, "echoedByMe": false}
              ]
            }
          ],
          "tasks": [
            {
              "id": "tt_1",
              "title": "订周末营地",
              "note": "",
              "status": "todo",
              "scheduledOn": "2026-12-18",
              "assigneeUserId": "1",
              "assigneeName": "小花",
              "completedByUserId": null,
              "completedByName": null,
              "completedAt": null,
              "createdBy": "1",
              "version": 1
            }
          ],
          "rewards": [
            {
              "id": "tr_1",
              "title": "周末吃火锅",
              "note": "",
              "targetKind": "habit_checkins",
              "habitId": "th_1",
              "targetCount": 2,
              "currentCount": 2,
              "unlocked": true,
              "status": "active",
              "redeemedOn": null,
              "redeemedByName": null,
              "createdBy": "1"
            }
          ],
          "echoes": [
            {"id": "1", "kind": "checkin", "actorUserId": "1", "actorName": "小花", "message": "点亮了「早起喝温水」", "createdAt": "2026-12-18T01:00:00Z"}
          ]
        }
        """
        let detail = try JSONDecoder().decode(TeamDetail.self, from: Data(json.utf8))
        XCTAssertEqual(detail.team.inviteCode, "E7K9M2")
        XCTAssertTrue(detail.team.isOwner)
        XCTAssertEqual(detail.habits.first?.todayCheckins.first?.echoCount, 1)
        XCTAssertEqual(detail.tasks.first?.assigneeName, "小花")
        XCTAssertTrue(detail.rewards.first?.unlocked ?? false)
    }

    func testPublicHabitDetailDecodesAndComputesHelpers() throws {
        let json = """
        {
          "habit": {
            "id": "ph_1",
            "title": "早起喝温水",
            "note": "一起迎接清晨",
            "category": "morning",
            "color": "sage",
            "visibility": "public",
            "maxMembers": 50,
            "ownerUserId": 1,
            "ownerUsername": "hua",
            "ownerNickname": "小花",
            "memberCount": 12,
            "checkedInTodayCount": 4,
            "totalCheckins": 30,
            "joined": true,
            "myRole": "owner",
            "checkedInToday": true,
            "myTotalDays": 5,
            "createdAt": "2026-12-18T00:00:00Z",
            "updatedAt": "2026-12-18T01:00:00Z"
          },
          "day": "2026-12-18",
          "todayParticipants": [
            {
              "userId": 1,
              "username": "hua",
              "nickname": "小花",
              "checkedAt": "2026-12-18T01:00:00Z",
              "echoCount": 2,
              "echoedByMe": false
            }
          ],
          "myRecentCheckins": ["2026-12-18"]
        }
        """
        let detail = try JSONDecoder().decode(PublicHabitDetail.self, from: Data(json.utf8))
        XCTAssertEqual(detail.id, "ph_1")
        XCTAssertEqual(detail.habit.categoryLabel, "早起")
        XCTAssertEqual(detail.habit.capacityText, "12 / 50 人")
        XCTAssertEqual(detail.habit.ownerDisplayName, "小花")
        XCTAssertTrue(detail.habit.isOwner)
        XCTAssertFalse(detail.habit.isFull)
        XCTAssertEqual(detail.todayParticipants.first?.echoCount, 2)

        let hallMilestones = EchoAnalytics.hallMilestones(from: [detail.habit])
        XCTAssertTrue(hallMilestones.isEmpty)

        let inboxJSON = """
        {
          "todayReceivedCount": 1,
          "items": [
            {
              "id": "hall:ph_1:2026-12-18:2",
              "source": "hall_echo",
              "title": "早起喝温水",
              "actorName": "阿青",
              "message": "给你的「早起喝温水」打卡送来了一份回响 ✨",
              "habitId": "ph_1",
              "createdAt": "2026-12-18T02:00:00Z"
            }
          ]
        }
        """
        let inbox = try JSONDecoder().decode(EchoInbox.self, from: Data(inboxJSON.utf8))
        XCTAssertEqual(inbox.todayReceivedCount, 1)
        XCTAssertEqual(inbox.items.first?.actorName, "阿青")
    }

    func testProjectEnhancementsTemplatesKanbanRoadmapAndTeamProjects() throws {
        // Legacy project JSON without new optional fields still decodes cleanly
        let legacyJSON = """
        {"id":"p-old","title":"旧项目","description":"说明","status":"active","building":"house"}
        """
        let decoded = try JSONDecoder().decode(TodoProject.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.color, .ocean)
        XCTAssertNil(decoded.startOn)
        XCTAssertNil(decoded.dueOn)
        XCTAssertEqual(decoded.notes, "")

        // Reject invalid date order on project
        let badProject = TodoProject(title: "日期倒挂", startOn: "2026-12-30", dueOn: "2026-12-20")
        XCTAssertThrowsError(try WorkspaceRules.upserting(badProject, in: Workspace()))

        // Template instantiation + health + kanban + roadmap
        var ws = Workspace()
        let project = TodoProject(
            id: "proj-1",
            title: "年末发布",
            description: "上线冲刺",
            color: .sage,
            startOn: "2026-12-20",
            dueOn: "2026-12-30",
            notes: "每周五复盘"
        )
        ws = try WorkspaceRules.upserting(project, in: ws)
        let now = Date(timeIntervalSince1970: 1_798_012_800)
        for item in ProjectTemplates.instantiate(projectID: project.id, templateID: "product-launch") {
            ws = try WorkspaceRules.upserting(item, in: ws, now: now)
        }
        let leaves = ws.tasks.filter { $0.parentId != nil }
        XCTAssertEqual(leaves.count, 6)
        ws = try WorkspaceRules.completing(leaves[0].id, done: true, in: ws, now: now)
        var second = leaves[1]
        second.status = .doing
        second.dueOn = "2026-12-21"
        ws = try WorkspaceRules.upserting(second, in: ws, now: now)

        let health = ProjectAnalytics.health(of: project, in: ws, today: "2026-12-23")
        XCTAssertEqual(health.total, 6)
        XCTAssertEqual(health.done, 1)
        XCTAssertEqual(health.doing, 1)
        XCTAssertEqual(health.overdue, 1)
        XCTAssertEqual(health.daysRemaining, 7)
        XCTAssertEqual(health.nextStepTask?.id, second.id)

        let kanban = ProjectAnalytics.kanban(for: project.id, in: ws)
        XCTAssertEqual(kanban.todo.count, 4)
        XCTAssertEqual(kanban.doing.count, 1)
        XCTAssertEqual(kanban.done.count, 1)

        let roadmap = ProjectAnalytics.roadmap(of: project, in: ws, today: "2026-12-23")
        XCTAssertEqual(roadmap.stages.count, 3)
        XCTAssertTrue(roadmap.stages[0].overdue)

        // TeamProject & 3-state TeamTask decoding
        let teamProjJSON = """
        {
          "teamId": "tm_1",
          "teamName": "上线小队",
          "project": {
            "id": "tp_1",
            "title": "v2.0 冲刺",
            "description": "协作",
            "color": "amber",
            "status": "active",
            "startOn": "2026-12-23",
            "dueOn": "2026-12-30",
            "notes": "复盘",
            "createdBy": "1",
            "totalTasks": 4,
            "doingTasks": 1,
            "doneTasks": 2,
            "overdueTasks": 0
          }
        }
        """
        let myTeamProj = try JSONDecoder().decode(MyTeamProjectItem.self, from: Data(teamProjJSON.utf8))
        XCTAssertEqual(myTeamProj.project.ratio, 0.5)

        let teamTaskJSON = """
        {"id":"tt_1","projectId":"tp_1","projectTitle":"v2.0 冲刺","title":"联调","note":"","stageTitle":"开发","status":"doing","createdBy":"1","version":2}
        """
        let decodedTask = try JSONDecoder().decode(TeamTask.self, from: Data(teamTaskJSON.utf8))
        XCTAssertTrue(decodedTask.isDoing)
        XCTAssertEqual(decodedTask.stageTitle, "开发")
    }
}

private struct RefusingWrites: WorkspacePersistence {
    let disk: FileWorkspacePersistence
    func load() throws -> Workspace { try disk.load() }
    func save(_ workspace: Workspace) throws { throw CocoaError(.fileWriteOutOfSpace) }
}

private final class MemoryCloudSessionStorage: CloudSessionPersistence {
    var baseURL: String
    private var session: CloudSession?
    init(baseURL: String, session: CloudSession?) {
        self.baseURL = baseURL
        self.session = session
    }
    func readSession() -> CloudSession? { session }
    func writeSession(_ session: CloudSession?) throws { self.session = session }
    func writeBaseURL(_ baseURL: String) throws {
        self.baseURL = baseURL
        self.session = nil
    }
}

private final class MockCloudTransport: CloudHTTPTransport {
    private let now: Date
    private(set) var refreshCount = 0
    init(now: Date) { self.now = now }

    func send(_ request: URLRequest) async throws -> CloudHTTPResponse {
        let path = request.url?.path ?? ""
        if path.hasSuffix("/auth/refresh") {
            refreshCount += 1
            let formatter = ISO8601DateFormatter()
            let payload: [String: Any] = [
                "code": 0,
                "message": "success",
                "data": [
                    "accessToken": "fresh-access",
                    "refreshToken": "refresh-v2",
                    "tokenType": "Bearer",
                    "accessExpiresAt": formatter.string(from: now.addingTimeInterval(900)),
                    "refreshExpiresAt": formatter.string(from: now.addingTimeInterval(86_400 * 30))
                ]
            ]
            return CloudHTTPResponse(statusCode: 200, data: try JSONSerialization.data(withJSONObject: payload))
        }
        if path.hasSuffix("/workspace") {
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fresh-access")
            let payload: [String: Any] = [
                "code": 0,
                "message": "success",
                "data": [
                    "serverRevision": 1,
                    "workspace": [
                        "schemaVersion": 1,
                        "projects": [],
                        "tasks": [],
                        "settings": ["reduceMotion": false, "dailyEntertainmentMinutes": 90]
                    ],
                    "recordVersions": ["projects": [:], "tasks": [:], "settings": 1]
                ]
            ]
            return CloudHTTPResponse(statusCode: 200, data: try JSONSerialization.data(withJSONObject: payload))
        }
        return CloudHTTPResponse(statusCode: 404, data: Data())
    }
}
