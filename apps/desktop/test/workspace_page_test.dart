import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:echotodo_desktop/ui/window_chrome.dart';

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
        darkTheme: Journal.darkTheme,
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

  testWidgets('计划工具可创建重复任务、处理提醒并通过快捷键搜索', (tester) async {
    await mount(tester);
    await tester.tap(find.text('添加任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(TextField))
          .first,
      '晨间阅读',
    );
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    Future<void> press(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await press(find.byKey(const Key('repeat-frequency')));
    await press(find.text('每天').last);
    await press(find.text('前一天 20:00'));
    await tester.runAsync(() => tester.tap(find.text('创建 7 件任务')));
    await settleSave(tester);
    expect(controller.state.tasks, hasLength(7), reason: controller.error);
    expect(controller.state.tasks.first.title, '晨间阅读');
    expect(find.byKey(const Key('task-reminder')), findsOneWidget);
    await tester.runAsync(() => tester.tap(find.text('10 分钟后')));
    await settleSave(tester);
    expect(
      DateTime.parse(
        controller.state.tasks.first.reminderAt!,
      ).isAfter(DateTime.now()),
      isTrue,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('workspace-query')), '晨间');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    expect(find.byKey(const Key('repeat-frequency')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('计划工具在小窗口回顾当天、记录感想并安排次日任务', (tester) async {
    await mount(tester);
    await tester.binding.setSurfaceSize(const Size(640, 480));
    await tester.pumpAndSettle();
    Future<void> press(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await press(find.byKey(const Key('nav-review')));
    await press(find.byKey(const Key('edit-review-note')));
    await tester.enterText(find.byKey(const Key('review-note')), '明天读第二章');
    await tester.runAsync(() => tester.tap(find.text('保存')));
    await settleSave(tester);
    final today = DateTime.now();
    final day = localDay(today);
    expect(controller.state.reviewNotes[day], '明天读第二章');
    await press(find.byKey(const Key('review-previous')));
    expect(find.text('明天读第二章'), findsNothing);
    await press(find.text('回到今天'));
    expect(find.text('明天读第二章'), findsOneWidget);
    await press(find.byKey(const Key('review-add')));
    await tester.enterText(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(TextField))
          .first,
      '读第二章',
    );
    await tester.runAsync(() => tester.tap(find.text('保存')));
    await settleSave(tester);
    expect(
      controller.state.tasks.single.scheduledOn,
      localDay(DateTime(today.year, today.month, today.day + 1)),
    );
    final restored = await tester.runAsync(() => repository.load());
    expect(restored!.reviewNotes[day], '明天读第二章');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('海风来信铺满今天页上沿，周条和概览与海景重叠，切日可返回今天', (tester) async {
    await mount(tester);
    await tester.pumpAndSettle();
    final hero = find.byKey(const Key('coast-image'));
    final header = tester.getRect(hero);
    expect(
      (tester.widget<Image>(hero).image as AssetImage).assetName,
      'assets/coast-day.webp',
    );
    expect(header.top, 0);
    expect(header.right, 1200);
    final week = tester.getRect(find.byKey(const Key('coast-week')));
    final rail = tester.getRect(find.byKey(const Key('daily-progress')));
    expect(week.top, rail.top);
    expect(header.bottom - week.top, 23);
    expect(tester.getBottomLeft(find.text('添加任务')).dy, lessThan(week.top));
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回到今天'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('week-${localDay(DateTime.now())}')), findsOneWidget);
    expect(find.text('回到今天'), findsNothing);
    await tester.tap(find.byKey(const Key('nav-all')));
    await tester.pumpAndSettle();
    expect(hero, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('深色模式下迷你月历切换到指定日期，新增任务使用该日期', (tester) async {
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    await mount(tester);
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.dark,
    );
    final scene = tester.widget<Image>(find.byKey(const Key('coast-image')));
    expect((scene.image as AssetImage).assetName, 'assets/coast-night.webp');
    final now = DateTime.now();
    final target = localDay(
      DateTime(now.year, now.month, now.day == 12 ? 15 : 12),
    );
    final cell = find.byKey(Key('mini-$target'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('quick-title')), '安排一次阅读');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    expect(controller.state.tasks.single.scheduledOn, target);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('任务右键菜单可改期，宽屏编辑从右侧打开，取消不写入', (tester) async {
    // setSurfaceSize changes the render constraints but not MediaQuery.
    tester.view.physicalSize =
        const Size(1200, 850) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await mount(tester);
    await tester.enterText(find.byKey(const Key('quick-title')), '查看项目进度');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    final title = find.text('查看项目进度');
    final viewSize = MediaQuery.sizeOf(
      tester.element(find.byType(WorkspacePage)),
    );
    expect(viewSize.width, greaterThanOrEqualTo(900));
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    final panel = find.byKey(const Key('task-details'));
    expect(tester.getTopLeft(panel).dx, greaterThan(600));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.state.revision, 1);
    // Keep the async menu callback in the same real I/O zone as the save.
    await tester.runAsync(
      () => tester.tap(
        title,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('移到明天')));
    await tester.pump();
    await settleSave(tester);
    final now = DateTime.now();
    expect(
      controller.state.tasks.single.scheduledOn,
      localDay(DateTime(now.year, now.month, now.day + 1)),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('侧栏展示回响品牌并保留待办与专注入口', (tester) async {
    await mount(tester);
    expect(find.text('回响'), findsOneWidget);
    expect(find.text('回响 · 本地版'), findsOneWidget);
    expect(find.text('全部任务'), findsOneWidget);
    expect(find.text('番茄钟'), findsOneWidget);
    expect(find.text('Taskloom'), findsNothing);
  });

  testWidgets('今日任务可标重要、开始、完成和展开撤回，不重复显示', (tester) async {
    final day = localDay(DateTime.now());
    await tester.runAsync(
      () => controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          TodoTask(id: 'one', title: '核对提纲', scheduledOn: day),
          DateTime.now(),
        ),
      ),
    );
    await mount(tester);
    Future<void> action(String key) async {
      final button = find.byKey(Key(key));
      await tester.ensureVisible(button);
      await tester.runAsync(() => tester.tap(button));
      await settleSave(tester);
    }

    await action('priority-one');
    expect(find.text('今日重点'), findsOneWidget);
    expect(controller.state.task('one')!.important, isTrue);
    await action('activity-one');
    expect(find.text('正在进行'), findsOneWidget);
    expect(find.text('核对提纲'), findsOneWidget);
    expect(find.text('今日重点'), findsNothing);
    await tester.tap(find.byKey(const Key('focus-one')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('focus-task-one')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-today')));
    await tester.pumpAndSettle();
    await action('complete-one');
    expect(find.text('核对提纲'), findsNothing);
    await tester.tap(find.byKey(const Key('daily-completed')));
    await tester.pumpAndSettle();
    await action('complete-one');
    expect(find.text('今日重点'), findsOneWidget);
    expect(find.text('核对提纲'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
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
    expect(
      tester.getSize(find.byKey(const Key('coast-image'))).height,
      lessThan(164),
    );
    expect(
      tester.getBottomLeft(find.byKey(const Key('quick-title'))).dy,
      lessThan(360),
    );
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

  testWidgets('全部任务默认折叠已完成并在待办清零时展示回响小结卡', (tester) async {
    await tester.runAsync(
      () => controller.mutate(
        (state) => WorkspaceRules.upsertTask(
          state,
          const TodoTask(
            id: 'done-1',
            title: '已经收尾的任务',
            status: 'done',
            completedAt: '2026-10-10T08:00:00Z',
          ),
          DateTime.utc(2026, 10, 10),
        ),
      ),
    );
    await mount(tester);
    await tester.tap(find.byKey(const Key('nav-all')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('all-filter-bar')), findsOneWidget);
    expect(find.byKey(const Key('all-cleared-card')), findsOneWidget);
    expect(find.text('手头待办已全部清空'), findsOneWidget);
    expect(find.byKey(const Key('all-done-toggle')), findsOneWidget);
    expect(find.text('已经收尾的任务'), findsNothing);

    await tester.tap(find.byKey(const Key('all-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('已经收尾的任务'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('项目详情清单默认折叠已完成，并在全部完成后支持一键结项', (tester) async {
    await tester.runAsync(
      () => controller.mutate((state) {
        var next = WorkspaceRules.upsertProject(
          state,
          const TodoProject(id: 'p1', title: '做大做强'),
        );
        next = WorkspaceRules.upsertTask(
          next,
          const TodoTask(
            id: 'pt-1',
            title: '核心交付物',
            projectId: 'p1',
            status: 'done',
            completedAt: '2026-10-10T08:00:00Z',
          ),
          DateTime.utc(2026, 10, 10),
        );
        return next;
      }),
    );
    await mount(tester);
    await tester.tap(find.text('做大做强').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('project-cleared-card')), findsOneWidget);
    expect(find.text('本项目任务已全部完成'), findsOneWidget);
    expect(find.text('核心交付物'), findsNothing);

    await tester.tap(find.byKey(const Key('project-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('核心交付物'), findsOneWidget);

    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('project-mark-completed'))),
    );
    await settleSave(tester);
    expect(controller.state.project('p1')!.status, 'completed');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('floating mini mode shows today tasks, quick add, and done fold', (
    tester,
  ) async {
    addTearDown(() {
      NativeWindowBridge.miniMode.value = false;
      NativeWindowBridge.alwaysOnTop.value = false;
      NativeWindowBridge.opacity.value = 1.0;
    });
    final today = localDay(DateTime.now());
    await tester.runAsync(
      () => controller.mutate(
        (s) => WorkspaceRules.upsertTask(
          s,
          TodoTask(id: 'mini-t1', title: '悬浮便签待办', scheduledOn: today),
          DateTime.now(),
        ),
      ),
    );
    await mount(tester);
    tester.view.physicalSize = const Size(330, 470);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    NativeWindowBridge.miniMode.value = true;
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('floating-mini-view')), findsOneWidget);
    expect(find.text('悬浮便签待办'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('mini-quick-title')),
      '便签新增任务',
    );
    await tester.runAsync(() => tester.testTextInput.receiveAction(TextInputAction.done));
    await settleSave(tester);
    expect(find.text('便签新增任务'), findsOneWidget);

    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('mini-toggle-mini-t1'))),
    );
    await settleSave(tester);
    expect(find.text('已完成（1）'), findsOneWidget);
    expect(find.text('悬浮便签待办'), findsNothing);

    await tester.tap(find.byKey(const Key('mini-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('悬浮便签待办'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('快速输入口令识别、逾期一键顺延与番茄钟侧栏实时胶囊可用', (tester) async {
    final now = DateTime.now();
    final today = localDay(now);
    final yesterday = localDay(DateTime(now.year, now.month, now.day - 1));
    final tomorrow = localDay(DateTime(now.year, now.month, now.day + 1));

    await tester.runAsync(
      () => controller.mutate(
        (s) => WorkspaceRules.upsertTask(
          s,
          TodoTask(id: 'ov-1', title: '昨日遗留事项', scheduledOn: yesterday),
          now,
        ),
      ),
    );
    await mount(tester);
    await tester.pumpAndSettle();

    // Overdue batch reschedule to today
    expect(find.byKey(const Key('overdue-move-all-today')), findsOneWidget);
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('overdue-move-all-today'))),
    );
    await settleSave(tester);
    expect(controller.state.task('ov-1')!.scheduledOn, today);

    // Quick-capture shorthand: "明天 买手帐贴纸 !" -> scheduled tomorrow + important
    await tester.enterText(
      find.byKey(const Key('quick-title')),
      '明天 买手帐贴纸 !',
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byKey(const Key('quick-add'))));
    await settleSave(tester);
    final created = controller.state.tasks.firstWhere(
      (t) => t.title == '买手帐贴纸',
    );
    expect(created.scheduledOn, tomorrow);
    expect(created.important, isTrue);

    // Focus preset & live sidebar countdown capsule
    await tester.tap(find.byKey(const Key('nav-focus')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('focus-preset-45'))),
    );
    await settleSave(tester);
    expect(controller.focus.state.focusMinutes, 45);
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('focus-start'))),
    );
    await settleSave(tester);
    expect(find.byKey(const Key('nav-focus-live-pill')), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
