import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/habits.dart';
import '../domain/hall.dart';
import '../domain/models.dart';
import '../domain/rewards.dart';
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

String _nextMilestoneHint(int totalDays) {
  for (final threshold in habitMilestoneThresholds) {
    if (totalDays < threshold) {
      return '距 $threshold 天回响还差 ${threshold - totalDays} 天';
    }
  }
  return '已点亮百日回响';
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
                  '今日打卡',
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
                  child: const Text('管理与大厅 →'),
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
              '大厅',
              style: TextStyle(fontSize: 10, color: accent),
            ),
          ),
        ],
      ),
    );
    return Tooltip(
      message: checked
          ? '公开大厅 · 今日 ${item.checkedInTodayCount} 人点亮'
          : '公开大厅 · 点击一键打卡',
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
      message: checked ? '今日已打卡' : '点击一键打卡',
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
                Text('删除这条习惯？', style: Journal.heading(20)),
                const SizedBox(height: 10),
                Text(
                  '「${habit.title}」及其 ${habit.checkins.length} 天打卡记录会被删除；如果只是暂时休息，也可以先设为“暂歇”。',
                  style: TextStyle(color: context.muted, height: 1.5),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('删除'),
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
                        '今日已打卡',
                        '${summary.checked + hallCheckedToday}',
                        '/ ${summary.total + hallItems.length} 项',
                      ),
                      _stat(context, '本月回响', '$monthCheckins', '次'),
                      _stat(context, '累计打卡', '$totalCheckins', '天次'),
                      if (state.rewards.isNotEmpty)
                        _stat(
                          context,
                          unlockedCount > 0 ? '待兑现奖励' : '已兑现心愿',
                          unlockedCount > 0 ? '$unlockedCount' : '$redeemedCount',
                          '份',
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
                            'habits': '日常习惯',
                            'hall': widget.controller.hall.myItems.isNotEmpty
                                ? '打卡大厅 (${widget.controller.hall.myItems.length})'
                                : '打卡大厅',
                            'rewards': unlockedCount > 0
                                ? '心愿奖励 · $unlockedCount 待兑现'
                                : '心愿奖励 (${state.rewards.length})',
                          },
                          value: _section,
                          enabled: !_busy,
                          onChanged: (v) => setState(() => _section = v),
                        ),
                        if (_section == 'habits')
                          ViewSwitch(
                            options: {
                              'active': '进行中 (${active.length})',
                              'inactive': '暂歇与归档 (${inactive.length})',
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
                        label: const Text('设定心愿奖励'),
                      )
                    else if (_section == 'habits')
                      Text(
                        '不惩罚中断，只记录每次点亮；仅支持当天打卡，打卡后不可取消。',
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
                                  '我加入的大厅打卡 (${joined.length})',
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
                                  child: const Text(
                                    '去大厅逛逛 →',
                                    style: TextStyle(fontSize: 12),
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
                                                  '今日 ${item.checkedInTodayCount}/${item.memberCount} 人点亮 · 坚持 ${item.myTotalDays} 天',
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
                                                '✓ 已打卡',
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
                                              child: const Text(
                                                '一键打卡',
                                                style: TextStyle(fontSize: 12),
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
                                      ? '还没有个人日常习惯'
                                      : '还没有进行中的习惯')
                                : '还没有暂歇或归档的习惯',
                            style: Journal.heading(18),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          _filter == 'active'
                              ? '建一件想坚持的小事，每天轻轻点一下，让念念不忘留下回响。'
                              : '需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。',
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
                            label: const Text('新建习惯'),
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
                          habitFrequencyCaption(habit),
                          accent.withValues(alpha: dark ? .22 : .12),
                          accent,
                        ),
                        if (habit.status != 'active')
                          _tag(
                            context,
                            habitStatusLabels[habit.status] ?? habit.status,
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
                              '今日已打卡',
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
                        label: const Text('一键打卡'),
                      ),
              const SizedBox(width: 4),
              Builder(
                builder: (btnCtx) => IconButton(
                  key: Key('habit-menu-${habit.id}'),
                  tooltip: '更多操作',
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
                              const JournalMenuEntry.item(
                                value: 'edit',
                                icon: Icons.edit_outlined,
                                label: '编辑习惯',
                              ),
                              const JournalMenuEntry.item(
                                value: 'reward',
                                icon: Icons.card_giftcard_outlined,
                                label: '设定阶段奖励',
                              ),
                              if (habit.status == 'active')
                                const JournalMenuEntry.item(
                                  value: 'pause',
                                  icon: Icons.pause_circle_outline,
                                  label: '暂歇',
                                )
                              else
                                const JournalMenuEntry.item(
                                  value: 'resume',
                                  icon: Icons.play_circle_outline,
                                  label: '恢复进行',
                                ),
                              if (habit.status != 'archived')
                                const JournalMenuEntry.item(
                                  value: 'archive',
                                  icon: Icons.inventory_2_outlined,
                                  label: '归档',
                                ),
                              const JournalMenuEntry.divider(),
                              const JournalMenuEntry.item(
                                value: 'delete',
                                icon: Icons.delete_outline,
                                label: '删除',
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
                '累计回响 $totalDays 天',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              Text(
                '本周 $weekCount / $weekGoal 天',
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
              Text(
                '本月 $monthCount 天',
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
        ? '$day（今天）· ${checked ? '已打卡' : '未打卡（点击打卡）'}'
        : '$day · ${checked ? '已打卡' : '未打卡（不支持补卡）'}';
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
      setState(() => _error = '请填写习惯名称');
      return;
    }
    if (widget.habit == null && _isPublic) {
      if (!widget.controller.isLoggedIn) {
        setState(() => _error = '发布到打卡大厅需要先登录云端账号');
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
          _error = widget.controller.hall.error ?? '发布公开打卡失败，请稍后重试';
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
        _error = widget.controller.error ?? '保存失败，请稍后重试';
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
                            '日常小习惯',
                            style: TextStyle(fontSize: 12, color: context.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            editing ? '编辑习惯' : '新建习惯',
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
                  decoration: const InputDecoration(
                    labelText: '习惯名称',
                    hintText: '例如：早起喝一杯温水、阅读 15 分钟',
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
                  decoration: const InputDecoration(
                    labelText: '一句初心（可选）',
                    hintText: '写一句温柔提醒自己的话',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '手帐色标',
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
                                    habitColorLabels[key] ?? key,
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
                    '可见范围',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                  const SizedBox(height: 8),
                  ViewSwitch(
                    key: const Key('habit-visibility-switch'),
                    options: const {
                      'private': '仅自己打卡（私密）',
                      'public': '公开到打卡大厅',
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
                          label: '大厅分类',
                          value: _category,
                          options: [
                            for (final c in hallCategories)
                              JournalOption(c, hallCategoryLabels[c] ?? c),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _category = v),
                        ),
                        const SizedBox(height: 12),
                        JournalSelect<int>(
                          label: '人数上限',
                          value: _maxMembers,
                          options: const [
                            JournalOption(50, '50 人'),
                            JournalOption(100, '100 人'),
                            JournalOption(0, '不限人数'),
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
                    label: '打卡节奏',
                    value: _frequency,
                    options: [
                      for (final entry in habitFrequencyLabels.entries)
                        JournalOption(entry.key, entry.value),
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
                          '每周目标天数',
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
                                    '$d 天',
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
                    label: '状态',
                    value: _status,
                    options: [
                      for (final entry in habitStatusLabels.entries)
                        JournalOption(entry.key, entry.value),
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
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('habit-save'),
                      onPressed: _busy ? null : _save,
                      child: Text(_busy ? '保存中…' : '保存'),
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
