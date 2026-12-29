import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/habits.dart';
import '../domain/hall.dart';
import '../domain/lunar.dart';
import '../domain/models.dart';
import '../domain/workspace_rules.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'window_chrome.dart';

class FloatingMiniView extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final bool busy;
  final Future<void> Function(TodoHabit habit) onCheckInHabit;
  final Future<void> Function(TodoTask task) onToggleTask;
  final Future<bool> Function(String title) onQuickAddToday;
  final ValueChanged<TodoTask> onOpenTaskInFull;

  const FloatingMiniView({
    super.key,
    required this.controller,
    required this.today,
    required this.busy,
    required this.onCheckInHabit,
    required this.onToggleTask,
    required this.onQuickAddToday,
    required this.onOpenTaskInFull,
  });

  @override
  State<FloatingMiniView> createState() => _FloatingMiniViewState();
}

class _FloatingMiniViewState extends State<FloatingMiniView> {
  final _quickCtrl = TextEditingController();
  bool _doneExpanded = false;

  static const _opacitySteps = [1.0, 0.88, 0.75];

  @override
  void dispose() {
    _quickCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitQuickAdd() async {
    final text = _quickCtrl.text.trim();
    if (text.isEmpty || widget.busy) return;
    final ok = await widget.onQuickAddToday(text);
    if (ok && mounted) _quickCtrl.clear();
  }

  void _cycleOpacity() {
    final current = NativeWindowBridge.opacity.value;
    var nextIndex = 0;
    for (var i = 0; i < _opacitySteps.length; i++) {
      if ((current - _opacitySteps[i]).abs() < 0.04) {
        nextIndex = (i + 1) % _opacitySteps.length;
        break;
      }
    }
    unawaited(NativeWindowBridge.setOpacity(_opacitySteps[nextIndex]));
  }

  String _formatClock(int ms) {
    final totalSec = (ms / 1000).ceil().clamp(0, 99 * 3600);
    final minutes = totalSec ~/ 60;
    final seconds = totalSec % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final state = widget.controller.state;
    final reduceMotion = state.settings.reduceMotion;

    final todayTasks = WorkspaceRules.select(state, 'today', widget.today);
    final overdueTasks = WorkspaceRules.select(state, 'overdue', widget.today);
    final pendingToday = todayTasks
        .where((t) => t.status != 'done')
        .toList(growable: false);
    final doneToday = todayTasks
        .where((t) => t.status == 'done')
        .toList(growable: false);
    final pendingList = <TodoTask>[...overdueTasks, ...pendingToday];

    final personalHabits = state.habits
        .where(
          (h) => h.status == 'active' && habitScheduledOn(h, widget.today),
        )
        .toList(growable: false);
    final hallHabits = widget.controller.isLoggedIn
        ? widget.controller.hall.myItems
        : const <PublicHabitSummary>[];

    final lang = appLangNotifier.value;
    final parsedToday = DateTime.tryParse(widget.today) ?? DateTime.now();
    final dateTag = lang.showChineseLunar
        ? [
            if (lunarDateLabel(widget.today) case final lunar?) lunar.full,
            if (calendarFestival(widget.today) case final festival?) festival,
          ].join(' · ')
        : '${formatDesktopMonthDay(parsedToday, lang)} · ${formatDesktopWeekdayLong(parsedToday, lang)}';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final focusSession = widget.controller.focus.state.session;
    final showFocus =
        widget.controller.focus.state.active && focusSession != null;

    final frameBg = Theme.of(context).scaffoldBackgroundColor;
    final headerTop = isDark
        ? Color.alphaBlend(colors.primary.withValues(alpha: 0.11), colors.surface)
        : Color.alphaBlend(
            const Color(0xFFFFE5A8).withValues(alpha: 0.22),
            colors.surface,
          );
    final rimColor = isDark
        ? colors.primary.withValues(alpha: 0.22)
        : colors.primary.withValues(alpha: 0.18);

    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            key: const Key('floating-mini-view'),
            decoration: BoxDecoration(
              color: frameBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: rimColor, width: 1),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Warm journal top accent hairline
                  Container(
                    height: 2.5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [
                                Color(0xFF7CB9E8),
                                Color(0xFFF3C677),
                                Color(0xFF88C9A1),
                              ]
                            : const [
                                Color(0xFF4F8CC9),
                                Color(0xFFE9B44C),
                                Color(0xFF6EA986),
                              ],
                      ),
                    ),
                  ),
                  // Top draggable sticky-note header
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [headerTop, frameBg],
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: colors.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
            child: Row(
              children: [
                Expanded(
                  child: WindowDragArea(
                    onDoubleTap: () =>
                        unawaited(NativeWindowBridge.setMiniMode(false)),
                    child: Row(
                      children: [
                        const SproutMark(size: 24),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    dtr('今天', 'Today', '今日', '오늘'),
                                    style: Journal.heading(15),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer
                                          .withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${doneToday.length}/${todayTasks.length}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: colors.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (dateTag.isNotEmpty)
                                Text(
                                  dateTag,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: context.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                ValueListenableBuilder<bool>(
                  valueListenable: NativeWindowBridge.alwaysOnTop,
                  builder: (context, pinned, _) => _MiniIconButton(
                    key: const Key('mini-toggle-pin'),
                    tooltip: pinned
                        ? dtr('取消置顶', 'Unpin window', '最前面固定を解除', '항상 위 해제')
                        : dtr('窗口置顶', 'Keep always on top', '常に最前面に固定', '항상 위에 고정'),
                    icon: pinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    active: pinned,
                    onTap: () =>
                        unawaited(NativeWindowBridge.setAlwaysOnTop(!pinned)),
                  ),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: NativeWindowBridge.opacity,
                  builder: (context, alpha, _) => _MiniIconButton(
                    key: const Key('mini-cycle-opacity'),
                    tooltip: dtr(
                      '切换透明度（当前 ${(alpha * 100).round()}%）',
                      'Cycle opacity (${(alpha * 100).round()}%)',
                      '透明度を切替（${(alpha * 100).round()}%）',
                      '투명도 변경 (${(alpha * 100).round()}%)',
                    ),
                    icon: Icons.opacity_rounded,
                    active: alpha < 0.99,
                    onTap: _cycleOpacity,
                  ),
                ),
                _MiniIconButton(
                  key: const Key('mini-restore-window'),
                  tooltip: dtr('恢复完整窗口', 'Expand full window', '通常ウィンドウに戻す', '전체 창으로 복원'),
                  icon: Icons.open_in_full_rounded,
                  onTap: () => unawaited(NativeWindowBridge.setMiniMode(false)),
                ),
                _MiniIconButton(
                  key: const Key('mini-close-window'),
                  tooltip: dtr('隐藏到托盘', 'Hide to tray', 'トレイに隠す', '시스템 트레이로 숨기기'),
                  icon: Icons.close_rounded,
                  danger: true,
                  onTap: () => unawaited(NativeWindowBridge.close()),
                ),
              ],
            ),
          ),

          // Compact active Pomodoro bar
          if (showFocus)
            Container(
              key: const Key('mini-focus-bar'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.45),
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    focusSession.mode == 'break'
                        ? Icons.coffee_outlined
                        : Icons.timer_outlined,
                    size: 15,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatClock(
                      focusSession.mode == 'countup'
                          ? focusSession.elapsed(widget.controller.focus.now())
                          : focusSession.remaining(
                              widget.controller.focus.now(),
                            ),
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      focusSession.title.isEmpty
                          ? (focusSession.mode == 'break'
                                ? dtr('短暂休息', 'Short Break', '小休憩', '짧은 휴식')
                                : dtr('专注计时中', 'Focusing', '集中中', '집중 중'))
                          : focusSession.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  ),
                  _MiniIconButton(
                    tooltip: focusSession.status == 'running'
                        ? dtr('暂停计时', 'Pause', '一時停止', '일시정지')
                        : dtr('继续计时', 'Resume', '再開', '계속'),
                    icon: focusSession.status == 'running'
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    active: true,
                    onTap: () => unawaited(
                      focusSession.status == 'running'
                          ? widget.controller.focus.pause()
                          : widget.controller.focus.resume(),
                    ),
                  ),
                ],
              ),
            ),

          // Quick-add input for Today
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 6),
            child: TextField(
              key: const Key('mini-quick-title'),
              controller: _quickCtrl,
              enabled: !widget.busy && widget.controller.ready,
              maxLength: 200,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                counterText: '',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                prefixIcon: Icon(Icons.add_rounded, size: 17, color: colors.primary),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                hintText: dtr(
                  '记一件事，回车加入今天',
                  'Jot a task, Enter for Today',
                  'タスクを入力、Enterで今日に追加',
                  '할 일을 적고 Enter로 오늘에 추가',
                ),
                hintStyle: TextStyle(fontSize: 12.5, color: context.muted),
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_submitQuickAdd()),
            ),
          ),

          // Compact Today habits pills (personal + joined hall)
          if (personalHabits.isNotEmpty || hallHabits.isNotEmpty)
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final habit in personalHabits) ...[
                    _MiniHabitPill(
                      title: habit.title,
                      checked: isHabitCheckedOn(habit, widget.today),
                      onTap: widget.busy || isHabitCheckedOn(habit, widget.today)
                          ? null
                          : () => unawaited(widget.onCheckInHabit(habit)),
                    ),
                    const SizedBox(width: 6),
                  ],
                  for (final hall in hallHabits) ...[
                    _MiniHabitPill(
                      title: hall.title,
                      checked: hall.checkedInToday,
                      badge: dtr('大厅', 'Hall', 'ホール', '홀'),
                      onTap: widget.busy ||
                              widget.controller.hall.busy ||
                              hall.checkedInToday
                          ? null
                          : () => unawaited(
                              widget.controller.hall.checkIn(
                                hall.id,
                                widget.today,
                              ),
                            ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),

          if (personalHabits.isNotEmpty || hallHabits.isNotEmpty)
            const SizedBox(height: 4),

          // Main scrollable Today task list + collapsible completed section
          Expanded(
            child: !widget.controller.ready
                ? Center(
                    child: Text(
                      widget.controller.loading
                          ? dtr('正在读取今天的清单…', 'Loading today’s tasks…', '今日のリストを読み込み中…', '오늘 목록을 불러오는 중…')
                          : dtr('工作区未就绪', 'Workspace unavailable', '準備中', '워크스페이스 준비 안 됨'),
                      style: TextStyle(fontSize: 12.5, color: context.muted),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                    children: [
                      if (pendingList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 28,
                            horizontal: 12,
                          ),
                          child: Column(
                            children: [
                              const SproutMark(size: 36),
                              const SizedBox(height: 8),
                              Text(
                                doneToday.isNotEmpty
                                    ? dtr('今天安排的都完成啦', 'All done for today!', '今日の予定はすべて完了！', '오늘 할 일을 모두 마쳤어요!')
                                    : dtr('今天还没有待办', 'Nothing scheduled yet', '今日のタスクはまだありません', '오늘 할 일이 아직 없습니다'),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                doneToday.isNotEmpty
                                    ? dtr(
                                        '已完成 ${doneToday.length} 件事，凡有所行，皆有回响。',
                                        '${doneToday.length} tasks finished. Every action leaves an echo.',
                                        '${doneToday.length} 件完了。日々の歩みに、やさしい響きを。',
                                        '${doneToday.length}개 완료. 작은 실천마다 따뜻한 울림이 남습니다.',
                                      )
                                    : dtr(
                                        '在上方输入一句话，回车直接加入今天。',
                                        'Type a line above and press Enter to add to Today.',
                                        '上の入力欄からEnterで今日に追加できます。',
                                        '위 입력창에 적고 Enter를 누르면 오늘에 추가됩니다.',
                                      ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.muted,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final task in pendingList)
                          _MiniTaskRow(
                            task: task,
                            overdue: overdueTasks.any((o) => o.id == task.id),
                            busy: widget.busy,
                            onToggle: () => unawaited(widget.onToggleTask(task)),
                            onOpen: () => widget.onOpenTaskInFull(task),
                          ),
                      if (doneToday.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const JournalRule(),
                        const SizedBox(height: 4),
                        InkWell(
                          key: const Key('mini-done-toggle'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () =>
                              setState(() => _doneExpanded = !_doneExpanded),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                AnimatedRotation(
                                  turns: _doneExpanded ? 0.25 : 0.0,
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: context.muted,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  dtr(
                                    '已完成（${doneToday.length}）',
                                    'Completed (${doneToday.length})',
                                    '完了済み（${doneToday.length}）',
                                    '완료됨 (${doneToday.length})',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        JournalCollapsible(
                          expanded: _doneExpanded,
                          reduceMotion: reduceMotion,
                          child: Column(
                            children: [
                              for (final task in doneToday)
                                _MiniTaskRow(
                                  task: task,
                                  overdue: false,
                                  busy: widget.busy,
                                  onToggle: () =>
                                      unawaited(widget.onToggleTask(task)),
                                  onOpen: () => widget.onOpenTaskInFull(task),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
        // Subtle bottom-right resize grip indicator
        Positioned(
          right: 4,
          bottom: 4,
          child: IgnorePointer(
            child: CustomPaint(
              size: const Size(10, 10),
              painter: _ResizeGripPainter(
                color: context.muted.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
        // Native 8-direction window resize hit-zones
        if (NativeWindowBridge.isWindows) ...[
          const _ResizeZone(
            edge: 'top',
            cursor: SystemMouseCursors.resizeUpDown,
            top: 0,
            left: 12,
            right: 12,
            height: 5,
          ),
          const _ResizeZone(
            edge: 'bottom',
            cursor: SystemMouseCursors.resizeUpDown,
            bottom: 0,
            left: 12,
            right: 12,
            height: 6,
          ),
          const _ResizeZone(
            edge: 'left',
            cursor: SystemMouseCursors.resizeLeftRight,
            left: 0,
            top: 12,
            bottom: 12,
            width: 6,
          ),
          const _ResizeZone(
            edge: 'right',
            cursor: SystemMouseCursors.resizeLeftRight,
            right: 0,
            top: 12,
            bottom: 12,
            width: 6,
          ),
          const _ResizeZone(
            edge: 'topLeft',
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            top: 0,
            left: 0,
            width: 12,
            height: 12,
          ),
          const _ResizeZone(
            edge: 'topRight',
            cursor: SystemMouseCursors.resizeUpRightDownLeft,
            top: 0,
            right: 0,
            width: 12,
            height: 12,
          ),
          const _ResizeZone(
            edge: 'bottomLeft',
            cursor: SystemMouseCursors.resizeUpRightDownLeft,
            bottom: 0,
            left: 0,
            width: 14,
            height: 14,
          ),
          const _ResizeZone(
            edge: 'bottomRight',
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            bottom: 0,
            right: 0,
            width: 16,
            height: 16,
          ),
        ],
      ],
    );
  }
}

class _ResizeZone extends StatelessWidget {
  final String edge;
  final MouseCursor cursor;
  final double? top;
  final double? bottom;
  final double? left;
  final double? right;
  final double? width;
  final double? height;

  const _ResizeZone({
    required this.edge,
    required this.cursor,
    this.top,
    this.bottom,
    this.left,
    this.right,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) => Positioned(
    top: top,
    bottom: bottom,
    left: left,
    right: right,
    width: width,
    height: height,
    child: ExcludeSemantics(
      child: MouseRegion(
        cursor: cursor,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => unawaited(NativeWindowBridge.startResize(edge)),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

class _ResizeGripPainter extends CustomPainter {
  final Color color;
  const _ResizeGripPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.35, size.height),
      Offset(size.width, size.height * 0.35),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.7, size.height),
      Offset(size.width, size.height * 0.7),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ResizeGripPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MiniIconButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final bool danger;

  const _MiniIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  @override
  State<_MiniIconButton> createState() => _MiniIconButtonState();
}

class _MiniIconButtonState extends State<_MiniIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bg = _hovered
        ? (widget.danger
              ? const Color(0xFFD94A4A)
              : colors.primary.withValues(alpha: 0.14))
        : (widget.active
              ? colors.primary.withValues(alpha: 0.12)
              : Colors.transparent);
    final fg = _hovered && widget.danger
        ? Colors.white
        : (widget.active ? colors.primary : context.muted);

    return Semantics(
      button: true,
      label: widget.tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 500),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 26,
              height: 26,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(widget.icon, size: 15, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniHabitPill extends StatelessWidget {
  final String title;
  final bool checked;
  final String? badge;
  final VoidCallback? onTap;

  const _MiniHabitPill({
    required this.title,
    required this.checked,
    this.badge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: checked
          ? colors.primaryContainer.withValues(alpha: 0.52)
          : colors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: checked
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                checked
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 13,
                color: checked ? colors.primary : context.muted,
              ),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontSize: 11.5,
                  color: checked ? colors.primary : colors.onSurface,
                  decoration: checked ? TextDecoration.lineThrough : null,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 4),
                Text(
                  badge!,
                  style: TextStyle(fontSize: 9.5, color: context.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTaskRow extends StatelessWidget {
  final TodoTask task;
  final bool overdue;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  const _MiniTaskRow({
    required this.task,
    required this.overdue,
    required this.busy,
    required this.onToggle,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final done = task.status == 'done';
    final doing = task.status == 'doing';
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: done ? Colors.transparent : colors.surface,
        borderRadius: BorderRadius.circular(9),
        border: done ? null : Border.all(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              InkWell(
                key: Key('mini-toggle-${task.id}'),
                borderRadius: BorderRadius.circular(99),
                onTap: busy ? null : onToggle,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: done
                        ? colors.primary
                        : (doing ? colors.primary : context.muted),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: done ? context.muted : colors.onSurface,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (!done && (overdue || doing || task.important))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            if (overdue)
                              Text(
                                '逾期',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colors.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (overdue && (doing || task.important))
                              const SizedBox(width: 6),
                            if (doing)
                              Text(
                                '进行中',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (doing && task.important)
                              const SizedBox(width: 6),
                            if (task.important)
                              Text(
                                '★ 重要',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colors.tertiary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
