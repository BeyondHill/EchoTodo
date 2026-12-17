import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import 'journal_theme.dart';
import 'journal_ink.dart';
import 'note_dialog.dart';
import '../state/focus_controller.dart';

class SproutMark extends StatelessWidget {
  const SproutMark({super.key});
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(38),
    painter: _SproutPainter(context.palette.primary),
  );
}

class _SproutPainter extends CustomPainter {
  final Color ink;
  const _SproutPainter(this.ink);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final left = Path()
      ..moveTo(18.7, 24.1)
      ..cubicTo(9.6, 25.6, 4.4, 21.1, 3.6, 11.7)
      ..cubicTo(14.9, 11.1, 19.5, 15.3, 18.7, 24.1)
      ..close();
    final right = Path()
      ..moveTo(20.4, 19.1)
      ..cubicTo(20.2, 9, 26.4, 4.6, 36, 4.2)
      ..cubicTo(36.2, 14.2, 30.6, 19.7, 20.4, 19.1)
      ..close();
    canvas.drawPath(
      left.shift(const Offset(-.8, 1.5)),
      Paint()..color = Journal.highlight,
    );
    canvas.drawPath(
      right.shift(const Offset(1.6, 1.2)),
      Paint()..color = ink.withValues(alpha: .17),
    );
    canvas.drawPath(left, pen);
    canvas.drawPath(right, pen);
    canvas.drawPath(
      Path()
        ..moveTo(18.8, 33)
        ..quadraticBezierTo(17.8, 19, 29, 11)
        ..moveTo(18.7, 26)
        ..quadraticBezierTo(15, 20, 10, 17)
        ..moveTo(9, 34)
        ..quadraticBezierTo(19, 32, 29, 33)
        ..moveTo(14, 36)
        ..lineTo(23, 35.5),
      pen..strokeWidth = 1.8,
    );
    canvas.drawPath(
      Path()
        ..moveTo(15, 8)
        ..lineTo(13, 5)
        ..moveTo(19, 6)
        ..lineTo(19.5, 2.8),
      pen..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_SproutPainter oldDelegate) => oldDelegate.ink != ink;
}

class WeekStrip extends StatelessWidget {
  final String day, today;
  final bool enabled;
  final ValueChanged<String> onSelect;
  final List<TodoTask> tasks;
  const WeekStrip({
    super.key,
    required this.day,
    required this.today,
    required this.onSelect,
    required this.tasks,
    required this.enabled,
  });
  @override
  Widget build(BuildContext context) {
    final selected = DateTime.parse(day);
    final monday = DateTime(
      selected.year,
      selected.month,
      selected.day - selected.weekday + 1,
    );
    final parents = tasks.map((t) => t.parentId).whereType<String>().toSet();
    final pending = <String, bool>{};
    for (final task in tasks) {
      final date = task.scheduledOn;
      if (date != null && !parents.contains(task.id)) {
        pending[date] = (pending[date] ?? false) || task.status != 'done';
      }
    }
    return Paper(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: '上一周',
            onPressed: enabled
                ? () => onSelect(
                    localDay(
                      DateTime(selected.year, selected.month, selected.day - 7),
                    ),
                  )
                : null,
            icon: const Icon(Icons.chevron_left, size: 19),
          ),
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _day(
                context,
                DateTime(monday.year, monday.month, monday.day + i),
                pending,
              ),
            ),
          IconButton(
            tooltip: '下一周',
            onPressed: enabled
                ? () => onSelect(
                    localDay(
                      DateTime(selected.year, selected.month, selected.day + 7),
                    ),
                  )
                : null,
            icon: const Icon(Icons.chevron_right, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, DateTime date, Map<String, bool> pending) {
    final id = localDay(date), selected = id == day;
    final colors = context.palette;
    return Semantics(
      selected: selected,
      label: id,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('week-$id'),
          onTap: enabled ? () => onSelect(id) : null,
          borderRadius: Journal.corners,
          child: Column(
            children: [
              Text(
                ['一', '二', '三', '四', '五', '六', '日'][date.weekday - 1],
                style: TextStyle(
                  fontSize: 12,
                  color: selected ? colors.primary : context.muted,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: context.motion,
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  shape: InkCircleBorder(
                    side: selected
                        ? BorderSide(color: colors.tertiary, width: 1.9)
                        : BorderSide.none,
                  ),
                  color: selected
                      ? colors.tertiaryContainer
                      : id == today
                      ? colors.primaryContainer
                      : Colors.transparent,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? colors.tertiary
                        : id == today
                        ? colors.primary
                        : colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (pending[id]) {
                    true => colors.primary,
                    false => colors.outline,
                    null => Colors.transparent,
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  final String title, note;
  const SectionHeading(this.title, {super.key, this.note = ''});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 12),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Journal.heading(17))),
        if (note.isNotEmpty)
          Text(note, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class TodayRail extends StatelessWidget {
  final List<TodoTask> tasks;
  final Workspace state;
  final bool isToday, busy;
  final String day;
  final FocusController focus;
  final VoidCallback onFocus;
  final VoidCallback onInbox, onNewProject;
  final ValueChanged<TodoProject> onProject;
  final ValueChanged<String> onSelect;
  const TodayRail({
    super.key,
    required this.tasks,
    required this.state,
    required this.isToday,
    required this.day,
    required this.focus,
    required this.onFocus,
    required this.busy,
    required this.onInbox,
    required this.onNewProject,
    required this.onProject,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    final done = tasks.where((t) => t.status == 'done').length;
    final parents = state.tasks
        .map((t) => t.parentId)
        .whereType<String>()
        .toSet();
    final inbox = state.tasks
        .where(
          (t) =>
              t.scheduledOn == null &&
              t.status != 'done' &&
              !parents.contains(t.id),
        )
        .length;
    final projects = state.projects.where((p) => p.status == 'active').toList();
    final planned = {
      for (final task in state.tasks)
        if (task.scheduledOn != null &&
            task.status != 'done' &&
            !parents.contains(task.id))
          task.scheduledOn!,
    };
    final minutes =
        (focus.state.records
                    .where((r) => localDay(r.completedAt.toLocal()) == day)
                    .fold(0, (sum, r) => sum + r.durationMs) /
                60000)
            .round();
    final ratio = tasks.isEmpty ? 0.0 : done / tasks.length;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Paper(
            key: const Key('daily-progress'),
            color: context.progressPaper,
            border: context.palette.primary.withValues(alpha: .10),
            shadow: false,
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isToday ? '今日进度' : '当天进度',
                            style: Journal.brand.copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 6),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$done',
                                  style: TextStyle(
                                    color: context.palette.primary,
                                    fontSize: 29,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: ' / ${tasks.length} 件完成',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    CustomPaint(
                      painter: ProgressRing(context.palette.primary, ratio),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 56),
                        child: SizedBox.square(
                          dimension: 64,
                          child: Center(
                            child: Text(
                              '${(ratio * 100).round()}%',
                              style: TextStyle(
                                color: context.palette.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const JournalRule(),
                TextButton(
                  onPressed: onFocus,
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 17),
                      const SizedBox(width: 8),
                      const Text('专注计时'),
                      const Spacer(),
                      Text(
                        focus.ready && focus.error == null
                            ? '$minutes 分钟'
                            : '—',
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
                const JournalRule(),
                TextButton(
                  onPressed: onInbox,
                  child: Row(
                    children: [
                      const Icon(Icons.inbox_outlined, size: 17),
                      const SizedBox(width: 8),
                      const Text('待安排'),
                      const Spacer(),
                      Text('$inbox'),
                      const SizedBox(width: 14),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _MiniCalendar(
            day: day,
            onSelect: onSelect,
            planned: planned,
            busy: busy,
          ),
          const SizedBox(height: 14),
          Paper(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            shadow: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('进行中的项目', style: Journal.heading(16))),
                    TextButton(
                      onPressed: busy ? null : onNewProject,
                      child: const Text('＋ 新建'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (projects.isEmpty)
                  Text(
                    '暂无进行中的项目',
                    style: TextStyle(fontSize: 11, color: context.muted),
                  ),
                for (final project in projects)
                  Builder(
                    builder: (context) {
                      final items = state.tasks.where(
                        (t) =>
                            t.projectId == project.id &&
                            !parents.contains(t.id),
                      );
                      final total = items.length,
                          completed = items
                              .where((t) => t.status == 'done')
                              .length;
                      return InkWell(
                        onTap: () => onProject(project),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      project.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '$completed / $total',
                                    style: TextStyle(
                                      color: context.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: total == 0 ? 0 : completed / total,
                                backgroundColor:
                                    context.palette.surfaceContainerHighest,
                                color: context.palette.primary,
                                minHeight: 4,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class JournalProgress extends StatelessWidget {
  final double value;
  const JournalProgress({super.key, required this.value});
  @override
  Widget build(BuildContext context) => Semantics(
    value: '${(value * 100).round()}%',
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      borderRadius: BorderRadius.circular(6),
      color: context.palette.primary,
      backgroundColor: context.palette.surfaceContainerHighest,
    ),
  );
}

class _MiniCalendar extends StatelessWidget {
  final String day;
  final Set<String> planned;
  final bool busy;
  final ValueChanged<String> onSelect;
  const _MiniCalendar({
    required this.day,
    required this.planned,
    required this.busy,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final current = DateTime.parse(day);
    final days = monthDays(day);
    final today = localDay(DateTime.now());
    final colors = context.palette;
    Widget dateButton(DateTime date) {
      final id = localDay(date), selected = id == day;
      return Expanded(
        child: Semantics(
          label: id,
          selected: selected,
          child: InkWell(
            key: Key('mini-$id'),
            borderRadius: BorderRadius.circular(9),
            onTap: busy ? null : () => onSelect(id),
            child: SizedBox(
              height: 31,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: selected
                          ? colors.tertiaryContainer
                          : id == today
                          ? colors.primaryContainer
                          : null,
                      shape: InkCircleBorder(
                        side: selected
                            ? BorderSide(color: colors.tertiary, width: 1.6)
                            : BorderSide.none,
                      ),
                    ),
                    child: Text(
                      '${date.day}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected || id == today
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: selected
                            ? colors.tertiary
                            : date.month != current.month
                            ? colors.outline
                            : colors.onSurface,
                      ),
                    ),
                  ),
                  if (planned.contains(id))
                    Positioned(
                      bottom: 0,
                      child: Container(
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Paper(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${current.year}年 ${current.month}月',
                  style: Journal.heading(15),
                ),
              ),
              for (final step in [-1, 1])
                IconButton(
                  tooltip: step < 0 ? '上个月' : '下个月',
                  onPressed: busy
                      ? null
                      : () => onSelect(shiftMonth(day, step)),
                  icon: Icon(
                    step < 0 ? Icons.chevron_left : Icons.chevron_right,
                    size: 18,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final name in ['一', '二', '三', '四', '五', '六', '日'])
                Expanded(
                  child: Center(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var start = 0; start < days.length; start += 7)
            Row(
              children: [
                for (final date in days.skip(start).take(7)) dateButton(date),
              ],
            ),
        ],
      ),
    );
  }
}

class JournalOption<T> {
  final T value;
  final String label;

  const JournalOption(this.value, this.label);
}

/// macOS-inspired soft rounded dropdown field with inset pill selection menu.
class JournalSelect<T> extends StatefulWidget {
  final String label;
  final T value;
  final List<JournalOption<T>> options;
  final ValueChanged<T>? onChanged;

  const JournalSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  State<JournalSelect<T>> createState() => _JournalSelectState<T>();
}

class _JournalSelectState<T> extends State<JournalSelect<T>> {
  bool _open = false;
  bool _hovered = false;

  bool get _enabled => widget.onChanged != null;

  String get _currentLabel {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.label;
    }
    return widget.options.isEmpty ? '' : widget.options.first.label;
  }

  Future<void> _showMenu() async {
    if (!_enabled || _open || widget.options.isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final triggerRect = topLeft & box.size;
    setState(() => _open = true);
    final picked = await Navigator.of(context).push<T>(
      _JournalSelectRoute<T>(
        triggerRect: triggerRect,
        overlaySize: overlay.size,
        selectedValue: widget.value,
        options: widget.options,
      ),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked != null && picked != widget.value) {
      widget.onChanged?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final borderColor = _open
        ? colors.primary
        : _hovered && _enabled
        ? colors.outline.withValues(alpha: .7)
        : colors.outlineVariant;
    return MouseRegion(
      cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled ? _showMenu : null,
        child: InputDecorator(
          isFocused: _open,
          isHovering: _hovered && _enabled,
          isEmpty: false,
          decoration: InputDecoration(
            labelText: widget.label,
            enabled: _enabled,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.primary, width: 1.4),
            ),
            contentPadding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _currentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: _enabled
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: .48),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _open ? .5 : 0,
                duration: context.motion,
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 19,
                  color: _open
                      ? colors.primary
                      : _enabled
                      ? colors.onSurfaceVariant
                      : colors.onSurfaceVariant.withValues(alpha: .45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalSelectRoute<T> extends PopupRoute<T> {
  final Rect triggerRect;
  final Size overlaySize;
  final T selectedValue;
  final List<JournalOption<T>> options;

  _JournalSelectRoute({
    required this.triggerRect,
    required this.overlaySize,
    required this.selectedValue,
    required this.options,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '关闭下拉菜单';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    const margin = 12.0;
    const gap = 6.0;
    final spaceBelow = math.max(
      0.0,
      overlaySize.height - triggerRect.bottom - gap - margin,
    );
    final spaceAbove = math.max(0.0, triggerRect.top - gap - margin);
    final openDown = spaceBelow >= 140 || spaceBelow >= spaceAbove;
    final maxHeight = math.min(280.0, openDown ? spaceBelow : spaceAbove);
    final menuWidth = triggerRect.width
        .clamp(140.0, overlaySize.width - 20.0)
        .toDouble();
    final left = triggerRect.left
        .clamp(10.0, math.max(10.0, overlaySize.width - menuWidth - 10.0))
        .toDouble();
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final menu = FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: .97, end: 1.0).animate(curved),
        alignment: openDown ? Alignment.topCenter : Alignment.bottomCenter,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: menuWidth,
            constraints: BoxConstraints(maxHeight: math.max(48.0, maxHeight)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dark
                    ? colors.outlineVariant.withValues(alpha: .9)
                    : colors.outlineVariant,
              ),
              boxShadow: [
                BoxShadow(
                  color: dark
                      ? const Color(0x55000000)
                      : const Color(0x1c253445),
                  blurRadius: 22,
                  spreadRadius: -2,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in options)
                      _JournalSelectItem(
                        label: option.label,
                        selected: option.value == selectedValue,
                        onTap: () => Navigator.of(context).pop(option.value),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        if (openDown)
          Positioned(
            left: left,
            top: triggerRect.bottom + gap,
            child: menu,
          )
        else
          Positioned(
            left: left,
            bottom: overlaySize.height - triggerRect.top + gap,
            child: menu,
          ),
      ],
    );
  }
}

class _JournalSelectItem extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _JournalSelectItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_JournalSelectItem> createState() => _JournalSelectItemState();
}

class _JournalSelectItemState extends State<_JournalSelectItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final fill = widget.selected
        ? colors.primaryContainer
        : _hovered
        ? colors.onSurface.withValues(alpha: .055)
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: widget.selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 16, color: colors.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact macOS-inspired warm-paper calendar date picker.
Future<DateTime?> showJournalDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) => showJournalDialog<DateTime>(
  context: context,
  barrierColor: const Color(0x36142030),
  builder: (context) => _JournalDatePickerDialog(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: helpText,
  ),
);

class _JournalDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;

  const _JournalDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
  });

  @override
  State<_JournalDatePickerDialog> createState() =>
      _JournalDatePickerDialogState();
}

class _JournalDatePickerDialogState extends State<_JournalDatePickerDialog> {
  late DateTime _selected;
  late DateTime _month;
  bool _pickingYear = false;

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _selected = _dayOnly(widget.initialDate);
    _month = DateTime(_selected.year, _selected.month, 1);
  }

  bool _inRange(DateTime day) {
    final first = _dayOnly(widget.firstDate);
    final last = _dayOnly(widget.lastDate);
    return !day.isBefore(first) && !day.isAfter(last);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  void _pick(DateTime day) {
    final target = _dayOnly(day);
    if (!_inRange(target)) return;
    Navigator.of(context).pop(target);
  }

  List<DateTime> _calendarDays() {
    final firstOfMonth = DateTime(_month.year, _month.month, 1);
    final leading = firstOfMonth.weekday - 1;
    final start = DateTime(
      firstOfMonth.year,
      firstOfMonth.month,
      1 - leading,
    );
    return List.generate(
      42,
      (i) => DateTime(start.year, start.month, start.day + i),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final today = _dayOnly(DateTime.now());
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final nextMonday = DateTime(
      today.year,
      today.month,
      today.day + (8 - today.weekday),
    );
    final days = _calendarDays();

    Widget quickChip(String label, DateTime target) {
      final enabled = _inRange(target);
      final active = target == _selected;
      return InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? () => _pick(target) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: active
                ? colors.primaryContainer
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? colors.primary.withValues(alpha: .35)
                  : colors.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: !enabled
                  ? colors.onSurfaceVariant.withValues(alpha: .4)
                  : active
                  ? colors.onPrimaryContainer
                  : colors.onSurface,
            ),
          ),
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 332,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x66000000) : const Color(0x1f253445),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.helpText != null) ...[
              Text(
                widget.helpText!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _pickingYear = !_pickingYear),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${_month.year}年 ${_month.month}月',
                          style: Journal.heading(17).copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _pickingYear
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (!_pickingYear) ...[
                  IconButton(
                    tooltip: '上个月',
                    onPressed: () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '下个月',
                    onPressed: () => _shiftMonth(1),
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                quickChip('今天', today),
                quickChip('明天', tomorrow),
                quickChip('下周一', nextMonday),
              ],
            ),
            const SizedBox(height: 12),
            if (_pickingYear)
              SizedBox(
                height: 236,
                child: GridView.builder(
                  itemCount: 25,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    childAspectRatio: 2.2,
                  ),
                  itemBuilder: (context, index) {
                    final year = today.year - 5 + index;
                    final current = year == _month.year;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() {
                        _month = DateTime(year, _month.month, 1);
                        _pickingYear = false;
                      }),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: current
                              ? colors.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$year',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: current
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: current
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )
            else ...[
              Row(
                children: [
                  for (final name in ['一', '二', '三', '四', '五', '六', '日'])
                    Expanded(
                      child: Center(
                        child: Text(
                          name,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var row = 0; row < 6; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      for (final day in days.skip(row * 7).take(7))
                        Expanded(
                          child: _JournalCalendarCell(
                            day: day,
                            inMonth: day.month == _month.month,
                            selected: day == _selected,
                            isToday: day == today,
                            enabled: _inRange(day),
                            onTap: () => _pick(day),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 6),
            const JournalRule(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: _inRange(_selected) ? () => _pick(_selected) : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                  ),
                  child: const Text('确定'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalCalendarCell extends StatefulWidget {
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool isToday;
  final bool enabled;
  final VoidCallback onTap;

  const _JournalCalendarCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.isToday,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_JournalCalendarCell> createState() => _JournalCalendarCellState();
}

class _JournalCalendarCellState extends State<_JournalCalendarCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final fill = widget.selected
        ? colors.primary
        : _hovered && widget.enabled
        ? colors.primaryContainer.withValues(alpha: .65)
        : Colors.transparent;
    final textColor = !widget.enabled
        ? colors.onSurfaceVariant.withValues(alpha: .28)
        : widget.selected
        ? colors.onPrimary
        : widget.isToday
        ? colors.tertiary
        : widget.inMonth
        ? colors.onSurface
        : colors.onSurfaceVariant.withValues(alpha: .42);

    return Center(
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: widget.isToday && !widget.selected
                  ? Border.all(color: colors.tertiary, width: 1.3)
                  : null,
            ),
            child: Text(
              '${widget.day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: widget.selected || widget.isToday
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact macOS-inspired warm-paper time picker for task reminders.
Future<TimeOfDay?> showJournalTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
}) => showJournalDialog<TimeOfDay>(
  context: context,
  barrierColor: const Color(0x36142030),
  builder: (context) =>
      _JournalTimePickerDialog(initialTime: initialTime, helpText: helpText),
);

class _JournalTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String? helpText;

  const _JournalTimePickerDialog({required this.initialTime, this.helpText});

  @override
  State<_JournalTimePickerDialog> createState() =>
      _JournalTimePickerDialogState();
}

class _JournalTimePickerDialogState extends State<_JournalTimePickerDialog> {
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
  }

  String _pad(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    const presets = [
      (9, 0),
      (12, 0),
      (14, 0),
      (18, 0),
      (20, 0),
      (21, 30),
    ];

    Widget columnList({
      required String title,
      required int count,
      required int selected,
      required ValueChanged<int> onPick,
    }) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(title, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 6),
          Container(
            height: 184,
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(5),
              itemCount: count,
              itemBuilder: (context, index) {
                final active = index == selected;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onPick(index),
                  child: Container(
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _pad(index),
                      style: TextStyle(
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 312,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x66000000) : const Color(0x1f253445),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  widget.helpText ?? '选择时间',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Spacer(),
                Text(
                  '${_pad(_hour)} : ${_pad(_minute)}',
                  style: Journal.heading(20).copyWith(
                    color: colors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (h, m) in presets)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() {
                      _hour = h;
                      _minute = m;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _hour == h && _minute == m
                            ? colors.primaryContainer
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Text(
                        '${_pad(h)}:${_pad(m)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          fontWeight: _hour == h && _minute == m
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _hour == h && _minute == m
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                columnList(
                  title: '时',
                  count: 24,
                  selected: _hour,
                  onPick: (v) => setState(() => _hour = v),
                ),
                const SizedBox(width: 12),
                columnList(
                  title: '分',
                  count: 60,
                  selected: _minute,
                  onPick: (v) => setState(() => _minute = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const JournalRule(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(TimeOfDay(hour: _hour, minute: _minute)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                  ),
                  child: const Text('确定'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
