import 'dart:io';
import 'package:echotodo_desktop/domain/backup_transfer.dart';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/echoes.dart';
import 'package:echotodo_desktop/domain/habits.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/rewards.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(WorkspaceController controller) => MaterialApp(
  theme: Journal.theme,
  darkTheme: Journal.darkTheme,
  locale: const Locale('zh', 'CN'),
  supportedLocales: const [Locale('zh', 'CN')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: WorkspacePage(controller: controller),
);

void main() {
  test('RewardRules 支持习惯多档阶梯奖励、真实解锁防造假、兑现进入纪念册及删除习惯保留回忆', () {
    var ws = Workspace.empty();
    ws = HabitRules.upsertHabit(
      ws,
      TodoHabit(id: 'h-walk', title: '每日散步', checkins: const ['2026-12-17']),
    );
    ws = RewardRules.upsertReward(
      ws,
      const TodoReward(
        id: 'r-2',
        title: '喝一杯手冲咖啡',
        targetKind: 'habit',
        targetId: 'h-walk',
        targetDays: 2,
      ),
    );
    ws = RewardRules.upsertReward(
      ws,
      const TodoReward(
        id: 'r-7',
        title: '买一本新书',
        targetKind: 'habit',
        targetId: 'h-walk',
        targetDays: 7,
      ),
    );

    // 仅 1 天未达标，不能提前兑现
    expect(rewardProgress(ws, ws.reward('r-2')!).unlocked, isFalse);
    expect(
      () => RewardRules.redeemReward(ws, 'r-2', '2026-12-18'),
      throwsFormatException,
    );
    expect(featuredHabitReward(ws, 'h-walk')!.id, 'r-2');

    // 打满第 2 天后自动解锁
    ws = HabitRules.checkIn(ws, 'h-walk', '2026-12-18', today: '2026-12-18');
    expect(rewardProgress(ws, ws.reward('r-2')!).unlocked, isTrue);
    expect(unlockedRewardsCount(ws), 1);

    // 兑现后进入回响纪念册，且自动切换展示下一档 7 天奖励
    ws = RewardRules.redeemReward(
      ws,
      'r-2',
      '2026-12-18',
      note: '阳光很好',
    );
    expect(ws.reward('r-2')!.status, 'redeemed');
    expect(ws.reward('r-2')!.redeemedOn, '2026-12-18');
    expect(featuredHabitReward(ws, 'h-walk')!.id, 'r-7');

    final milestones = echoMilestones(ws);
    expect(milestones.any((m) => m.kind == 'reward' && m.title == '喝一杯手冲咖啡'), isTrue);

    // 删除原习惯：清理未兑现的 r-7，保留已兑现的 r-2 及其目标名称快照
    ws = HabitRules.deleteHabit(ws, 'h-walk');
    expect(ws.reward('r-7'), isNull);
    expect(ws.reward('r-2')!.targetId, isNull);
    expect(ws.reward('r-2')!.targetTitle, '每日散步');
  });

  test('项目完结自动解锁项目奖励，云同步 diff 与 JSON 备份完整支持 rewards', () {
    var ws = Workspace.empty();
    ws = WorkspaceRules.upsertProject(
      ws,
      const TodoProject(id: 'p1', title: '个人网站上线', status: 'active'),
    );
    ws = RewardRules.upsertReward(
      ws,
      const TodoReward(
        id: 'r-p1',
        title: '看一场 IMAX 电影',
        targetKind: 'project',
        targetId: 'p1',
      ),
    );
    expect(rewardProgress(ws, ws.reward('r-p1')!).unlocked, isFalse);

    final completed = WorkspaceRules.upsertProject(
      ws,
      const TodoProject(id: 'p1', title: '个人网站上线', status: 'completed'),
    );
    expect(rewardProgress(completed, completed.reward('r-p1')!).unlocked, isTrue);

    final redeemed = RewardRules.redeemReward(completed, 'r-p1', '2026-12-18');
    final changes = buildWorkspaceChanges(
      completed,
      redeemed,
      const RecordVersions(
        projects: {'p1': 2},
        tasks: {},
        rewards: {'r-p1': 1},
        settings: 1,
      ),
    );
    expect(changes.rewards.length, 1);
    expect(changes.rewards.first.expectedVersion, 1);
    expect(changes.rewards.first.value!['status'], 'redeemed');

    final exported = formatWorkspaceExportJson(redeemed);
    final parsed = parseBackupImportJson(exported);
    expect(parsed.rewardCount, 1);
    expect(parsed.workspace.reward('r-p1')!.redeemedOn, '2026-12-18');
  });

  group('桌面端心愿奖励完整交互', () {
    late Directory dir;
    late WorkspaceRepository repo;
    late WorkspaceController controller;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echotodo-rewards-test-');
      repo = WorkspaceRepository(dir);
      controller = WorkspaceController(repo);
      await controller.reload();
      await controller.mutate(
        (s) => HabitRules.upsertHabit(
          s,
          TodoHabit(id: 'h1', title: '早起喝温水'),
        ),
      );
    });

    tearDown(() async {
      controller.dispose();
      await repo.close();
      await dir.delete(recursive: true);
    });

    testWidgets('在打卡页设定 1 天奖励、打卡解锁并兑现后出现在回响纪念册', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<void> settleSave() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
        for (var i = 0; controller.saving && i < 100; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(controller.saving, isFalse);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(_app(controller));
      await tester.pump();

      await tester.tap(find.byKey(const Key('nav-habits')));
      await tester.pumpAndSettle();

      // 切换到「心愿奖励」标签并新建一个 1 天达标的奖励
      await tester.tap(find.text('心愿奖励 (0)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rewards-empty-add')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('reward-title')), '喝一杯拿铁');
      await tester.enterText(find.byKey(const Key('reward-days')), '1');
      await tester.runAsync(
        () => tester.tap(find.byKey(const Key('reward-save'))),
      );
      await settleSave();

      expect(controller.state.rewards.length, 1);
      final rewardId = controller.state.rewards.first.id;

      // 切回「日常习惯」，一键打卡解锁该奖励并在习惯卡片上直接兑现
      await tester.tap(find.text('日常习惯'));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('reward-strip-$rewardId')), findsOneWidget);

      await tester.runAsync(
        () => tester.tap(find.byKey(const Key('habit-checkin-h1'))),
      );
      await settleSave();
      expect(find.byKey(Key('redeem-reward-$rewardId')), findsOneWidget);

      await tester.tap(find.byKey(Key('redeem-reward-$rewardId')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('redeem-note')), '第一天拿下');
      await tester.runAsync(
        () => tester.tap(find.byKey(const Key('redeem-confirm'))),
      );
      await settleSave();
      expect(controller.state.reward(rewardId)!.status, 'redeemed');

      // 切到「每日回顾」，检查回响纪念册出现「心愿回响」
      await tester.tap(find.byKey(const Key('nav-review')));
      await tester.pumpAndSettle();
      expect(find.text('心愿回响'), findsOneWidget);
      expect(find.text('喝一杯拿铁'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
