import 'package:flutter/material.dart';
import '../domain/lunar.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import 'journal_theme.dart';

class MonthCalendar extends StatelessWidget {
  final String selectedOn, today;
  final List<TodoTask> tasks;
  final bool busy;
  final ValueChanged<String> onSelect;
  const MonthCalendar({
    super.key,
    required this.selectedOn,
    required this.today,
    required this.tasks,
    required this.busy,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    final days = monthDays(selectedOn);
    final month = selectedOn.substring(0, 7);
    final parents = tasks.map((t) => t.parentId).whereType<String>().toSet();
    final byDay = <String, List<TodoTask>>{};
    for (final task in tasks) {
      if (task.scheduledOn != null && !parents.contains(task.id))
        byDay.putIfAbsent(task.scheduledOn!, () => []).add(task);
    }
    final total = byDay.entries
        .where((e) => e.key.startsWith(month))
        .fold(0, (sum, e) => sum + e.value.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${DateTime.parse(selectedOn).year}年${DateTime.parse(selectedOn).month}月',
                  style: Journal.heading(21),
                ),
                Text(
                  '本月 $total 件安排 · 点击日期查看当天任务',
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('calendar-previous'),
                  tooltip: '上个月',
                  onPressed: busy
                      ? null
                      : () => onSelect(shiftMonth(selectedOn, -1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                TextButton(
                  onPressed: busy ? null : () => onSelect(today),
                  child: const Text('回到今天'),
                ),
                IconButton(
                  key: const Key('calendar-next'),
                  tooltip: '下个月',
                  onPressed: busy
                      ? null
                      : () => onSelect(shiftMonth(selectedOn, 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final label in ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(child: Center(child: Text(label))),
          ],
        ),
        const SizedBox(height: 8),
        Paper(
          shadow: false,
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              children: [
                for (var row = 0; row < days.length ~/ 7; row++)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final date in days.skip(row * 7).take(7))
                        Expanded(
                          child: _cell(
                            context,
                            date,
                            byDay[localDay(date)] ?? [],
                            box.maxWidth < 650,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    DateTime date,
    List<TodoTask> tasks,
    bool compact,
  ) {
    final day = localDay(date), selected = day == selectedOn;
    final inMonth = day.substring(0, 7) == selectedOn.substring(0, 7);
    final pending = tasks.where((t) => t.status != 'done').length;
    final done = tasks.length - pending;
    final lunar = lunarDateLabel(day);
    final festival = calendarFestival(day);
    final subLabel = festival ?? lunar?.label;
    final tooltipParts = [
      day,
      if (lunar != null) '农历${lunar.full}',
      if (festival != null) festival,
    ];
    final cellContent = SizedBox(
      height: compact ? 76 : 104,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    decoration: day == today ? TextDecoration.underline : null,
                    fontWeight: selected ? FontWeight.bold : null,
                    color: selected
                        ? context.palette.onTertiaryContainer
                        : day == today
                        ? context.palette.primary
                        : inMonth
                        ? null
                        : context.muted,
                  ),
                ),
                if (subLabel != null) ...[
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      subLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.2,
                        fontWeight: festival != null ? FontWeight.w600 : null,
                        color: !inMonth
                            ? context.muted.withValues(alpha: .7)
                            : festival != null
                            ? context.palette.primary
                            : selected
                            ? context.palette.onTertiaryContainer.withValues(
                                alpha: .8,
                              )
                            : context.muted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (inMonth && tasks.isNotEmpty) ...[
              Text(
                '$pending 待办 · $done 完成',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, height: 1.2),
              ),
              if (!compact)
                for (final task in tasks.take(2))
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: task.status == 'done'
                          ? context.muted
                          : context.palette.primary,
                      fontSize: 12,
                      height: 1.3,
                      decoration: task.status == 'done'
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
              if (!compact && tasks.length > 2)
                Text(
                  '还有 ${tasks.length - 2} 项',
                  style: const TextStyle(fontSize: 10, height: 1.2),
                ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      label:
          '$day${lunar != null ? '，农历${lunar.full}' : ''}${festival != null ? '，$festival' : ''}，$pending 件待完成，$done 件已完成',
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: selected
              ? context.palette.tertiaryContainer
              : inMonth
              ? context.palette.surface
              : context.palette.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: selected ? context.palette.tertiary : Colors.transparent,
            ),
          ),
          child: Tooltip(
            message: tooltipParts.join(' · '),
            excludeFromSemantics: true,
            waitDuration: const Duration(milliseconds: 500),
            child: InkWell(
              key: Key('calendar-$day'),
              borderRadius: BorderRadius.circular(8),
              onTap: busy || !inMonth ? null : () => onSelect(day),
              child: cellContent,
            ),
          ),
        ),
      ),
    );
  }
}
