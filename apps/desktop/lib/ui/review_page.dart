import 'package:flutter/material.dart';
import '../domain/echoes.dart';
import '../domain/focus.dart';
import '../domain/habits.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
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

  Widget _note(String note) => Material(
    color: context.palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: Journal.corners,
      side: BorderSide(color: context.palette.outlineVariant),
    ),
    child: InkWell(
      key: const Key('edit-review-note'),
      onTap: () => showJournalDialog<void>(
        context: context,
        barrierDismissible: false,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _ReviewEditor(controller: widget.controller, day: day),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('留给明天的一句话', style: Journal.heading(17))),
                const Icon(Icons.edit_outlined, size: 17),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              note.isEmpty ? '今天有什么收获？明天从哪里开始？' : note,
              style: TextStyle(
                color: note.isEmpty ? context.muted : context.palette.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.controller.isCloudMode
                  ? '点击编辑 · 自动同步到当前云端账号'
                  : '点击编辑 · 保存在本机',
              style: TextStyle(color: context.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _group(
    String title,
    List<TodoTask> tasks,
    String empty, {
    String? addDay,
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
        _group('仍未完成', review.pending, '当天计划中没有待办事项。'),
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

class _ReviewEditor extends StatefulWidget {
  final WorkspaceController controller;
  final String day;
  const _ReviewEditor({required this.controller, required this.day});
  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  late final text = TextEditingController(
    text: widget.controller.state.reviewNotes[widget.day],
  );
  bool busy = false;
  String? error;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    final value = text.text.trim();
    final saved = await widget.controller.mutate((state) {
      final notes = {...state.reviewNotes};
      if (value.isEmpty) {
        notes.remove(widget.day);
      } else {
        notes[widget.day] = value;
      }
      return state.copyWith(reviewNotes: notes);
    });
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        busy = false;
        error = widget.controller.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 470),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('留给明天的一句话', style: Journal.heading(22)),
              Text(
                '${widget.day} · 仅保存在本机',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('review-note'),
                controller: text,
                autofocus: true,
                enabled: !busy,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(hintText: '今天有什么收获？明天从哪里开始？'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: busy ? null : _save,
                    child: Text(busy ? '保存中…' : '保存'),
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
