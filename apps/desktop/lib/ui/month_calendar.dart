import 'package:flutter/material.dart';
import '../domain/lunar.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import '../i18n/app_locale.dart';
import 'journal_theme.dart';

const _enFullMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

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
    final selectedDate = DateTime.parse(selectedOn);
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
                  dtr(
                    '${selectedDate.year}年${selectedDate.month}月',
                    '${_enFullMonths[selectedDate.month - 1]} ${selectedDate.year}',
                    '${selectedDate.year}年${selectedDate.month}月',
                    '${selectedDate.year}년 ${selectedDate.month}월',
                  ),
                  style: Journal.heading(21),
                ),
                Text(
                  dtr(
                    '本月 $total 件安排 · 点击日期查看当天任务',
                    '$total scheduled this month · Click a day to view tasks',
                    '今月の予定 $total 件 · 日付をクリックして確認',
                    '이번 달 일정 $total개 · 날짜를 눌러 할 일 보기',
                  ),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('calendar-previous'),
                  tooltip: dtr('上个月', 'Previous month', '前の月', '이전 달'),
                  onPressed: busy
                      ? null
                      : () => onSelect(shiftMonth(selectedOn, -1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                TextButton(
                  onPressed: busy ? null : () => onSelect(today),
                  child: Text(dtr('回到今天', 'Today', '今日へ戻る', '오늘로 이동')),
                ),
                IconButton(
                  key: const Key('calendar-next'),
                  tooltip: dtr('下个月', 'Next month', '次の月', '다음 달'),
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
            for (final label in desktopShortWeekdays())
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
    final showLunar = appLangNotifier.value.showChineseLunar;
    final lunar = showLunar ? lunarDateLabel(day) : null;
    final festival = showLunar ? calendarFestival(day) : null;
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
                dtr(
                  '$pending 待办 · $done 完成',
                  '$pending todo · $done done',
                  '未完 $pending · 完了 $done',
                  '대기 $pending · 완료 $done',
                ),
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
                  dtr(
                    '还有 ${tasks.length - 2} 项',
                    '+${tasks.length - 2} more',
                    '他 ${tasks.length - 2} 件',
                    '외 ${tasks.length - 2}개',
                  ),
                  style: const TextStyle(fontSize: 10, height: 1.2),
                ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      label: dtr(
        '$day${lunar != null ? '，农历${lunar.full}' : ''}${festival != null ? '，$festival' : ''}，$pending 件待完成，$done 件已完成',
        '$day, $pending pending, $done completed',
        '$day、未完了 $pending 件、完了 $done 件',
        '$day, 대기 $pending개, 완료 $done개',
      ),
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
