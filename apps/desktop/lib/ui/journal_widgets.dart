import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import 'journal_theme.dart';
import 'journal_ink.dart';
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
