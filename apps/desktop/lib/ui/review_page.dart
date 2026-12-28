import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/echoes.dart';
import '../domain/focus.dart';
import '../domain/habits.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'echo_card_dialog.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

class ReviewPage extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final double sideInset;
  final bool compact;
  final ValueChanged<TodoTask> onEdit;
  final ValueChanged<String> onAdd;
  final ValueChanged<TodoProject>? onOpenProject;
  final VoidCallback? onOpenHabits;
  const ReviewPage({
    super.key,
    required this.controller,
    required this.today,
    required this.onEdit,
    required this.onAdd,
    this.sideInset = 28,
    this.compact = false,
    this.onOpenProject,
    this.onOpenHabits,
  });

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  String? selected;
  String _trendSpan = 'week';
  String get day => selected ?? widget.today;

  Widget _stat(String label, String value, String unit) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: context.muted)),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: value,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: ' $unit'),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _note(String note) => _InlineReviewStationery(
    key: const Key('edit-review-note'),
    controller: widget.controller,
    day: day,
    savedNote: note,
  );

  Future<void> _deferTasksToDay(List<TodoTask> tasks, String targetDay) async {
    if (tasks.isEmpty ||
        widget.controller.saving ||
        widget.controller.loading) {
      return;
    }
    final ids = {for (final t in tasks) t.id};
    await widget.controller.mutate((state) {
      var next = state;
      final now = DateTime.now();
      for (final id in ids) {
        final cur = next.task(id);
        if (cur == null || cur.status == 'done') continue;
        next = WorkspaceRules.upsertTask(
          next,
          cur.copyWith(scheduledOn: targetDay),
          now,
        );
      }
      return next;
    });
  }

  Widget _group(
    String title,
    List<TodoTask> tasks,
    String empty, {
    String? addDay,
    String? deferToDay,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 18),
      Row(
        children: [
          Text(title, style: Journal.heading(17)),
          const SizedBox(width: 10),
          Text('${tasks.length}', style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          if (deferToDay != null && tasks.isNotEmpty)
            TextButton.icon(
              key: const Key('review-defer-all-tomorrow'),
              onPressed: widget.controller.saving
                  ? null
                  : () => unawaited(_deferTasksToDay(tasks, deferToDay)),
              icon: const Icon(Icons.redo_rounded, size: 15),
              label: Text('全部顺延到 ${deferToDay.substring(5)}'),
            ),
          if (addDay != null)
            TextButton(
              key: const Key('review-add'),
              onPressed: () => widget.onAdd(addDay),
              child: Text('＋ 安排到 ${addDay.substring(5)}'),
            ),
        ],
      ),
      const Divider(),
      if (tasks.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            empty,
            style: TextStyle(fontSize: 12, color: context.muted),
          ),
        ),
      for (final task in tasks) ...[
        InkWell(
          onTap: () => widget.onEdit(task),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Icon(
                  task.status == 'done'
                      ? Icons.check
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: context.palette.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.title),
                      if (task.status != 'done' && task.nextStep.isNotEmpty)
                        Text(
                          task.nextStep,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (deferToDay != null && task.status != 'done') ...[
                  const SizedBox(width: 8),
                  TextButton(
                    key: Key('review-defer-${task.id}'),
                    onPressed: widget.controller.saving
                        ? null
                        : () => unawaited(_deferTasksToDay([task], deferToDay)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      '顺延次日 →',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      widget.controller.state.project(task.projectId)?.title ??
                          '个人待办',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: context.muted),
              ],
            ),
          ),
        ),
        const JournalRule(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final review = dailyReview(controller.state.tasks, day);
    final next = shiftDay(day, 1);
    final records = controller.focus.state.records
        .where((r) => localDay(r.completedAt.toLocal()) == day)
        .toList();
    final minutes =
        (records.fold<int>(0, (total, r) => total + r.durationMs) / 60000)
            .round();
    final habitSummary = dailyHabitSummary(controller.state, day);
    final ready = controller.focus.ready && controller.focus.error == null;
    final groups = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '按实际完成日期统计。待办和次日计划随当前安排更新，点击任务可编辑。',
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
        _group('当天完成', review.completed, '当天还没有完成记录。'),
        _group('仍未完成', review.pending, '当天计划中没有待办事项。', deferToDay: next),
        _group('次日计划', review.tomorrow, '次日还没有安排。', addDay: next),
      ],
    );
    final note = _note(controller.state.reviewNotes[day] ?? '');
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            widget.sideInset,
            widget.compact ? 8 : 10,
            widget.sideInset,
            16,
          ),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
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
                            '$day · ${day == widget.today ? "今天" : "往日"}',
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const JournalTitle('每日回顾'),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('review-previous'),
                      tooltip: '前一天',
                      onPressed: day == '0001-01-01'
                          ? null
                          : () => setState(() => selected = shiftDay(day, -1)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton(
                      onPressed: day == widget.today
                          ? null
                          : () => setState(() => selected = null),
                      child: const Text('回到今天'),
                    ),
                    IconButton(
                      tooltip: '后一天',
                      onPressed: day.compareTo(widget.today) >= 0
                          ? null
                          : () => setState(
                              () =>
                                  selected = next == widget.today ? null : next,
                            ),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: context.palette.primaryContainer,
              borderRadius: Journal.corners,
            ),
            child: Row(
              children: [
                _stat('实际完成', '${review.completed.length}', '件'),
                _stat('计划中待办', '${review.pending.length}', '件'),
                if (habitSummary.total > 0)
                  _stat(
                    '当天打卡',
                    '${habitSummary.checked}',
                    '/ ${habitSummary.total} 项',
                  ),
                _stat(
                  controller.isCloudMode ? '累计专注' : '本机专注',
                  ready ? '$minutes' : '—',
                  ready ? '分钟 · ${records.length} 轮' : '',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 780
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: groups),
                      const SizedBox(width: 32),
                      SizedBox(width: 268, child: note),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [groups, const SizedBox(height: 18), note],
                  ),
          ),
          const SizedBox(height: 24),
          _trendSection(context, ready ? controller.focus.state.records : const []),
                const SizedBox(height: 20),
                _milestonesSection(context),
                const SizedBox(height: 8),
              ],
            ),
              ),
            ),
          ),
        ),
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(top: 10),
              child: BottomHorizonScene(
                scene: 'review',
                height: 215,
                alignment: Alignment(0, .35),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _trendSection(BuildContext context, List<FocusRecord> records) {
    final colors = context.palette;
    final weekly = weeklyEchoTrend(widget.controller.state.tasks, records, day);
    final monthly = monthlyEchoSummary(widget.controller.state, records, day);
    return Material(
      key: const Key('echo-trend-card'),
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Journal.corners,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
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
                      '念念不忘，必有回响',
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                    const SizedBox(height: 4),
                    Text('周 / 月回顾趋势', style: Journal.heading(19)),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        final note =
                            (widget.controller.state.reviewNotes[day] ?? '')
                                .trim();
                        showJournalDialog<void>(
                          context: context,
                          reduceMotion:
                              widget.controller.state.settings.reduceMotion,
                          builder: (_) => _trendSpan == 'week'
                              ? EchoCardDialog(
                                  badge: '近 7 天回响',
                                  title:
                                      '这一周，完成了 ${weekly.totalCompleted} 件实事',
                                  subtitle: note.isNotEmpty
                                      ? note
                                      : '一步一步记下，逐件完成，时间终会给你回响。',
                                  metrics: [
                                    EchoCardMetric(
                                      '完成任务',
                                      '${weekly.totalCompleted} 件',
                                    ),
                                    EchoCardMetric(
                                      '推进天数',
                                      '${weekly.activeDays} / 7 天',
                                    ),
                                    EchoCardMetric(
                                      '累计专注',
                                      '${weekly.totalFocusMinutes} 分钟',
                                    ),
                                  ],
                                  footerDate:
                                      '${weekly.days.first.day} ~ $day',
                                  fileStem: 'echotodo-week-$day',
                                )
                              : EchoCardDialog(
                                  badge: '月度回响 · ${monthly.month}',
                                  title:
                                      '本月共完成 ${monthly.totalCompleted} 件事项',
                                  subtitle: note.isNotEmpty
                                      ? note
                                      : '把大目标拆成每天能完成的小步骤，就会看见远方。',
                                  metrics: [
                                    EchoCardMetric(
                                      '本月完成',
                                      '${monthly.totalCompleted} 件',
                                    ),
                                    EchoCardMetric(
                                      '推进天数',
                                      '${monthly.activeDays} 天',
                                    ),
                                    EchoCardMetric(
                                      '成果纪念',
                                      '${monthly.milestonesCount} 项',
                                    ),
                                    EchoCardMetric(
                                      '累计专注',
                                      '${monthly.totalFocusMinutes} 分钟',
                                    ),
                                  ],
                                  footerDate: monthly.month,
                                  fileStem: 'echotodo-month-${monthly.month}',
                                ),
                        );
                      },
                      icon: const Icon(Icons.photo_camera_back_outlined, size: 16),
                      label: const Text('生成纪念卡'),
                    ),
                    SegmentedButton<String>(
                      segments: [
                        const ButtonSegment(value: 'week', label: Text('近 7 天')),
                        ButtonSegment(
                          value: 'month',
                          label: Text('本月 ${monthly.month}'),
                        ),
                      ],
                      selected: {_trendSpan},
                      onSelectionChanged: (v) =>
                          setState(() => _trendSpan = v.first),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_trendSpan == 'week') ...[
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  Text('近 7 天完成：${weekly.totalCompleted} 件'),
                  Text('有推进的天数：${weekly.activeDays} / 7 天'),
                  Text('本机专注：${weekly.totalFocusMinutes} 分钟'),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final point in weekly.days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Tooltip(
                          message:
                              '${point.day}：完成 ${point.completedCount} 件，专注 ${point.focusMinutes} 分钟',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(
                              () => selected = point.day == widget.today
                                  ? null
                                  : point.day,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: point.day == day
                                    ? colors.primaryContainer.withValues(
                                        alpha: .65,
                                      )
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    point.completedCount == 0
                                        ? ''
                                        : '${point.completedCount}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: context.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    width: 22,
                                    height: 72,
                                    alignment: Alignment.bottomCenter,
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    child: FractionallySizedBox(
                                      heightFactor: weekly.maxCompleted == 0
                                          ? 0.06
                                          : (point.completedCount == 0
                                                ? 0.06
                                                : (point.completedCount /
                                                          weekly.maxCompleted)
                                                      .clamp(0.16, 1.0)),
                                      widthFactor: 1,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: colors.primary,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(5),
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    point.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: context.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '点击任意一天可查看当天回顾；不以连续打卡惩罚。',
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ] else ...[
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  Text('本月完成：${monthly.totalCompleted} 件'),
                  Text('推进天数：${monthly.activeDays} 天'),
                  Text('达成成果纪念：${monthly.milestonesCount} 项'),
                  Text('本机专注：${monthly.totalFocusMinutes} 分钟'),
                ],
              ),
              const SizedBox(height: 16),
              for (final stat in monthly.byCategory) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      SizedBox(width: 44, child: Text(stat.label)),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: monthly.totalCompleted == 0
                                ? 0
                                : stat.count / monthly.totalCompleted,
                            backgroundColor: colors.surfaceContainerLow,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 46,
                        child: Text(
                          '${stat.count} 件',
                          textAlign: TextAlign.right,
                          style: TextStyle(fontSize: 12, color: context.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _milestonesSection(BuildContext context) {
    final colors = context.palette;
    final items = [
      ...echoMilestones(widget.controller.state),
      ...hallEchoMilestones(widget.controller.hall.myItems),
    ];
    return Material(
      key: const Key('echo-milestones-card'),
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Journal.corners,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '项目、阶段、习惯与心愿成果',
              style: TextStyle(fontSize: 12, color: context.muted),
            ),
            const SizedBox(height: 4),
            Text('回响纪念册（${items.length}）', style: Journal.heading(19)),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Text(
                '念念不忘，必有回响。完成一个跨天总任务、项目，累计打卡达到 7 / 21 / 50 / 100 天，或兑现心愿奖励后，这里会为你留下温暖的成果纪念。',
                style: TextStyle(fontSize: 13, color: context.muted),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: 248,
                      child: Material(
                        color: colors.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: Journal.corners,
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: InkWell(
                          borderRadius: Journal.corners,
                          onTap: () {
                            if (item.kind == 'habit') {
                              widget.onOpenHabits?.call();
                            } else if (item.kind == 'reward') {
                              if (item.projectId != null) {
                                final proj = widget.controller.state.project(
                                  item.projectId,
                                );
                                if (proj != null) {
                                  widget.onOpenProject?.call(proj);
                                  return;
                                }
                              }
                              widget.onOpenHabits?.call();
                            } else if (item.kind == 'project' &&
                                item.projectId != null) {
                              final proj = widget.controller.state.project(
                                item.projectId,
                              );
                              if (proj != null) widget.onOpenProject?.call(proj);
                            } else {
                              final task = widget.controller.state.task(item.id);
                              if (task != null) widget.onEdit(task);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: item.kind == 'project'
                                            ? colors.primaryContainer
                                            : item.kind == 'reward'
                                            ? Journal.highlight.withValues(
                                                alpha: .42,
                                              )
                                            : item.kind == 'habit'
                                            ? colors.secondaryContainer
                                            : colors.tertiaryContainer,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        item.kind == 'project'
                                            ? '项目回响'
                                            : item.kind == 'reward'
                                            ? '心愿回响'
                                            : item.kind == 'habit'
                                            ? '习惯回响'
                                            : '阶段回响',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      item.achievedOn.isEmpty
                                          ? '已达成'
                                          : item.achievedOn,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.muted,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: '保存纪念卡 PNG',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(2),
                                      icon: const Icon(
                                        Icons.download_outlined,
                                        size: 15,
                                      ),
                                      onPressed: () {
                                        final badge = item.kind == 'project'
                                            ? '项目竣工回响'
                                            : item.kind == 'habit'
                                            ? '习惯坚持回响'
                                            : item.kind == 'reward'
                                            ? '心愿兑现回响'
                                            : '阶段成果回响';
                                        showJournalDialog<void>(
                                          context: context,
                                          reduceMotion: widget
                                              .controller
                                              .state
                                              .settings
                                              .reduceMotion,
                                          builder: (_) => EchoCardDialog(
                                            badge: badge,
                                            title: item.title,
                                            subtitle:
                                                item.note ??
                                                '每一件认真完成的事，都是写给未来的回响。',
                                            metrics: [
                                              if (item.kind == 'habit')
                                                EchoCardMetric(
                                                  '累计坚持',
                                                  '${item.completedCount} 天',
                                                )
                                              else if (item.kind == 'reward')
                                                EchoCardMetric(
                                                  '达成目标',
                                                  item.projectTitle ?? '心愿达成',
                                                )
                                              else
                                                EchoCardMetric(
                                                  '完成事项',
                                                  '${item.completedCount} 件',
                                                ),
                                              if (item.spanDays != null)
                                                EchoCardMetric(
                                                  '跨越天数',
                                                  '${item.spanDays} 天',
                                                ),
                                            ],
                                            footerDate:
                                                item.achievedOn.isEmpty
                                                ? day
                                                : item.achievedOn,
                                            fileStem:
                                                'echotodo-milestone-${item.id}',
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  item.kind == 'reward'
                                      ? '${item.projectTitle != null ? '来自「${item.projectTitle}」' : '心愿已兑现'}'
                                        '${item.note != null ? ' · ${item.note}' : ''}'
                                      : item.kind == 'habit'
                                      ? '累计打卡 ${item.completedCount} 天'
                                        '${item.spanDays != null ? ' · 跨越 ${item.spanDays} 天' : ''}'
                                      : '完成 ${item.completedCount} 件事项'
                                        '${item.spanDays != null ? ' · 历时 ${item.spanDays} 天' : ''}'
                                        '${item.kind == 'stage' && item.projectTitle != null ? ' · ${item.projectTitle}' : ''}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _InlineReviewStationery extends StatefulWidget {
  final WorkspaceController controller;
  final String day;
  final String savedNote;
  const _InlineReviewStationery({
    super.key,
    required this.controller,
    required this.day,
    required this.savedNote,
  });

  @override
  State<_InlineReviewStationery> createState() =>
      _InlineReviewStationeryState();
}

class _InlineReviewStationeryState extends State<_InlineReviewStationery> {
  late final TextEditingController _text = TextEditingController(
    text: widget.savedNote,
  );
  final FocusNode _focusNode = FocusNode();
  bool _saving = false;
  bool _justSaved = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _InlineReviewStationery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day != widget.day) {
      _justSaved = false;
      if (_text.text != widget.savedNote) {
        _text.text = widget.savedNote;
      }
    } else if (!_focusNode.hasFocus && _text.text != widget.savedNote) {
      _text.text = widget.savedNote;
    }
  }

  @override
  void dispose() {
    _text.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _text.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_justSaved) _justSaved = false;
    if (mounted) setState(() {});
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus && _isDirty && !_saving) {
      unawaited(_save());
    } else if (mounted) {
      setState(() {});
    }
  }

  bool get _isDirty => _text.text.trim() != widget.savedNote.trim();

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final value = _text.text.trim();
    final targetDay = widget.day;
    final ok = await widget.controller.mutate((state) {
      final notes = {...state.reviewNotes};
      if (value.isEmpty) {
        notes.remove(targetDay);
      } else {
        notes[targetDay] = value;
      }
      return state.copyWith(reviewNotes: notes);
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      _justSaved = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final paperTint = dark
        ? Color.alphaBlend(
            colors.secondary.withValues(alpha: .07),
            colors.surface,
          )
        : const Color(0xFFFFFCF3);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!_focusNode.hasFocus) _focusNode.requestFocus();
      },
      child: Container(
        decoration: BoxDecoration(
          color: paperTint,
          borderRadius: Journal.corners,
          border: Border.all(
            color: _focusNode.hasFocus
                ? colors.primary.withValues(alpha: .55)
                : colors.outlineVariant,
          ),
        ),
        child: CustomPaint(
          painter: _StationeryLinesPainter(
            lineColor: colors.outlineVariant.withValues(
              alpha: dark ? .28 : .42,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 16,
                      color: colors.secondary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text('留给明天的一句话', style: Journal.heading(16.5)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(
                      LogicalKeyboardKey.enter,
                      control: true,
                    ): () => unawaited(_save()),
                    const SingleActivator(
                      LogicalKeyboardKey.enter,
                      meta: true,
                    ): () => unawaited(_save()),
                  },
                  child: TextField(
                    key: const Key('review-note'),
                    controller: _text,
                    focusNode: _focusNode,
                    enabled: !_saving,
                    minLines: 4,
                    maxLines: 6,
                    maxLength: 500,
                    style: const TextStyle(fontSize: 13.5, height: 1.85),
                    decoration: InputDecoration(
                      counterText: '',
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: '今天有什么收获？明天想从哪件小事开始？\n写下后，明天会在「今天」顶图化作昨日回响…',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        height: 1.85,
                        color: context.muted.withValues(alpha: .78),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _saving
                            ? '正在保存…'
                            : _justSaved ||
                                  (!_isDirty && widget.savedNote.isNotEmpty)
                            ? '✦ 已保存 · 次日化作昨日回响'
                            : widget.controller.isCloudMode
                            ? '直接书写 · 自动同步云端'
                            : '直接书写 · 保存在本机',
                        style: TextStyle(
                          fontSize: 11,
                          color: _justSaved ? colors.primary : context.muted,
                          fontWeight: _justSaved ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                    if (_isDirty || _focusNode.hasFocus)
                      FilledButton.tonal(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                        ),
                        child: Text(
                          _saving ? '保存中…' : '保存',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StationeryLinesPainter extends CustomPainter {
  final Color lineColor;
  const _StationeryLinesPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    for (double y = 72; y < size.height - 40; y += 25) {
      canvas.drawLine(Offset(18, y), Offset(size.width - 18, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StationeryLinesPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}
