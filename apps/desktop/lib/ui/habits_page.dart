import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/habits.dart';
import '../domain/hall.dart';
import '../domain/models.dart';
import '../domain/rewards.dart';
import '../i18n/app_locale.dart';
import '../state/hall_controller.dart';
import '../state/workspace_controller.dart';
import 'habit_hall_panel.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'rewards_widgets.dart';

Color habitAccentColor(String colorKey, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (colorKey) {
    'amber' => dark ? const Color(0xffe3b566) : const Color(0xffb57f24),
    'terracotta' => dark ? const Color(0xffe08d76) : const Color(0xffb85d44),
    'sage' => dark ? const Color(0xff87bb9c) : const Color(0xff4d7c60),
    'lavender' => dark ? const Color(0xffb09ed6) : const Color(0xff75619c),
    _ => dark ? const Color(0xff7cb6dc) : const Color(0xff3c6e91),
  };
}

String localizedHabitColorLabel(String key) => switch (key) {
  'ocean' => dtr('海盐蓝', 'Ocean Blue', 'シーソルトブルー', '오션 블루'),
  'amber' => dtr('暖琥珀', 'Warm Amber', 'ウォームアンバー', '웜 앰버'),
  'terracotta' => dtr('陶土橘', 'Terracotta', 'テラコッタ', '테라코타'),
  'sage' => dtr('鼠尾草绿', 'Sage Green', 'セージグリーン', '세이지 그린'),
  'lavender' => dtr('丁香紫', 'Lavender', 'ライラック', '라벤더'),
  _ => habitColorLabels[key] ?? key,
};

String localizedHabitFrequencyLabel(String key) => switch (key) {
  'daily' => dtr('每天', 'Daily', '毎日', '매일'),
  'weekdays' => dtr('工作日', 'Weekdays', '平日', '평일'),
  'weekly' => dtr('每周自选', 'Custom weekly', '毎週カスタム', '매주 자율'),
  _ => habitFrequencyLabels[key] ?? key,
};

String localizedHabitStatusLabel(String key) => switch (key) {
  'active' => dtr('进行中', 'Active', '進行中', '진행 중'),
  'paused' => dtr('暂歇', 'Paused', '休止中', '일시 중지'),
  'archived' => dtr('已归档', 'Archived', 'アーカイブ', '보관됨'),
  _ => habitStatusLabels[key] ?? key,
};

String localizedHabitFrequencyCaption(TodoHabit habit) =>
    switch (habit.frequency) {
      'daily' => dtr('每天', 'Daily', '毎日', '매일'),
      'weekdays' => dtr('工作日', 'Weekdays', '平日', '평일'),
      'weekly' => dtr(
        '每周 ${habit.weeklyTarget} 天',
        '${habit.weeklyTarget} days/wk',
        '週 ${habit.weeklyTarget} 日',
        '주 ${habit.weeklyTarget}일',
      ),
      _ => dtr('每天', 'Daily', '毎日', '매일'),
    };

String localizedHallCategoryLabel(String key) => switch (key) {
  'morning' => dtr('早起', 'Morning', '早起き', '아침 기상'),
  'study' => dtr('学习', 'Study', '学習', '학습'),
  'fitness' => dtr('运动', 'Fitness', '運動', '운동'),
  'reading' => dtr('阅读', 'Reading', '読書', '독서'),
  'life' => dtr('生活', 'Life', '暮らし', '생활'),
  'other' => dtr('其他', 'Other', 'その他', '기타'),
  _ => hallCategoryLabels[key] ?? dtr('其他', 'Other', 'その他', '기타'),
};

String localizedHallCapacityText(int memberCount, int maxMembers) =>
    maxMembers <= 0
    ? dtr(
        '$memberCount 人参与',
        '$memberCount joined',
        '$memberCount 人参加',
        '$memberCount명 참여',
      )
    : dtr(
        '$memberCount / $maxMembers 人',
        '$memberCount / $maxMembers members',
        '$memberCount / $maxMembers 人',
        '$memberCount / $maxMembers명',
      );

String localizedHallDisplayName(String nickname, String username) {
  final nick = nickname.trim();
  if (nick.isNotEmpty) return nick;
  final user = username.trim();
  return user.isNotEmpty ? '@$user' : dtr('伙伴', 'Partner', '仲間', '동료');
}

String _nextMilestoneHint(int totalDays) {
  for (final threshold in habitMilestoneThresholds) {
    if (totalDays < threshold) {
      return dtr(
        '距 $threshold 天回响还差 ${threshold - totalDays} 天',
        '${threshold - totalDays}d to $threshold-day echo',
        '$threshold 日エコーまであと ${threshold - totalDays} 日',
        '$threshold일 메아리까지 ${threshold - totalDays}일 남음',
      );
    }
  }
  return dtr('已点亮百日回响', '100-day echo lit', '100日エコー達成', '100일 메아리 달성');
}

/// Lightweight one-tap check-in pill strip rendered on the Today page when at
/// least one active habit exists.
class TodayHabitsStrip extends StatelessWidget {
  final List<TodoHabit> habits;
  final HallController? hall;
  final String day;
  final bool enabled;
  final ValueChanged<TodoHabit> onCheckIn;
  final VoidCallback onManage;

  const TodayHabitsStrip({
    super.key,
    required this.habits,
    this.hall,
    required this.day,
    required this.enabled,
    required this.onCheckIn,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final hallCtrl = hall;
    if (hallCtrl == null) {
      return _buildStrip(context, const []);
    }
    return ListenableBuilder(
      listenable: hallCtrl,
      builder: (context, _) => _buildStrip(context, hallCtrl.myItems),
    );
  }

  Widget _buildStrip(BuildContext context, List<PublicHabitSummary> hallItems) {
    final active = habits.where((h) => h.status == 'active').toList();
    final total = active.length + hallItems.length;
    if (total == 0) return const SizedBox.shrink();

    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final checkedCount =
        active.where((h) => isHabitCheckedOn(h, day)).length +
        hallItems.where((h) => h.checkedInToday).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Paper(
        key: const Key('today-habits-strip'),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.task_alt_rounded, size: 16, color: colors.primary),
                const SizedBox(width: 7),
                Text(
                  dtr('今日打卡', 'Today’s Habits', '今日の習慣', '오늘의 습관'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$checkedCount / $total',
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                const Spacer(),
                TextButton(
                  key: const Key('today-habits-manage'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  onPressed: onManage,
                  child: Text(
                    dtr('管理与大厅 →', 'Manage & Hall →', '管理・ホール →', '관리 및 홀 →'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final habit in active)
                  _TodayHabitPill(
                    habit: habit,
                    checked: isHabitCheckedOn(habit, day),
                    enabled: enabled,
                    dark: dark,
                    onTap: () => onCheckIn(habit),
                  ),
                for (final item in hallItems)
                  _TodayHallPill(
                    item: item,
                    enabled: enabled && !(hall?.busy ?? false),
                    dark: dark,
                    onTap: () => unawaited(hall?.checkIn(item.id, day)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayHallPill extends StatelessWidget {
  final PublicHabitSummary item;
  final bool enabled;
  final bool dark;
  final VoidCallback onTap;

  const _TodayHallPill({
    required this.item,
    required this.enabled,
    required this.dark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final accent = habitAccentColor(item.color, colors.brightness);
    final checked = item.checkedInToday;
    final pill = AnimatedContainer(
      duration: context.motion,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: checked
            ? accent.withValues(alpha: dark ? .24 : .14)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: checked
              ? accent.withValues(alpha: .55)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            checked
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: checked ? accent : accent.withValues(alpha: .72),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: checked ? FontWeight.w600 : FontWeight.w500,
                color: checked ? accent : colors.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? .22 : .12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              dtr('大厅', 'Hall', 'ホール', '홀'),
              style: TextStyle(fontSize: 10, color: accent),
            ),
          ),
        ],
      ),
    );
    return Tooltip(
      message: checked
          ? dtr(
              '公开大厅 · 今日 ${item.checkedInTodayCount} 人点亮',
              'Habit Hall · ${item.checkedInTodayCount} lit today',
              'ハビットホール · 今日 ${item.checkedInTodayCount} 人が達成',
              '습관 홀 · 오늘 ${item.checkedInTodayCount}명 달성',
            )
          : dtr(
              '公开大厅 · 点击一键打卡',
              'Habit Hall · Click to check in',
              'ハビットホール · クリックして記録',
              '습관 홀 · 클릭하여 체크인',
            ),
      child: checked
          ? KeyedSubtree(key: Key('today-hall-${item.id}'), child: pill)
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: Key('today-hall-${item.id}'),
                borderRadius: BorderRadius.circular(999),
                onTap: enabled ? onTap : null,
                child: pill,
              ),
            ),
    );
  }
}

class _TodayHabitPill extends StatelessWidget {
  final TodoHabit habit;
  final bool checked;
  final bool enabled;
  final bool dark;
  final VoidCallback onTap;

  const _TodayHabitPill({
    required this.habit,
    required this.checked,
    required this.enabled,
    required this.dark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final accent = habitAccentColor(habit.color, colors.brightness);
    final pill = AnimatedContainer(
      duration: context.motion,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: checked
            ? accent.withValues(alpha: dark ? .24 : .14)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: checked
              ? accent.withValues(alpha: .55)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            checked
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: checked ? accent : accent.withValues(alpha: .72),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              habit.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: checked ? FontWeight.w600 : FontWeight.w500,
                color: checked ? accent : colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
    return Tooltip(
      message: checked
          ? dtr('今日已打卡', 'Checked in today', '今日達成済み', '오늘 체크인 완료')
          : dtr('点击一键打卡', 'Click to check in', 'クリックして記録', '클릭하여 체크인'),
      child: checked
          ? KeyedSubtree(key: Key('today-habit-${habit.id}'), child: pill)
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: Key('today-habit-${habit.id}'),
                borderRadius: BorderRadius.circular(999),
                onTap: enabled ? onTap : null,
                child: pill,
              ),
            ),
    );
  }
}

class HabitsPage extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final double sideInset;
  final void Function([TodoHabit? habit, bool initialPublic]) onOpenEditor;
  final void Function({TodoReward? reward, String? targetKind, String? targetId})
  onOpenReward;
  final ValueChanged<TodoReward> onRedeemReward;
  final VoidCallback? onOpenAccount;

  const HabitsPage({
    super.key,
    required this.controller,
    required this.today,
    this.sideInset = 28,
    required this.onOpenEditor,
    required this.onOpenReward,
    required this.onRedeemReward,
    this.onOpenAccount,
  });

  @override
  State<HabitsPage> createState() => _HabitsPageState();
}

class _HabitsPageState extends State<HabitsPage> {
  String _section = 'habits';
  String _filter = 'active';

  @override
  void initState() {
    super.initState();
    if (widget.controller.isLoggedIn) {
      unawaited(widget.controller.hall.refreshMine(widget.today));
    }
  }

  bool get _busy =>
      widget.controller.saving ||
      widget.controller.loading ||
      widget.controller.closing ||
      !widget.controller.ready;

  Future<void> _checkInToday(TodoHabit habit) async {
    if (_busy || isHabitCheckedOn(habit, widget.today)) return;
    await widget.controller.mutate(
      (state) => HabitRules.checkIn(
        state,
        habit.id,
        widget.today,
        today: widget.today,
      ),
    );
  }

  Future<void> _setStatus(TodoHabit habit, String status) async {
    if (_busy) return;
    await widget.controller.mutate(
      (state) => HabitRules.upsertHabit(state, habit.copyWith(status: status)),
    );
  }

  Future<void> _deleteHabit(TodoHabit habit) async {
    if (_busy) return;
    final confirmed = await showJournalDialog<bool>(
      context: context,
      reduceMotion: widget.controller.state.settings.reduceMotion,
      builder: (dialogContext) => NoteDialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dtr('删除这条习惯？', 'Delete this habit?', 'この習慣を削除しますか？', '이 습관을 삭제할까요?'),
                  style: Journal.heading(20),
                ),
                const SizedBox(height: 10),
                Text(
                  dtr(
                    '「${habit.title}」及其 ${habit.checkins.length} 天打卡记录会被删除；如果只是暂时休息，也可以先设为“暂歇”。',
                    '“${habit.title}” and its ${habit.checkins.length} check-in days will be deleted. If you only need a break, consider setting it to Paused.',
                    '「${habit.title}」と ${habit.checkins.length} 日分の記録が削除されます。少し休むだけなら「休止中」に設定することもできます。',
                    '「${habit.title}」 및 ${habit.checkins.length}일간의 체크인 기록이 삭제됩니다. 잠시 쉬어가려면 "일시 중지"로 설정해 보세요.',
                  ),
                  style: TextStyle(color: context.muted, height: 1.5),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(dtr('删除', 'Delete', '削除', '삭제')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) {
      await widget.controller.mutate(
        (state) => HabitRules.deleteHabit(state, habit.id),
      );
    }
  }

  Future<void> _deleteReward(TodoReward reward) async {
    if (_busy) return;
    await widget.controller.mutate(
      (state) => RewardRules.deleteReward(state, reward.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final colors = context.palette;
    final active = state.habits.where((h) => h.status == 'active').toList();
    final inactive = state.habits.where((h) => h.status != 'active').toList();
    final visible = _filter == 'active' ? active : inactive;
    final summary = dailyHabitSummary(state, widget.today);
    final hallItems = widget.controller.hall.myItems;
    final hallCheckedToday = hallItems.where((h) => h.checkedInToday).length;
    final hallTotalDays = hallItems.fold<int>(
      0,
      (sum, h) => sum + h.myTotalDays,
    );
    final totalCheckins =
        state.habits.fold<int>(0, (sum, h) => sum + h.checkins.length) +
        hallTotalDays;
    final monthCheckins = state.habits.fold<int>(
      0,
      (sum, h) => sum + habitMonthCount(h, widget.today),
    );
    final unlockedCount = unlockedRewardsCount(state);
    final redeemedCount = state.rewards
        .where((r) => r.status == 'redeemed')
        .length;
    final recentDays = recentCheckinDays(widget.today, count: 14);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            widget.sideInset,
            0,
            widget.sideInset,
            16,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: Journal.corners,
                  ),
                  child: Row(
                    children: [
                      _stat(
                        context,
                        dtr('今日已打卡', 'Checked Today', '今日の達成', '오늘 달성'),
                        '${summary.checked + hallCheckedToday}',
                        dtr(
                          '/ ${summary.total + hallItems.length} 项',
                          '/ ${summary.total + hallItems.length}',
                          '/ ${summary.total + hallItems.length} 件',
                          '/ ${summary.total + hallItems.length}개',
                        ),
                      ),
                      _stat(
                        context,
                        dtr('本月回响', 'This Month', '今月のエコー', '이번 달 메아리'),
                        '$monthCheckins',
                        dtr('次', 'check-ins', '回', '회'),
                      ),
                      _stat(
                        context,
                        dtr('累计打卡', 'Total Check-ins', '累計達成', '누적 체크인'),
                        '$totalCheckins',
                        dtr('天次', 'total', '日回', '일회'),
                      ),
                      if (state.rewards.isNotEmpty)
                        _stat(
                          context,
                          unlockedCount > 0
                              ? dtr(
                                  '待兑现奖励',
                                  'Ready to Redeem',
                                  '交換可能なご褒美',
                                  '교환 가능 보상',
                                )
                              : dtr(
                                  '已兑现心愿',
                                  'Redeemed Wishes',
                                  '交換済みのご褒美',
                                  '실현한 소원',
                                ),
                          unlockedCount > 0 ? '$unlockedCount' : '$redeemedCount',
                          dtr('份', 'wishes', '件', '개'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ViewSwitch(
                          key: const Key('habits-section-switch'),
                          options: {
                            'habits': dtr('日常习惯', 'Daily Habits', '日常の習慣', '일상 습관'),
                            'hall': widget.controller.hall.myItems.isNotEmpty
                                ? dtr(
                                    '打卡大厅 (${widget.controller.hall.myItems.length})',
                                    'Habit Hall (${widget.controller.hall.myItems.length})',
                                    'ハビットホール (${widget.controller.hall.myItems.length})',
                                    '습관 홀 (${widget.controller.hall.myItems.length})',
                                  )
                                : dtr('打卡大厅', 'Habit Hall', 'ハビットホール', '습관 홀'),
                            'rewards': unlockedCount > 0
                                ? dtr(
                                    '心愿奖励 · $unlockedCount 待兑现',
                                    'Wish Rewards · $unlockedCount ready',
                                    'ご褒美 · $unlockedCount 件達成',
                                    '소원 보상 · $unlockedCount개 대기',
                                  )
                                : dtr(
                                    '心愿奖励 (${state.rewards.length})',
                                    'Wish Rewards (${state.rewards.length})',
                                    'ご褒美 (${state.rewards.length})',
                                    '소원 보상 (${state.rewards.length})',
                                  ),
                          },
                          value: _section,
                          enabled: !_busy,
                          onChanged: (v) => setState(() => _section = v),
                        ),
                        if (_section == 'habits')
                          ViewSwitch(
                            options: {
                              'active': dtr(
                                '进行中 (${active.length})',
                                'Active (${active.length})',
                                '進行中 (${active.length})',
                                '진행 중 (${active.length})',
                              ),
                              'inactive': dtr(
                                '暂歇与归档 (${inactive.length})',
                                'Paused & Archived (${inactive.length})',
                                '休止・アーカイブ (${inactive.length})',
                                '일시 중지 및 보관 (${inactive.length})',
                              ),
                            },
                            value: _filter,
                            enabled: !_busy,
                            onChanged: (v) => setState(() => _filter = v),
                          ),
                      ],
                    ),
                    if (_section == 'rewards')
                      OutlinedButton.icon(
                        key: const Key('rewards-add-btn'),
                        onPressed:
                            _busy ||
                                (state.habits.isEmpty && state.projects.isEmpty)
                            ? null
                            : () => widget.onOpenReward(),
                        icon: const Icon(Icons.card_giftcard_rounded, size: 16),
                        label: Text(
                          dtr('设定心愿奖励', 'Add Wish Reward', 'ご褒美を設定', '소원 보상 설정'),
                        ),
                      )
                    else if (_section == 'habits')
                      Text(
                        dtr(
                          '不惩罚中断，只记录每次点亮；仅支持当天打卡，打卡后不可取消。',
                          'No streak penalties—every check-in counts. Same-day check-in only; cannot be undone.',
                          '途切れてもペナルティなし、灯した日だけを記録。当日のみ記録可能（取消不可）。',
                          '중단해도 페널티 없이 매번의 달성을 기록합니다. 당일 체크인만 가능하며 취소할 수 없습니다.',
                        ),
                        style: TextStyle(fontSize: 12, color: context.muted),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_section == 'hall')
                  HabitHallPanel(
                    controller: widget.controller,
                    today: widget.today,
                    onPublishPublic: () => widget.onOpenEditor(null, true),
                    onOpenAccount: widget.onOpenAccount ?? () {},
                  )
                else if (_section == 'rewards')
                  RewardsTabBody(
                    controller: widget.controller,
                    busy: _busy,
                    onAddReward: () => widget.onOpenReward(),
                    onEditReward: (r) => widget.onOpenReward(reward: r),
                    onRedeemReward: widget.onRedeemReward,
                    onDeleteReward: _deleteReward,
                  )
                else ...[
                  ListenableBuilder(
                    listenable: widget.controller.hall,
                    builder: (context, _) {
                      final joined = widget.controller.hall.myItems;
                      if (joined.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  dtr(
                                    '我加入的大厅打卡 (${joined.length})',
                                    'Joined Hall Habits (${joined.length})',
                                    '参加中のホール習慣 (${joined.length})',
                                    '참여 중인 홀 습관 (${joined.length})',
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: context.muted,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _section = 'hall'),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    dtr(
                                      '去大厅逛逛 →',
                                      'Explore Hall →',
                                      'ホールを見る →',
                                      '홀 둘러보기 →',
                                    ),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final item in joined)
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 340,
                                    ),
                                    child: Paper(
                                      shadow: false,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: habitAccentColor(
                                                item.color,
                                                colors.brightness,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 9),
                                          Flexible(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  item.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  dtr(
                                                    '今日 ${item.checkedInTodayCount}/${item.memberCount} 人点亮 · 坚持 ${item.myTotalDays} 天',
                                                    '${item.checkedInTodayCount}/${item.memberCount} lit today · ${item.myTotalDays}d total',
                                                    '今日 ${item.checkedInTodayCount}/${item.memberCount} 人達成 · 累計 ${item.myTotalDays} 日',
                                                    '오늘 ${item.checkedInTodayCount}/${item.memberCount}명 달성 · ${item.myTotalDays}일째',
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: context.muted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          if (item.checkedInToday)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: habitAccentColor(
                                                  item.color,
                                                  colors.brightness,
                                                ).withValues(alpha: .14),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                dtr(
                                                  '✓ 已打卡',
                                                  '✓ Checked',
                                                  '✓ 達成済み',
                                                  '✓ 완료',
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: habitAccentColor(
                                                    item.color,
                                                    colors.brightness,
                                                  ),
                                                ),
                                              ),
                                            )
                                          else
                                            OutlinedButton(
                                              onPressed:
                                                  widget.controller.hall.busy
                                                  ? null
                                                  : () => unawaited(
                                                      widget.controller.hall
                                                          .checkIn(
                                                            item.id,
                                                            widget.today,
                                                          ),
                                                    ),
                                              style: OutlinedButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 11,
                                                      vertical: 4,
                                                    ),
                                              ),
                                              child: Text(
                                                dtr(
                                                  '一键打卡',
                                                  'Check in',
                                                  '記録する',
                                                  '체크인',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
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
                    },
                  ),
                  if (visible.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: hallItems.isNotEmpty ? 20 : 34,
                      ),
                      child: Column(
                        children: [
                          AnimatedSproutLogo(
                            size: hallItems.isNotEmpty ? 76 : 96,
                            reduceMotion: state.settings.reduceMotion,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _filter == 'active'
                                ? (hallItems.isNotEmpty
                                      ? dtr(
                                          '还没有个人日常习惯',
                                          'No personal habits yet',
                                          '個人の習慣はまだありません',
                                          '아직 개인 일상 습관이 없습니다',
                                        )
                                      : dtr(
                                          '还没有进行中的习惯',
                                          'No active habits yet',
                                          '進行中の習慣はまだありません',
                                          '아직 진행 중인 습관이 없습니다',
                                        ))
                                : dtr(
                                    '还没有暂歇或归档的习惯',
                                    'No paused or archived habits',
                                    '休止中・アーカイブの習慣はありません',
                                    '일시 중지되거나 보관된 습관이 없습니다',
                                  ),
                            style: Journal.heading(18),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          _filter == 'active'
                              ? dtr(
                                  '建一件想坚持的小事，每天轻轻点一下，让念念不忘留下回响。',
                                  'Start a small daily ritual—tap once each day and let your persistence leave an echo.',
                                  '続けたい小さな習慣をひとつ作って、毎日そっと灯しましょう。',
                                  '꾸준히 하고 싶은 작은 일을 만들고 매일 가볍게 기록해 메아리를 남겨 보세요.',
                                )
                              : dtr(
                                  '需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。',
                                  'When you need to slow down, pause a habit—all past check-ins remain safe.',
                                  '少しペースを落としたい時は休止中に設定できます。これまでの記録はそのまま残ります。',
                                  '속도를 늦추고 싶을 때는 습관을 일시 중지로 설정하세요. 기존 기록은 그대로 보존됩니다.',
                                ),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: context.muted),
                        ),
                        if (_filter == 'active') ...[
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            key: const Key('habits-empty-add'),
                            onPressed: _busy
                                ? null
                                : () => widget.onOpenEditor(null),
                            icon: const Icon(Icons.add, size: 16),
                            label: Text(
                              dtr('新建习惯', 'New Habit', '新しい習慣', '새 습관'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final habit in visible) ...[
                        _HabitCard(
                          state: state,
                          habit: habit,
                          today: widget.today,
                          recentDays: recentDays,
                          busy: _busy,
                          onCheckInToday: () => _checkInToday(habit),
                          onEdit: () => widget.onOpenEditor(habit),
                          onAddReward: () => widget.onOpenReward(
                            targetKind: 'habit',
                            targetId: habit.id,
                          ),
                          onEditReward: (r) => widget.onOpenReward(reward: r),
                          onRedeemReward: widget.onRedeemReward,
                          onStatusChange: (status) => _setStatus(habit, status),
                          onDelete: () => _deleteHabit(habit),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    String unit,
  ) => Expanded(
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
}

class _HabitCard extends StatelessWidget {
  final Workspace state;
  final TodoHabit habit;
  final String today;
  final List<String> recentDays;
  final bool busy;
  final VoidCallback onCheckInToday;
  final VoidCallback onEdit;
  final VoidCallback onAddReward;
  final ValueChanged<TodoReward> onEditReward;
  final ValueChanged<TodoReward> onRedeemReward;
  final ValueChanged<String> onStatusChange;
  final VoidCallback onDelete;

  const _HabitCard({
    required this.state,
    required this.habit,
    required this.today,
    required this.recentDays,
    required this.busy,
    required this.onCheckInToday,
    required this.onEdit,
    required this.onAddReward,
    required this.onEditReward,
    required this.onRedeemReward,
    required this.onStatusChange,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final accent = habitAccentColor(habit.color, colors.brightness);
    final checkedToday = isHabitCheckedOn(habit, today);
    final weekCount = habitWeekCount(habit, today);
    final weekGoal = habitWeekGoal(habit);
    final monthCount = habitMonthCount(habit, today);
    final totalDays = habit.checkins.length;

    return Paper(
      key: Key('habit-card-${habit.id}'),
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(habit.title, style: Journal.heading(18)),
                        _tag(
                          context,
                          localizedHabitFrequencyCaption(habit),
                          accent.withValues(alpha: dark ? .22 : .12),
                          accent,
                        ),
                        if (habit.status != 'active')
                          _tag(
                            context,
                            localizedHabitStatusLabel(habit.status),
                            colors.surfaceContainerHighest,
                            context.muted,
                          ),
                      ],
                    ),
                    if (habit.note.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        habit.note,
                        style: TextStyle(fontSize: 13, color: context.muted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (habit.status == 'active')
                checkedToday
                    ? Container(
                        key: Key('habit-checkin-${habit.id}'),
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: dark ? .28 : .15),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withValues(alpha: .5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_rounded, size: 17, color: accent),
                            const SizedBox(width: 6),
                            Text(
                              dtr(
                                '今日已打卡',
                                'Checked Today',
                                '今日達成済み',
                                '오늘 체크인 완료',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      )
                    : FilledButton.icon(
                        key: Key('habit-checkin-${habit.id}'),
                        onPressed: busy ? null : onCheckInToday,
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor:
                              dark ? const Color(0xff141c27) : Colors.white,
                          minimumSize: const Size(106, 38),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        icon: const Icon(Icons.touch_app_outlined, size: 17),
                        label: Text(
                          dtr('一键打卡', 'Check in', '記録する', '체크인'),
                        ),
                      ),
              const SizedBox(width: 4),
              Builder(
                builder: (btnCtx) => IconButton(
                  key: Key('habit-menu-${habit.id}'),
                  tooltip: dtr('更多操作', 'More actions', 'その他の操作', '더보기'),
                  onPressed: busy
                      ? null
                      : () async {
                          final box = btnCtx.findRenderObject() as RenderBox?;
                          final overlay =
                              Navigator.of(
                                    btnCtx,
                                  ).overlay?.context.findRenderObject()
                                  as RenderBox?;
                          if (box == null || overlay == null) return;
                          final topLeft = box.localToGlobal(
                            Offset.zero,
                            ancestor: overlay,
                          );
                          final action = await showJournalMenu<String>(
                            context: btnCtx,
                            anchorRect: topLeft & box.size,
                            width: 148,
                            entries: [
                              JournalMenuEntry.item(
                                value: 'edit',
                                icon: Icons.edit_outlined,
                                label: dtr(
                                  '编辑习惯',
                                  'Edit habit',
                                  '習慣を編集',
                                  '습관 편집',
                                ),
                              ),
                              JournalMenuEntry.item(
                                value: 'reward',
                                icon: Icons.card_giftcard_outlined,
                                label: dtr(
                                  '设定阶段奖励',
                                  'Add milestone reward',
                                  'ご褒美を設定',
                                  '단계 보상 설정',
                                ),
                              ),
                              if (habit.status == 'active')
                                JournalMenuEntry.item(
                                  value: 'pause',
                                  icon: Icons.pause_circle_outline,
                                  label: dtr('暂歇', 'Pause', '休止する', '일시 중지'),
                                )
                              else
                                JournalMenuEntry.item(
                                  value: 'resume',
                                  icon: Icons.play_circle_outline,
                                  label: dtr(
                                    '恢复进行',
                                    'Resume',
                                    '再開する',
                                    '다시 시작',
                                  ),
                                ),
                              if (habit.status != 'archived')
                                JournalMenuEntry.item(
                                  value: 'archive',
                                  icon: Icons.inventory_2_outlined,
                                  label: dtr('归档', 'Archive', 'アーカイブ', '보관'),
                                ),
                              const JournalMenuEntry.divider(),
                              JournalMenuEntry.item(
                                value: 'delete',
                                icon: Icons.delete_outline,
                                label: dtr('删除', 'Delete', '削除', '삭제'),
                              ),
                            ],
                          );
                          if (action == 'edit') onEdit();
                          if (action == 'reward') onAddReward();
                          if (action == 'pause') onStatusChange('paused');
                          if (action == 'resume') onStatusChange('active');
                          if (action == 'archive') onStatusChange('archived');
                          if (action == 'delete') onDelete();
                        },
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 19,
                    color: context.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 14-day footprint bar (past days are read-only; today can be checked in once)
          Row(
            children: [
              for (final day in recentDays)
                Expanded(
                  child: _FootprintDayCell(
                    habitId: habit.id,
                    day: day,
                    isToday: day == today,
                    checked: isHabitCheckedOn(habit, day),
                    accent: accent,
                    enabled: !busy &&
                        habit.status == 'active' &&
                        day == today &&
                        !isHabitCheckedOn(habit, day),
                    onTap: day == today && !isHabitCheckedOn(habit, day)
                        ? onCheckInToday
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const JournalRule(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                dtr(
                  '累计回响 $totalDays 天',
                  'Total echo: $totalDays days',
                  '累計エコー $totalDays 日',
                  '누적 메아리 $totalDays일',
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              Text(
                dtr(
                  '本周 $weekCount / $weekGoal 天',
                  'This week $weekCount / $weekGoal d',
                  '今週 $weekCount / $weekGoal 日',
                  '이번 주 $weekCount / $weekGoal일',
                ),
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
              Text(
                dtr(
                  '本月 $monthCount 天',
                  'This month $monthCount d',
                  '今月 $monthCount 日',
                  '이번 달 $monthCount일',
                ),
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
              Text(
                _nextMilestoneHint(totalDays),
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ],
          ),
          if (featuredHabitReward(state, habit.id) case final reward?) ...[
            const SizedBox(height: 10),
            RewardBannerStrip(
              reward: reward,
              progress: rewardProgress(state, reward),
              busy: busy,
              onRedeem: () => onRedeemReward(reward),
              onEdit: () => onEditReward(reward),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tag(BuildContext context, String label, Color bg, Color fg) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      );
}

class _FootprintDayCell extends StatelessWidget {
  final String habitId;
  final String day;
  final bool isToday;
  final bool checked;
  final Color accent;
  final bool enabled;
  final VoidCallback? onTap;

  const _FootprintDayCell({
    required this.habitId,
    required this.day,
    required this.isToday,
    required this.checked,
    required this.accent,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final parsed = DateTime.tryParse(day);
    final label = parsed == null ? day.substring(8) : '${parsed.day}';
    final tooltip = isToday
        ? (checked
              ? dtr(
                  '$day（今天）· 已打卡',
                  '$day (Today) · Checked in',
                  '$day（今日）· 達成済み',
                  '$day (오늘) · 체크인 완료',
                )
              : dtr(
                  '$day（今天）· 未打卡（点击打卡）',
                  '$day (Today) · Not checked in (click to check in)',
                  '$day（今日）· 未達成（クリックして記録）',
                  '$day (오늘) · 미완료 (클릭하여 체크인)',
                ))
        : (checked
              ? dtr(
                  '$day · 已打卡',
                  '$day · Checked in',
                  '$day · 達成済み',
                  '$day · 체크인 완료',
                )
              : dtr(
                  '$day · 未打卡（不支持补卡）',
                  '$day · Missed (no backfilling)',
                  '$day · 未達成（後付け不可）',
                  '$day · 미완료 (소급 체크인 불가)',
                ));
    final cell = Padding(
      key: Key('habit-day-$habitId-$day'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          AnimatedContainer(
            duration: context.motion,
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: checked ? accent : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isToday
                    ? accent
                    : checked
                    ? accent
                    : colors.outlineVariant,
                width: isToday ? 1.8 : 1,
              ),
            ),
            child: checked
                ? Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: dark ? const Color(0xff141c27) : Colors.white,
                  )
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
              color: isToday ? accent : context.muted,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: tooltip,
        child: isToday && !checked && onTap != null
            ? InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: enabled ? onTap : null,
                child: cell,
              )
            : cell,
      ),
    );
  }
}

class HabitEditorDialog extends StatefulWidget {
  final WorkspaceController controller;
  final TodoHabit? habit;
  final bool initialPublic;
  final String? today;

  const HabitEditorDialog({
    super.key,
    required this.controller,
    this.habit,
    this.initialPublic = false,
    this.today,
  });

  @override
  State<HabitEditorDialog> createState() => _HabitEditorDialogState();
}

class _HabitEditorDialogState extends State<HabitEditorDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.habit?.title ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.habit?.note ?? '',
  );
  late String _color = widget.habit?.color ?? 'ocean';
  late String _frequency = widget.habit?.frequency ?? 'daily';
  late int _weeklyTarget = widget.habit?.weeklyTarget ?? 3;
  late String _status = widget.habit?.status ?? 'active';
  late bool _isPublic = widget.habit == null && widget.initialPublic;
  String _category = 'morning';
  int _maxMembers = 50;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(
        () => _error = dtr(
          '请填写习惯名称',
          'Please enter a habit name',
          '習慣名を入力してください',
          '습관 이름을 입력해 주세요',
        ),
      );
      return;
    }
    if (widget.habit == null && _isPublic) {
      if (!widget.controller.isLoggedIn) {
        setState(
          () => _error = dtr(
            '发布到打卡大厅需要先登录云端账号',
            'Sign in to publish to Habit Hall',
            'ハビットホールへの公開にはクラウドログインが必要です',
            '습관 홀에 게시하려면 먼저 클라우드 계정에 로그인하세요',
          ),
        );
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      final created = await widget.controller.hall.createHabit(
        title: title,
        note: _note.text.trim(),
        category: _category,
        color: _color,
        visibility: 'public',
        maxMembers: _maxMembers,
        day: widget.today ?? localDay(DateTime.now()),
      );
      if (!mounted) return;
      if (created != null) {
        Navigator.of(context).pop(created.habit.id);
      } else {
        setState(() {
          _busy = false;
          _error =
              widget.controller.hall.error ??
              dtr(
                '发布公开打卡失败，请稍后重试',
                'Failed to publish public habit; please try again',
                '公開習慣の作成に失敗しました。後でもう一度お試しください',
                '공개 습관 게시에 실패했습니다. 잠시 후 다시 시도해 주세요',
              );
        });
      }
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final habit = TodoHabit(
      id: widget.habit?.id ?? newId(),
      title: title,
      note: _note.text.trim(),
      color: _color,
      frequency: _frequency,
      weeklyTarget: _weeklyTarget,
      status: _status,
      checkins: widget.habit?.checkins ?? const [],
    );
    final saved = await widget.controller.mutate(
      (state) => HabitRules.upsertHabit(state, habit),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(habit.id);
    } else {
      setState(() {
        _busy = false;
        _error =
            widget.controller.error ??
            dtr(
              '保存失败，请稍后重试',
              'Save failed; please try again',
              '保存に失敗しました。後でもう一度お試しください',
              '저장에 실패했습니다. 잠시 후 다시 시도해 주세요',
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final editing = widget.habit != null;
    return PopScope(
      canPop: !_busy,
      child: NoteDialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dtr(
                              '日常小习惯',
                              'Daily Habit',
                              '日常の小さな習慣',
                              '일상 속 작은 습관',
                            ),
                            style: TextStyle(fontSize: 12, color: context.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            editing
                                ? dtr('编辑习惯', 'Edit Habit', '習慣を編集', '습관 편집')
                                : dtr('新建习惯', 'New Habit', '新しい習慣', '새 습관'),
                            style: Journal.heading(22),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('habit-title'),
                  controller: _title,
                  autofocus: !editing,
                  enabled: !_busy,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: dtr('习惯名称', 'Habit name', '習慣の名前', '습관 이름'),
                    hintText: dtr(
                      '例如：早起喝一杯温水、阅读 15 分钟',
                      'e.g. Drink warm water, Read for 15 mins',
                      '例：朝白湯を一杯飲む、15分読書する',
                      '예: 아침 따뜻한 물 한 잔, 15분 독서',
                    ),
                  ),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('habit-note'),
                  controller: _note,
                  enabled: !_busy,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '一句初心（可选）',
                      'Gentle intention (optional)',
                      'ひとこと初心（任意）',
                      '다짐 한마디 (선택)',
                    ),
                    hintText: dtr(
                      '写一句温柔提醒自己的话',
                      'A kind reminder to yourself',
                      '自分にそっとかける言葉',
                      '나에게 건네는 다정한 한마디',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  dtr('手帐色标', 'Accent color', '手帳カラー', '다이어리 색상'),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final key in habitColors)
                      Builder(
                        builder: (context) {
                          final accent = habitAccentColor(
                            key,
                            colors.brightness,
                          );
                          final selected = _color == key;
                          return InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _busy
                                ? null
                                : () => setState(() => _color = key),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? accent.withValues(alpha: .16)
                                    : colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: selected
                                      ? accent
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    localizedHabitColorLabel(key),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: selected
                                          ? accent
                                          : colors.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
                if (!editing) ...[
                  const SizedBox(height: 16),
                  Text(
                    dtr('可见范围', 'Visibility', '公開範囲', '공개 범위'),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                  const SizedBox(height: 8),
                  ViewSwitch(
                    key: const Key('habit-visibility-switch'),
                    options: {
                      'private': dtr(
                        '仅自己打卡（私密）',
                        'Private (only me)',
                        '自分のみ（非公開）',
                        '나만 보기 (비공개)',
                      ),
                      'public': dtr(
                        '公开到打卡大厅',
                        'Public in Habit Hall',
                        'ハビットホールに公開',
                        '습관 홀에 공개',
                      ),
                    },
                    value: _isPublic ? 'public' : 'private',
                    enabled: !_busy,
                    onChanged: (v) =>
                        setState(() => _isPublic = v == 'public'),
                  ),
                  JournalCollapsible(
                    expanded: _isPublic,
                    reduceMotion:
                        widget.controller.state.settings.reduceMotion,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 12),
                        JournalSelect<String>(
                          label: dtr(
                            '大厅分类',
                            'Hall category',
                            'ホールカテゴリ',
                            '홀 카테고리',
                          ),
                          value: _category,
                          options: [
                            for (final c in hallCategories)
                              JournalOption(c, localizedHallCategoryLabel(c)),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _category = v),
                        ),
                        const SizedBox(height: 12),
                        JournalSelect<int>(
                          label: dtr('人数上限', 'Member limit', '参加上限', '인원 상한'),
                          value: _maxMembers,
                          options: [
                            JournalOption(
                              50,
                              dtr('50 人', '50 members', '50 人', '50명'),
                            ),
                            JournalOption(
                              100,
                              dtr('100 人', '100 members', '100 人', '100명'),
                            ),
                            JournalOption(
                              0,
                              dtr('不限人数', 'Unlimited', '上限なし', '인원 제한 없음'),
                            ),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _maxMembers = v),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!_isPublic) ...[
                  const SizedBox(height: 16),
                  JournalSelect<String>(
                    label: dtr('打卡节奏', 'Frequency', 'ペース', '체크인 빈도'),
                    value: _frequency,
                    options: [
                      for (final entry in habitFrequencyLabels.entries)
                        JournalOption(
                          entry.key,
                          localizedHabitFrequencyLabel(entry.key),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _frequency = v),
                  ),
                  JournalCollapsible(
                    expanded: _frequency == 'weekly',
                    reduceMotion:
                        widget.controller.state.settings.reduceMotion,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 12),
                        Text(
                          dtr(
                            '每周目标天数',
                            'Weekly target days',
                            '週の目標日数',
                            '주간 목표 일수',
                          ),
                          style: TextStyle(fontSize: 12, color: context.muted),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var d = 1; d <= 7; d++)
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: _busy
                                    ? null
                                    : () => setState(() => _weeklyTarget = d),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _weeklyTarget == d
                                        ? colors.primaryContainer
                                        : colors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _weeklyTarget == d
                                          ? colors.primary
                                          : colors.outlineVariant,
                                    ),
                                  ),
                                  child: Text(
                                    dtr('$d 天', '$d d', '$d 日', '$d일'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: _weeklyTarget == d
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: _weeklyTarget == d
                                          ? colors.onPrimaryContainer
                                          : colors.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (editing) ...[
                  const SizedBox(height: 14),
                  JournalSelect<String>(
                    label: dtr('状态', 'Status', 'ステータス', '상태'),
                    value: _status,
                    options: [
                      for (final entry in habitStatusLabels.entries)
                        JournalOption(
                          entry.key,
                          localizedHabitStatusLabel(entry.key),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _status = v),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('habit-save'),
                      onPressed: _busy ? null : _save,
                      child: Text(
                        _busy
                            ? dtr('保存中…', 'Saving…', '保存中…', '저장 중…')
                            : dtr('保存', 'Save', '保存', '저장'),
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
