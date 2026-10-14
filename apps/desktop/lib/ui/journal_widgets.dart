import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'journal_theme.dart';
import 'sketch_art.dart';

class WeekStrip extends StatelessWidget {
  final String day, today;
  final bool enabled;
  final ValueChanged<String> onSelect;
  final VoidCallback onCalendar;
  const WeekStrip({
    super.key,
    required this.day,
    required this.today,
    required this.onSelect,
    required this.onCalendar,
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${selected.month}月', style: Journal.heading(16)),
                  Text(
                    '${selected.year}',
                    style: const TextStyle(fontSize: 11, color: Journal.muted),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(child: _day(monday, i)),
                    ],
                  ),
                ),
              ),
              if (MediaQuery.sizeOf(context).width > 950) ...[
                const SizedBox(width: 24),
                Text('本周', style: Journal.heading(14)),
                const SizedBox(width: 12),
                TextButton(onPressed: onCalendar, child: const Text('查看月历')),
              ],
            ],
          ),
        ),
        const DashedRule(color: Color(0xffcfcfc5)),
      ],
    );
  }

  Widget _day(DateTime monday, int i) {
    final date = DateTime(monday.year, monday.month, monday.day + i),
        id = localDay(DateTime(monday.year, monday.month, monday.day + i));
    final selected = id == day;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('week-$id'),
          onTap: enabled ? () => onSelect(id) : null,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: selected ? Journal.butter : null,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(13),
                topRight: Radius.circular(9),
                bottomLeft: Radius.circular(9),
                bottomRight: Radius.circular(12),
              ),
              border: Border.all(
                color: selected ? Journal.pencil : Colors.transparent,
                width: 1.5,
              ),
              boxShadow: selected
                  ? const [
                      BoxShadow(color: Color(0xffefe8ce), offset: Offset(2, 2)),
                    ]
                  : null,
            ),
            child: Column(
              children: [
                Text(
                  ['一', '二', '三', '四', '五', '六', '日'][i],
                  style: const TextStyle(fontSize: 11, color: Journal.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    decoration: id == today && !selected
                        ? TextDecoration.underline
                        : null,
                  ),
                ),
              ],
            ),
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 24, bottom: 13),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xff909185), width: 1.3)),
    ),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Journal.heading(19))),
        if (note.isNotEmpty)
          Text(
            note,
            style: const TextStyle(fontSize: 11, color: Journal.muted),
          ),
      ],
    ),
  );
}

class TodayRail extends StatelessWidget {
  final List<TodoTask> tasks;
  final Workspace state;
  final bool isToday, busy;
  final VoidCallback onInbox, onNewProject;
  final ValueChanged<TodoProject> onProject;
  const TodayRail({
    super.key,
    required this.tasks,
    required this.state,
    required this.isToday,
    required this.busy,
    required this.onInbox,
    required this.onNewProject,
    required this.onProject,
  });
  @override
  Widget build(BuildContext context) {
    final done = tasks.where((t) => t.status == 'done').length;
    final inbox = state.tasks
        .where(
          (t) =>
              t.scheduledOn == null &&
              t.status != 'done' &&
              !state.tasks.any((c) => c.parentId == t.id),
        )
        .length;
    final projects = state.projects.where((p) => p.status == 'active').toList();
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Paper(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
              shadow: false,
              color: Colors.white,
              child: Text(
                !isToday
                    ? '看看这天的安排吧。'
                    : tasks.isNotEmpty && done == tasks.length
                    ? '都完成啦，歇一会儿吧。'
                    : '一件一件来，我陪着你。',
                style: Journal.heading(16),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: 11),
          const Center(child: SketchArt()),
          const SizedBox(height: 14),
          Paper(
            key: const Key('daily-progress'),
            border: const Color(0xff7c806b),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(isToday ? '今日进度' : '当天进度', style: Journal.heading(17)),
                const SizedBox(height: 9),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$done',
                        style: const TextStyle(
                          fontSize: 39,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                        text: ' / ${tasks.length} 件',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                JournalProgress(value: tasks.isEmpty ? 0 : done / tasks.length),
                const SizedBox(height: 12),
                Text(
                  tasks.isEmpty
                      ? '安排任务后，在这里查看进度。'
                      : done == tasks.length
                      ? '当天安排的任务已完成。'
                      : '还有 ${tasks.length - done} 件任务未完成。',
                  style: const TextStyle(fontSize: 11, color: Journal.muted),
                ),
                const SizedBox(height: 12),
                const DashedRule(color: Color(0xffd9dbc9)),
                TextButton(
                  onPressed: onInbox,
                  child: Row(
                    children: [
                      const Text('待安排'),
                      const Spacer(),
                      Text('$inbox'),
                      const SizedBox(width: 14),
                      const Text('→'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 27),
          Row(
            children: [
              Expanded(child: Text('进行中的项目', style: Journal.heading(17))),
              TextButton(
                onPressed: busy ? null : onNewProject,
                child: const Text('＋ 新建'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (projects.isEmpty)
            const Text(
              '暂无进行中的项目',
              style: TextStyle(fontSize: 11, color: Journal.muted),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: [
              for (final project in projects)
                SizedBox(
                  width: 128,
                  child: InkWell(
                    onTap: () => onProject(project),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            SketchArt(
                              kind: 'plot',
                              building: project.building,
                              width: 128,
                            ),
                            Positioned(
                              top: 128 * .49,
                              left: 20,
                              right: 20,
                              child: Text(
                                project.title,
                                style: Journal.heading(11),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${state.tasks.where((t) => t.projectId == project.id && t.status == "done").length} / ${state.tasks.where((t) => t.projectId == project.id).length} 件完成 ↗',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Journal.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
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
    child: Container(
      height: 9,
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xff7b8066)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: value,
          minHeight: 7,
          color: const Color(0xffc4d590),
          backgroundColor: Colors.white,
        ),
      ),
    ),
  );
}
