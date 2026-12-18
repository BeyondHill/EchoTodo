import 'dart:io';
import 'package:echotodo_desktop/domain/backup_transfer.dart';
import 'package:echotodo_desktop/domain/cloud_sync.dart';
import 'package:echotodo_desktop/domain/echoes.dart';
import 'package:echotodo_desktop/domain/habits.dart';
import 'package:echotodo_desktop/domain/models.dart';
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
  test('HabitRules 支持新建、一键打卡、补卡、取消打卡、删除与周月统计', () {
    var ws = Workspace.empty();
    final h = TodoHabit(
      id: 'h-water',
      title: '  早起喝温水 ',
      note: ' 唤醒一天 ',
      color: 'sage',
      frequency: 'weekly',
      weeklyTarget: 5,
    );
    ws = HabitRules.upsertHabit(ws, h);
    expect(ws.habits.length, 1);
    expect(ws.habits.first.title, '早起喝温水');
    expect(ws.habits.first.note, '唤醒一天');

    ws = HabitRules.toggleCheckin(ws, 'h-water', '2026-12-17');
    ws = HabitRules.toggleCheckin(ws, 'h-water', '2026-12-15');
    ws = HabitRules.toggleCheckin(ws, 'h-water', '2026-12-16');
    expect(ws.habit('h-water')!.checkins, [
      '2026-12-15',
      '2026-12-16',
      '2026-12-17',
    ]);
    expect(isHabitCheckedOn(ws.habit('h-water')!, '2026-12-17'), isTrue);
    expect(habitWeekCount(ws.habit('h-water')!, '2026-12-17'), 3);
    expect(habitMonthCount(ws.habit('h-water')!, '2026-12-17'), 3);
    expect(dailyHabitSummary(ws, '2026-12-17').checked, 1);
    expect(dailyHabitSummary(ws, '2026-12-17').total, 1);

    // 再次点击同一天则取消打卡；跨天补卡会被拒绝
    ws = HabitRules.toggleCheckin(ws, 'h-water', '2026-12-16', today: '2026-12-16');
    expect(ws.habit('h-water')!.checkins, ['2026-12-15', '2026-12-17']);
    expect(
      () => HabitRules.toggleCheckin(ws, 'h-water', '2026-12-16', today: '2026-12-17'),
      throwsFormatException,
    );

    ws = HabitRules.deleteHabit(ws, 'h-water');
    expect(ws.habits, isEmpty);
  });

  test('累计打卡达到 7/21 天自动写入回响纪念册且按达成日期记录', () {
    final days = [
      for (var i = 1; i <= 21; i++)
        '2026-12-${i.toString().padLeft(2, '0')}',
    ];
    final ws = Workspace(
      habits: [
        TodoHabit(
          id: 'h-read',
          title: '睡前阅读',
          checkins: days,
        ),
      ],
    );
    final milestones = echoMilestones(ws);
    expect(milestones.length, 2);
    expect(milestones[0].kind, 'habit');
    expect(milestones[0].title, '睡前阅读 · 累计 21 天');
    expect(milestones[0].achievedOn, '2026-12-21');
    expect(milestones[0].completedCount, 21);
    expect(milestones[1].title, '睡前阅读 · 累计 7 天');
    expect(milestones[1].achievedOn, '2026-12-07');
    expect(milestones[1].completedCount, 7);
  });

  test('云同步 diff 与 JSON 备份导入导出完整支持 habits', () {
    final h1 = TodoHabit(
      id: 'h1',
      title: '拉伸 10 分钟',
      checkins: const ['2026-12-16'],
    );
    final h2 = TodoHabit(
      id: 'h2',
      title: '早睡',
      color: 'lavender',
    );
    final current = Workspace(revision: 2, habits: [h1]);
    final candidate = Workspace(
      revision: 2,
      habits: [
        h1.copyWith(checkins: const ['2026-12-16', '2026-12-17']),
        h2,
      ],
    );
    final versions = const RecordVersions(
      projects: {},
      tasks: {},
      habits: {'h1': 2},
      settings: 1,
    );
    final changes = buildWorkspaceChanges(current, candidate, versions);
    expect(changes.habits.length, 2);
    final byId = {for (final c in changes.habits) c.id: c};
    expect(byId['h1']!.expectedVersion, 2);
    expect(byId['h1']!.value!['checkins'], ['2026-12-16', '2026-12-17']);
    expect(byId['h2']!.expectedVersion, 0);
    expect(byId['h2']!.value!['title'], '早睡');

    // JSON backup round-trip
    final exported = formatWorkspaceExportJson(candidate);
    final parsed = parseBackupImportJson(exported);
    expect(parsed.habitCount, 2);
    expect(parsed.workspace.habit('h1')!.checkins, ['2026-12-16', '2026-12-17']);

    // Cloud snapshot parsing
    final snap = ServerSnapshot.fromJson({
      'serverRevision': 3,
      'workspace': toServerWorkspaceJson(candidate),
      'recordVersions': {
        'projects': <String, dynamic>{},
        'tasks': <String, dynamic>{},
        'habits': {'h1': 3, 'h2': 3},
        'settings': 1,
      },
    });
    expect(snap.workspace.habits.length, 2);
    expect(snap.recordVersions.habits['h2'], 3);
  });

  group('桌面端打卡页面交互', () {
    late Directory dir;
    late WorkspaceRepository repo;
    late WorkspaceController controller;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echotodo-habits-test-');
      repo = WorkspaceRepository(dir);
      controller = WorkspaceController(repo);
      await controller.reload();
    });

    tearDown(() async {
      controller.dispose();
      await repo.close();
      await dir.delete(recursive: true);
    });

    testWidgets('支持在打卡页新建并一键打卡，且同步显示在今天页快捷条与每日回顾', (tester) async {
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

      // 没有任何习惯时，今天页不显示打卡条
      expect(find.byKey(const Key('today-habits-strip')), findsNothing);

      // 进入「打卡」页并新建一个习惯
      await tester.tap(find.byKey(const Key('nav-habits')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('habits-empty-add')), findsOneWidget);

      await tester.tap(find.byKey(const Key('habits-empty-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('habit-title')), '每日散步');
      await tester.enterText(find.byKey(const Key('habit-note')), '晚饭后走一圈');
      await tester.runAsync(() => tester.tap(find.byKey(const Key('habit-save'))));
      await settleSave();

      expect(controller.state.habits.length, 1);
      final habitId = controller.state.habits.first.id;
      expect(find.text('每日散步'), findsOneWidget);

      // 点击一键打卡
      await tester.runAsync(
        () => tester.tap(find.byKey(Key('habit-checkin-$habitId'))),
      );
      await settleSave();
      final today = localDay(DateTime.now());
      final yesterday = localDay(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(controller.state.habit(habitId)!.checkins, [today]);
      // 点击昨天足迹不允许跨天补卡
      await tester.tap(find.byKey(Key('habit-day-$habitId-$yesterday')));
      await tester.pumpAndSettle();
      expect(controller.state.habit(habitId)!.checkins, [today]);
      expect(
        find.descendant(
          of: find.byKey(Key('habit-checkin-$habitId')),
          matching: find.text('今日已打卡'),
        ),
        findsOneWidget,
      );

      // 切回「今天」页，应出现今日打卡快捷条，并可直接点击取消
      await tester.tap(find.byKey(const Key('nav-today')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today-habits-strip')), findsOneWidget);
      await tester.runAsync(
        () => tester.tap(find.byKey(Key('today-habit-$habitId'))),
      );
      await settleSave();
      expect(controller.state.habit(habitId)!.checkins, isEmpty);

      // 再点一次打回卡，切到「每日回顾」查看当天打卡统计
      await tester.runAsync(
        () => tester.tap(find.byKey(Key('today-habit-$habitId'))),
      );
      await settleSave();
      expect(controller.state.habit(habitId)!.checkins, [today]);
      await tester.tap(find.byKey(const Key('nav-review')));
      await tester.pumpAndSettle();
      expect(find.text('当天打卡'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
