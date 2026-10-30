import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';
import 'package:echotodo_desktop/ui/focus_page.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';

void main() {
  late Directory directory;
  late WorkspaceRepository repository;
  late WorkspaceController controller;
  var repositoryClosed = false;
  setUp(() async {
    repositoryClosed = false;
    directory = await Directory.systemTemp.createTemp('echotodo-ui-test-');
    repository = WorkspaceRepository(directory);
    controller = WorkspaceController(repository);
    await controller.reload();
  });
  tearDown(() async {
    controller.dispose();
    if (!repositoryClosed) await repository.close();
    await directory.delete(recursive: true);
  });
  Future<void> mount(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: Journal.theme,
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('zh', 'CN')],
        home: WorkspacePage(controller: controller),
      ),
    );
    await tester.pump();
  }

  Future<void> settleSave(WidgetTester tester) async {
    // The controller's queue was created in setUp's real zone. Give its first
    // microtask time to start before observing saving, then advance both zones.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    for (
      var attempts = 0;
      (controller.saving || controller.focus.saving) && attempts < 100;
      attempts++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(controller.saving, isFalse, reason: '真实文件保存应在测试等待期限内完成');
    expect(controller.focus.saving, isFalse);
    await tester.pumpAndSettle();
  }

  testWidgets('侧栏展示回响品牌并保留待办与专注入口', (tester) async {
    await mount(tester);
    expect(find.text('回响'), findsOneWidget);
    expect(find.text('回响 · 本地版'), findsOneWidget);
    expect(find.text('全部任务'), findsOneWidget);
    expect(find.text('番茄钟'), findsOneWidget);
    expect(find.text('Taskloom'), findsNothing);
  });

  testWidgets('今日周条选择日期后，新增任务安排到该日', (tester) async {
    await mount(tester);
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final day = localDay(
      now.weekday == 1 ? monday.add(const Duration(days: 1)) : monday,
    );
    await tester.tap(find.byKey(Key('week-$day')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('quick-title')), '所选周日安排');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.state.tasks.single.scheduledOn, day);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('640×480 窗口中今日、月历、四象限、番茄钟和任务便签可用', (tester) async {
    await mount(tester);
    await tester.binding.setSurfaceSize(const Size(640, 480));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('layout-quadrants')));
    await tester.tap(find.byKey(const Key('layout-quadrants')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('nav-future')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('layout-calendar')));
    await tester.tap(find.byKey(const Key('layout-calendar')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('nav-focus')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('focus-start')));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('nav-today')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('添加任务'));
    await tester.tap(find.text('添加任务'));
    await tester.pumpAndSettle();
    expect(find.text('事情便签'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('月历同日三项任务不超出单元格', (tester) async {
    final day = localDay(DateTime.now());
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => controller.mutate(
          (state) => WorkspaceRules.upsertTask(
            state,
            TodoTask(id: 'calendar-$i', title: '日历任务$i', scheduledOn: day),
            DateTime.now(),
          ),
        ),
      );
    }
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-future')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layout-calendar')));
    await tester.pumpAndSettle();
    expect(find.text('还有 1 项'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('番茄钟保留此前专注记录入口', (tester) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await tester.runAsync(
      () => repository.saveFocus(
        FocusState(
          records: [
            FocusRecord(
              id: 'previous',
              mode: 'focus',
              title: '昨天的专注',
              category: 'work',
              durationMs: 25 * 60000,
              completedAt: yesterday,
            ),
          ],
        ),
        0,
      ),
    );
    await tester.runAsync(() => controller.focus.reload());
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-focus')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('昨天的专注'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(FocusPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('昨天的专注'), findsOneWidget);
    expect(find.text('25 分钟'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('桌面提供四象限、月历和番茄钟入口', (tester) async {
    await mount(tester);
    expect(find.text('四象限'), findsOneWidget);
    expect(find.byKey(const Key('nav-focus')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-future')));
    await tester.pumpAndSettle();
    expect(find.text('月历'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('月历选日后快速记录安排到所选日期，日历显示当天任务', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-future')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layout-calendar')));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final day = localDay(DateTime(now.year, now.month, 15));
    final cell = find.byKey(Key('calendar-$day'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await tester.pump();
    await tester.enterText(find.byKey(const Key('quick-title')), '所选日期的安排');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.state.tasks.single.scheduledOn, day);
    expect(find.text('所选日期的安排'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('四象限包含此前未完成，拖拽保存后移动，写入失败保持原象限', (tester) async {
    final day = localDay(DateTime.now().subtract(const Duration(days: 1)));
    await tester.runAsync(
      () => controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          TodoTask(id: 'q', title: '此前未完成任务', scheduledOn: day),
          DateTime.now(),
        ),
      ),
    );
    await mount(tester);
    await tester.tap(find.byKey(const Key('layout-quadrants')));
    await tester.pumpAndSettle();
    expect(find.text('此前未完成任务'), findsOneWidget);
    final source = tester.getCenter(find.byKey(const Key('drag-q')));
    final target =
        tester.getTopLeft(find.byKey(const Key('quadrant-do'))) +
        const Offset(100, 30);
    final gesture = await tester.startGesture(source);
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await gesture.moveTo(target);
    await tester.pump();
    await tester.runAsync(() => gesture.up());
    await settleSave(tester);
    expect(controller.state.task('q')!.important, isTrue);
    expect(controller.state.task('q')!.urgent, isTrue);
    expect(controller.state.task('q')!.scheduledOn, day);
    final blocked = Directory('${directory.path}/workspace.pending.json');
    await tester.runAsync(() => blocked.create());
    await tester.tap(find.byKey(const Key('move-q')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '重要不紧急'));
    await tester.pump();
    await settleSave(tester);
    expect(controller.state.task('q')!.urgent, isTrue);
    expect(find.byKey(const Key('storage-error')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    // PopupMenu schedules onSelected in the fake zone after its route closes.
    // Drain that zone's repository queue before the real-zone tearDown runs.
    var closed = false;
    repository.close().then((_) => closed = true);
    for (var i = 0; !closed && i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(closed, isTrue);
    repositoryClosed = closed;
  });

  testWidgets('番茄钟离开页面仍计时，返回可暂停和结束', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-focus')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('focus-start'))),
    );
    await settleSave(tester);
    expect(controller.focus.state.session!.status, 'running');
    await tester.tap(find.byKey(const Key('nav-today')));
    await tester.pumpAndSettle();
    expect(controller.focus.state.session!.status, 'running');
    await tester.tap(find.byKey(const Key('nav-focus')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('focus-pause'))),
    );
    await settleSave(tester);
    expect(controller.focus.state.session!.status, 'paused');
    expect(find.text('已暂停'), findsOneWidget);
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('focus-stop'))),
    );
    await settleSave(tester);
    expect(controller.focus.state.active, isFalse);
    expect(controller.focus.state.records, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('任务页也显示后台番茄记录保存失败和重试入口', (tester) async {
    await tester.runAsync(() => controller.focus.start('focus'));
    final blocked = Directory('${directory.path}/focus.pending.json');
    await tester.runAsync(() => blocked.create());
    await tester.runAsync(() => controller.focus.stop());
    await mount(tester);
    expect(find.byKey(const Key('focus-storage-error')), findsOneWidget);
    expect(find.text('重试专注保存'), findsOneWidget);
    await tester.runAsync(() => blocked.delete());
    await tester.runAsync(() => tester.tap(find.text('重试专注保存')));
    await settleSave(tester);
    expect(controller.focus.error, isNull);
    expect(controller.focus.state.session, isNull);
    expect(find.byKey(const Key('focus-storage-error')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('今天快速记录按当天安排，并真实保存到本地文件', (tester) async {
    await mount(tester);
    await tester.enterText(find.byKey(const Key('quick-title')), '写桌面客户端');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.error, isNull, reason: '快速记录失败时应报告具体保存错误');
    expect(find.text('写桌面客户端'), findsOneWidget);
    expect(controller.state.tasks.single.scheduledOn, localDay(DateTime.now()));
    expect(controller.state.revision, 1);
    final content = await tester.runAsync(
      () => File(
        '${directory.path}${Platform.pathSeparator}workspace.json',
      ).readAsString(),
    );
    expect(content, contains('写桌面客户端'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('持久化失败保留快速输入，不把未保存任务显示到清单', (tester) async {
    await mount(tester);
    final blocked = Directory(
      '${directory.path}${Platform.pathSeparator}workspace.pending.json',
    );
    await tester.runAsync(() => blocked.create());
    await tester.enterText(find.byKey(const Key('quick-title')), '不能丢掉的草稿');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.state.tasks, isEmpty);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('quick-title')))
          .controller!
          .text,
      '不能丢掉的草稿',
    );
    expect(find.byKey(const Key('storage-error')), findsOneWidget);
    await tester.runAsync(() => blocked.delete());
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.state.tasks.single.title, '不能丢掉的草稿');
    expect(find.byKey(const Key('storage-error')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全部任务显示总任务和一级子任务，子任务可完成', (tester) async {
    await tester.runAsync(
      () => controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          const TodoTask(id: 's', title: '桌面阶段', kind: 'stage'),
          DateTime.utc(2026, 10, 10),
        ),
      ),
    );
    await tester.runAsync(
      () => controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          const TodoTask(id: 'c', title: '实现列表', parentId: 's'),
          DateTime.utc(2026, 10, 10),
        ),
      ),
    );
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-all')));
    await tester.pumpAndSettle();
    expect(find.text('桌面阶段'), findsOneWidget);
    expect(find.text('实现列表'), findsOneWidget);
    expect(find.byKey(const Key('add-child-s')), findsOneWidget);
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('complete-c'))),
    );
    await settleSave(tester);
    expect(controller.state.task('s')!.status, 'done');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
