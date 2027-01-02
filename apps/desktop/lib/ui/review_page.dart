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
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'echo_card_dialog.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

String _reviewCategoryLabel(String category, String fallback) =>
    switch (category) {
      'work' => dtr('工作', 'Work', '仕事', '업무'),
      'study' => dtr('学习', 'Study', '学習', '학습'),
      'life' => dtr('生活', 'Life', '生活', '생활'),
      'entertainment' => dtr('娱乐', 'Leisure', '娯楽', '여가'),
      _ => fallback,
    };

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
              label: Text(
                dtr(
                  '全部顺延到 ${deferToDay.substring(5)}',
                  'Defer all to ${deferToDay.substring(5)}',
                  'すべて ${deferToDay.substring(5)} へ順延',
                  '모두 ${deferToDay.substring(5)}로 순연',
                ),
              ),
            ),
          if (addDay != null)
            TextButton(
              key: const Key('review-add'),
              onPressed: () => widget.onAdd(addDay),
              child: Text(
                dtr(
                  '＋ 安排到 ${addDay.substring(5)}',
                  '＋ Schedule for ${addDay.substring(5)}',
                  '＋ ${addDay.substring(5)} に予定追加',
                  '＋ ${addDay.substring(5)}에 일정 추가',
                ),
              ),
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
                    child: Text(
                      dtr('顺延次日 →', 'Defer →', '翌日へ順延 →', '다음 날로 →'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      widget.controller.state.project(task.projectId)?.title ??
                          dtr('个人待办', 'Personal', '個人タスク', '개인 할 일'),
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
          dtr(
            '按实际完成日期统计。待办和次日计划随当前安排更新，点击任务可编辑。',
            'Counted by actual completion date. Open tasks and next-day plans reflect current schedules; click any task to edit.',
            '実際の完了日ベースで集計されます。未完了と翌日の予定は現在のスケジュールに連動し、クリックして編集できます。',
            '실제 완료일 기준으로 집계됩니다. 미완료 항목과 다음 날 계획은 현재 일정에 맞춰 갱신되며 눌러서 편집할 수 있습니다.',
          ),
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
        _group(
          dtr('当天完成', 'Completed That Day', '当日の完了', '당일 완료'),
          review.completed,
          dtr(
            '当天还没有完成记录。',
            'No completed tasks recorded for this day.',
            'この日の完了記録はまだありません。',
            '이날 완료된 기록이 아직 없습니다.',
          ),
        ),
        _group(
          dtr('仍未完成', 'Still Pending', '未完了のまま', '아직 미완료'),
          review.pending,
          dtr(
            '当天计划中没有待办事项。',
            'No pending tasks scheduled for this day.',
            'この日の予定に未完了タスクはありません。',
            '이날 일정에 남은 할 일이 없습니다.',
          ),
          deferToDay: next,
        ),
        _group(
          dtr('次日计划', 'Next Day’s Plan', '翌日の予定', '다음 날 계획'),
          review.tomorrow,
          dtr(
            '次日还没有安排。',
            'Nothing scheduled for the next day yet.',
            '翌日の予定はまだありません。',
            '다음 날 일정이 아직 없습니다.',
          ),
          addDay: next,
        ),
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
              child: SizedBox(
                width: 1040,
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
                            '$day · ${day == widget.today ? dtr("今天", "Today", "今日", "오늘") : dtr("往日", "Past Day", "過去の日", "지난날")}',
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          JournalTitle(
                            dtr('每日回顾', 'Daily Review', '毎日の振り返り', '일일 회고'),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('review-previous'),
                      tooltip: dtr('前一天', 'Previous day', '前日', '이전 날'),
                      onPressed: day == '0001-01-01'
                          ? null
                          : () => setState(() => selected = shiftDay(day, -1)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton(
                      onPressed: day == widget.today
                          ? null
                          : () => setState(() => selected = null),
                      child: Text(dtr('回到今天', 'Today', '今日へ戻る', '오늘로 이동')),
                    ),
                    IconButton(
                      tooltip: dtr('后一天', 'Next day', '翌日', '다음 날'),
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
                _stat(
                  dtr('实际完成', 'Completed', '完了タスク', '실제 완료'),
                  '${review.completed.length}',
                  dtr('件', 'done', '件', '개'),
                ),
                _stat(
                  dtr('计划中待办', 'Pending', '予定の未完', '남은 할 일'),
                  '${review.pending.length}',
                  dtr('件', 'left', '件', '개'),
                ),
                if (habitSummary.total > 0)
                  _stat(
                    dtr('当天打卡', 'Habits', '習慣チェック', '습관 인증'),
                    '${habitSummary.checked}',
                    dtr(
                      '/ ${habitSummary.total} 项',
                      '/ ${habitSummary.total}',
                      '/ ${habitSummary.total} 件',
                      '/ ${habitSummary.total}개',
                    ),
                  ),
                _stat(
                  controller.isCloudMode
                      ? dtr('累计专注', 'Focus Time', '累計集中', '누적 집중')
                      : dtr('本机专注', 'Local Focus', 'ローカル集中', '이 기기 집중'),
                  ready ? '$minutes' : '—',
                  ready
                      ? dtr(
                          '分钟 · ${records.length} 轮',
                          'min · ${records.length} sessions',
                          '分 · ${records.length} 回',
                          '분 · ${records.length}회',
                        )
                      : '',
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
                const SizedBox(height: 24),
              ],
            ),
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
                      dtr(
                        '念念不忘，必有回响',
                        'Every act leaves an echo',
                        '日々の歩みに、やさしい響きを',
                        '작은 실천마다 따뜻한 울림',
                      ),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dtr(
                        '周 / 月回顾趋势',
                        'Weekly & Monthly Trends',
                        '週・月の振り返りトレンド',
                        '주간 / 월간 회고 추이',
                      ),
                      style: Journal.heading(19),
                    ),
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
                                  badge: dtr(
                                    '近 7 天回响',
                                    '7-Day Echo',
                                    '直近7日間の響き',
                                    '최근 7일 울림',
                                  ),
                                  title: dtr(
                                    '这一周，完成了 ${weekly.totalCompleted} 件实事',
                                    'Completed ${weekly.totalCompleted} tasks over the past 7 days',
                                    'この1週間で ${weekly.totalCompleted} 件を達成しました',
                                    '이번 주, ${weekly.totalCompleted}가지 일을 해냈어요',
                                  ),
                                  subtitle: note.isNotEmpty
                                      ? note
                                      : dtr(
                                          '一步一步记下，逐件完成，时间终会给你回响。',
                                          'Write things down and finish them one by one — time will echo back.',
                                          '一つずつ書き留め、一つずつ仕上げる。時間はきっと応えてくれます。',
                                          '하나씩 적어 두고 차근차근 끝내면 시간이 따뜻한 울림으로 답해 줍니다.',
                                        ),
                                  metrics: [
                                    EchoCardMetric(
                                      dtr('完成任务', 'Completed', '完了タスク', '완료한 할 일'),
                                      dtr(
                                        '${weekly.totalCompleted} 件',
                                        '${weekly.totalCompleted}',
                                        '${weekly.totalCompleted} 件',
                                        '${weekly.totalCompleted}개',
                                      ),
                                    ),
                                    EchoCardMetric(
                                      dtr('推进天数', 'Active Days', '進めた日数', '실천한 날'),
                                      dtr(
                                        '${weekly.activeDays} / 7 天',
                                        '${weekly.activeDays} / 7 days',
                                        '${weekly.activeDays} / 7 日',
                                        '${weekly.activeDays} / 7일',
                                      ),
                                    ),
                                    EchoCardMetric(
                                      dtr('累计专注', 'Focus Time', '累計集中', '누적 집중'),
                                      dtr(
                                        '${weekly.totalFocusMinutes} 分钟',
                                        '${weekly.totalFocusMinutes} min',
                                        '${weekly.totalFocusMinutes} 分',
                                        '${weekly.totalFocusMinutes}분',
                                      ),
                                    ),
                                  ],
                                  footerDate:
                                      '${weekly.days.first.day} ~ $day',
                                  fileStem: 'echotodo-week-$day',
                                )
                              : EchoCardDialog(
                                  badge: dtr(
                                    '月度回响 · ${monthly.month}',
                                    'Monthly Echo · ${monthly.month}',
                                    '月間の響き · ${monthly.month}',
                                    '월간 울림 · ${monthly.month}',
                                  ),
                                  title: dtr(
                                    '本月共完成 ${monthly.totalCompleted} 件事项',
                                    'Completed ${monthly.totalCompleted} tasks this month',
                                    '今月は合計 ${monthly.totalCompleted} 件を達成しました',
                                    '이번 달 총 ${monthly.totalCompleted}가지 일을 완료했어요',
                                  ),
                                  subtitle: note.isNotEmpty
                                      ? note
                                      : dtr(
                                          '把大目标拆成每天能完成的小步骤，就会看见远方。',
                                          'Break big goals into daily steps, and the horizon opens up.',
                                          '大きな目標を毎日の小さな一歩に分ければ、遠くまで歩いていけます。',
                                          '큰 목표를 매일 해낼 수 있는 작은 걸음으로 나누면 먼 곳도 가까워집니다.',
                                        ),
                                  metrics: [
                                    EchoCardMetric(
                                      dtr('本月完成', 'Completed', '今月の完了', '이번 달 완료'),
                                      dtr(
                                        '${monthly.totalCompleted} 件',
                                        '${monthly.totalCompleted}',
                                        '${monthly.totalCompleted} 件',
                                        '${monthly.totalCompleted}개',
                                      ),
                                    ),
                                    EchoCardMetric(
                                      dtr('推进天数', 'Active Days', '進めた日数', '실천한 날'),
                                      dtr(
                                        '${monthly.activeDays} 天',
                                        '${monthly.activeDays} days',
                                        '${monthly.activeDays} 日',
                                        '${monthly.activeDays}일',
                                      ),
                                    ),
                                    EchoCardMetric(
                                      dtr('成果纪念', 'Milestones', 'マイルストーン', '달성 기념'),
                                      dtr(
                                        '${monthly.milestonesCount} 项',
                                        '${monthly.milestonesCount}',
                                        '${monthly.milestonesCount} 件',
                                        '${monthly.milestonesCount}개',
                                      ),
                                    ),
                                    EchoCardMetric(
                                      dtr('累计专注', 'Focus Time', '累計集中', '누적 집중'),
                                      dtr(
                                        '${monthly.totalFocusMinutes} 分钟',
                                        '${monthly.totalFocusMinutes} min',
                                        '${monthly.totalFocusMinutes} 分',
                                        '${monthly.totalFocusMinutes}분',
                                      ),
                                    ),
                                  ],
                                  footerDate: monthly.month,
                                  fileStem: 'echotodo-month-${monthly.month}',
                                ),
                        );
                      },
                      icon: const Icon(Icons.photo_camera_back_outlined, size: 16),
                      label: Text(
                        dtr('生成纪念卡', 'Echo Card', '記念カードを作成', '기념 카드 만들기'),
                      ),
                    ),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'week',
                          label: Text(
                            dtr('近 7 天', 'Last 7 Days', '直近7日間', '최근 7일'),
                          ),
                        ),
                        ButtonSegment(
                          value: 'month',
                          label: Text(
                            dtr(
                              '本月 ${monthly.month}',
                              'Month ${monthly.month}',
                              '今月 ${monthly.month}',
                              '이번 달 ${monthly.month}',
                            ),
                          ),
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
                  Text(
                    dtr(
                      '近 7 天完成：${weekly.totalCompleted} 件',
                      '7-day completed: ${weekly.totalCompleted}',
                      '直近7日間の完了：${weekly.totalCompleted} 件',
                      '최근 7일 완료: ${weekly.totalCompleted}개',
                    ),
                  ),
                  Text(
                    dtr(
                      '有推进的天数：${weekly.activeDays} / 7 天',
                      'Active days: ${weekly.activeDays} / 7',
                      '進めた日数：${weekly.activeDays} / 7 日',
                      '실천한 날: ${weekly.activeDays} / 7일',
                    ),
                  ),
                  Text(
                    dtr(
                      '本机专注：${weekly.totalFocusMinutes} 分钟',
                      'Local focus: ${weekly.totalFocusMinutes} min',
                      'ローカル集中：${weekly.totalFocusMinutes} 分',
                      '이 기기 집중: ${weekly.totalFocusMinutes}분',
                    ),
                  ),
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
                          message: dtr(
                            '${point.day}：完成 ${point.completedCount} 件，专注 ${point.focusMinutes} 分钟',
                            '${point.day}: ${point.completedCount} done, ${point.focusMinutes} min focused',
                            '${point.day}：完了 ${point.completedCount} 件、集中 ${point.focusMinutes} 分',
                            '${point.day}: 완료 ${point.completedCount}개, 집중 ${point.focusMinutes}분',
                          ),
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
                dtr(
                  '点击任意一天可查看当天回顾；不以连续打卡惩罚。',
                  'Click any bar to inspect that day — no streak penalties.',
                  '任意の日をクリックして振り返りを表示できます。連続記録が途切れてもペナルティはありません。',
                  '원하는 날짜를 눌러 회고를 볼 수 있으며 연속 기록이 끊겨도 불이익이 없습니다.',
                ),
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ] else ...[
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  Text(
                    dtr(
                      '本月完成：${monthly.totalCompleted} 件',
                      'Completed this month: ${monthly.totalCompleted}',
                      '今月の完了：${monthly.totalCompleted} 件',
                      '이번 달 완료: ${monthly.totalCompleted}개',
                    ),
                  ),
                  Text(
                    dtr(
                      '推进天数：${monthly.activeDays} 天',
                      'Active days: ${monthly.activeDays}',
                      '進めた日数：${monthly.activeDays} 日',
                      '실천한 날: ${monthly.activeDays}일',
                    ),
                  ),
                  Text(
                    dtr(
                      '达成成果纪念：${monthly.milestonesCount} 项',
                      'Milestones: ${monthly.milestonesCount}',
                      '達成マイルストーン：${monthly.milestonesCount} 件',
                      '달성 기념: ${monthly.milestonesCount}개',
                    ),
                  ),
                  Text(
                    dtr(
                      '本机专注：${monthly.totalFocusMinutes} 分钟',
                      'Local focus: ${monthly.totalFocusMinutes} min',
                      'ローカル集中：${monthly.totalFocusMinutes} 分',
                      '이 기기 집중: ${monthly.totalFocusMinutes}분',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (final stat in monthly.byCategory) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: appLangNotifier.value == AppLang.zh ? 44 : 76,
                        child: Text(
                          _reviewCategoryLabel(stat.category, stat.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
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
                        width: appLangNotifier.value == AppLang.zh ? 46 : 64,
                        child: Text(
                          dtr(
                            '${stat.count} 件',
                            '${stat.count}',
                            '${stat.count} 件',
                            '${stat.count}개',
                          ),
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
              dtr(
                '项目、阶段、习惯与心愿成果',
                'Projects, stages, habits & redeemed wishes',
                'プロジェクト・フェーズ・習慣・ご褒美の記録',
                '프로젝트, 단계, 습관 및 소원 달성 기록',
              ),
              style: TextStyle(fontSize: 12, color: context.muted),
            ),
            const SizedBox(height: 4),
            Text(
              dtr(
                '回响纪念册（${items.length}）',
                'Echo Keepsakes (${items.length})',
                '響きの記念帳（${items.length}）',
                '울림 기념첩 (${items.length})',
              ),
              style: Journal.heading(19),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Text(
                dtr(
                  '念念不忘，必有回响。完成一个跨天总任务、项目，累计打卡达到 7 / 21 / 50 / 100 天，或兑现心愿奖励后，这里会为你留下温暖的成果纪念。',
                  'Finish a multi-day stage or project, reach 7 / 21 / 50 / 100 habit check-ins, or redeem a wish reward to collect warm keepsakes here.',
                  '親タスクやプロジェクトの完了、習慣チェック累計 7 / 21 / 50 / 100 日達成、またはご褒美の引き換えで、ここに温かい記念が残ります。',
                  '여러 날에 걸친 상위 할 일이나 프로젝트를 완료하거나, 습관 인증 누적 7 / 21 / 50 / 100일 달성 또는 소원 보상을 교환하면 이곳에 따뜻한 기념 기록이 남습니다.',
                ),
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
                                            ? dtr(
                                                '项目回响',
                                                'Project Echo',
                                                'プロジェクト',
                                                '프로젝트 울림',
                                              )
                                            : item.kind == 'reward'
                                            ? dtr(
                                                '心愿回响',
                                                'Wish Echo',
                                                'ご褒美',
                                                '소원 울림',
                                              )
                                            : item.kind == 'habit'
                                            ? dtr(
                                                '习惯回响',
                                                'Habit Echo',
                                                '習慣の響き',
                                                '습관 울림',
                                              )
                                            : dtr(
                                                '阶段回响',
                                                'Stage Echo',
                                                'フェーズ',
                                                '단계 울림',
                                              ),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      item.achievedOn.isEmpty
                                          ? dtr('已达成', 'Achieved', '達成済み', '달성됨')
                                          : item.achievedOn,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.muted,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: dtr(
                                        '保存纪念卡 PNG',
                                        'Save Echo Card PNG',
                                        '記念カード PNG を保存',
                                        '기념 카드 PNG 저장',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(2),
                                      icon: const Icon(
                                        Icons.download_outlined,
                                        size: 15,
                                      ),
                                      onPressed: () {
                                        final badge = item.kind == 'project'
                                            ? dtr(
                                                '项目竣工回响',
                                                'Project Completed',
                                                'プロジェクト完遂の響き',
                                                '프로젝트 완수 울림',
                                              )
                                            : item.kind == 'habit'
                                            ? dtr(
                                                '习惯坚持回响',
                                                'Habit Milestone',
                                                '習慣継続の響き',
                                                '습관 실천 울림',
                                              )
                                            : item.kind == 'reward'
                                            ? dtr(
                                                '心愿兑现回响',
                                                'Wish Redeemed',
                                                'ご褒美達成の響き',
                                                '소원 성취 울림',
                                              )
                                            : dtr(
                                                '阶段成果回响',
                                                'Stage Milestone',
                                                'フェーズ達成の響き',
                                                '단계 달성 울림',
                                              );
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
                                                dtr(
                                                  '每一件认真完成的事，都是写给未来的回响。',
                                                  'Every task finished with care is an echo written to the future.',
                                                  '丁寧に取り組んだ一つひとつが、未来へのやさしい響きになります。',
                                                  '정성껏 끝낸 모든 일은 미래에 보내는 따뜻한 울림이 됩니다.',
                                                ),
                                            metrics: [
                                              if (item.kind == 'habit')
                                                EchoCardMetric(
                                                  dtr('累计坚持', 'Total Days', '累計継続', '누적 실천'),
                                                  dtr(
                                                    '${item.completedCount} 天',
                                                    '${item.completedCount} days',
                                                    '${item.completedCount} 日',
                                                    '${item.completedCount}일',
                                                  ),
                                                )
                                              else if (item.kind == 'reward')
                                                EchoCardMetric(
                                                  dtr('达成目标', 'Goal', '達成目標', '달성 목표'),
                                                  item.projectTitle ??
                                                      dtr(
                                                        '心愿达成',
                                                        'Wish Unlocked',
                                                        'ご褒美達成',
                                                        '소원 달성',
                                                      ),
                                                )
                                              else
                                                EchoCardMetric(
                                                  dtr('完成事项', 'Tasks Done', '完了項目', '완료 항목'),
                                                  dtr(
                                                    '${item.completedCount} 件',
                                                    '${item.completedCount}',
                                                    '${item.completedCount} 件',
                                                    '${item.completedCount}개',
                                                  ),
                                                ),
                                              if (item.spanDays != null)
                                                EchoCardMetric(
                                                  dtr('跨越天数', 'Span', '期間', '소요 기간'),
                                                  dtr(
                                                    '${item.spanDays} 天',
                                                    '${item.spanDays} days',
                                                    '${item.spanDays} 日',
                                                    '${item.spanDays}일',
                                                  ),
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
                                      ? '${item.projectTitle != null ? dtr('来自「${item.projectTitle}」', 'From “${item.projectTitle}”', '「${item.projectTitle}」より', '「${item.projectTitle}」에서') : dtr('心愿已兑现', 'Wish redeemed', '引き換え済み', '소원 교환됨')}'
                                        '${item.note != null ? ' · ${item.note}' : ''}'
                                      : item.kind == 'habit'
                                      ? '${dtr('累计打卡 ${item.completedCount} 天', '${item.completedCount} days checked in', '累計チェック ${item.completedCount} 日', '누적 인증 ${item.completedCount}일')}'
                                        '${item.spanDays != null ? dtr(' · 跨越 ${item.spanDays} 天', ' · across ${item.spanDays} days', ' · ${item.spanDays} 日間', ' · ${item.spanDays}일 동안') : ''}'
                                      : '${dtr('完成 ${item.completedCount} 件事项', '${item.completedCount} tasks completed', '${item.completedCount} 件完了', '${item.completedCount}개 완료')}'
                                        '${item.spanDays != null ? dtr(' · 历时 ${item.spanDays} 天', ' · over ${item.spanDays} days', ' · 所要 ${item.spanDays} 日', ' · ${item.spanDays}일 소요') : ''}'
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
                      child: Text(
                        dtr(
                          '留给明天的一句话',
                          'A Note for Tomorrow',
                          '明日へのひとこと',
                          '내일에게 남기는 한마디',
                        ),
                        style: Journal.heading(16.5),
                      ),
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
                      hintText: dtr(
                        '今天有什么收获？明天想从哪件小事开始？\n写下后，明天会在「今天」顶图化作昨日回响…',
                        'What went well today? Which small thing will start tomorrow?\nTomorrow it appears on the Today banner as Yesterday’s Echo…',
                        '今日の収穫や、明日始めたい小さなことは何ですか？\n書き留めると、明日「今日」のヘッダーに昨日の響きとして届きます…',
                        '오늘 어떤 수확이 있었나요? 내일은 어떤 작은 일부터 시작할까요?\n적어 두면 내일 「오늘」 상단 배너에 어제의 울림으로 나타납니다…',
                      ),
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
                            ? dtr('正在保存…', 'Saving…', '保存中…', '저장 중…')
                            : _justSaved ||
                                  (!_isDirty && widget.savedNote.isNotEmpty)
                            ? dtr(
                                '✦ 已保存 · 次日化作昨日回响',
                                '✦ Saved · Appears tomorrow as Yesterday’s Echo',
                                '✦ 保存済み・翌日の「昨日の響き」になります',
                                '✦ 저장됨 · 내일 어제의 울림으로 표시됩니다',
                              )
                            : widget.controller.isCloudMode
                            ? dtr(
                                '直接书写 · 自动同步云端',
                                'Write directly · Auto-syncs to cloud',
                                'そのまま入力・クラウド自動同期',
                                '바로 작성 · 클라우드 자동 동기화',
                              )
                            : dtr(
                                '直接书写 · 保存在本机',
                                'Write directly · Saved locally',
                                'そのまま入力・ローカルに保存',
                                '바로 작성 · 이 기기에 저장',
                              ),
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
                          _saving
                              ? dtr('保存中…', 'Saving…', '保存中…', '저장 중…')
                              : dtr('保存', 'Save', '保存', '저장'),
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
