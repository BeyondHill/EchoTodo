import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/rewards.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

String _localizedRewardTargetLabel(RewardProgress p) {
  if (p.targetLabel == '已移除的习惯') {
    return dtr('已移除的习惯', 'Removed habit', '削除された習慣', '삭제된 습관');
  }
  if (p.targetLabel == '已移除的项目') {
    return dtr('已移除的项目', 'Removed project', '削除されたプロジェクト', '삭제된 프로젝트');
  }
  return p.targetLabel;
}

String _localizedRewardProgressCaption(TodoReward reward, RewardProgress p) {
  if (reward.targetKind == 'habit') {
    if (reward.status == 'redeemed') {
      return dtr(
        p.progressCaption,
        '${p.target} days reached',
        '累計 ${p.target} 日達成',
        '누적 ${p.target}일 달성',
      );
    }
    final clamped = p.current.clamp(0, p.target);
    return dtr(
      p.progressCaption,
      '$clamped / ${p.target} days',
      '$clamped / ${p.target} 日',
      '$clamped / ${p.target}일',
    );
  }
  if (p.progressCaption == '项目已完结') {
    return dtr('项目已完结', 'Project completed', 'プロジェクト完了', '프로젝트 완료');
  }
  if (p.progressCaption == '项目进行中') {
    return dtr('项目进行中', 'In progress', '進行中', '진행 중');
  }
  return dtr(
    p.progressCaption,
    '${p.current} / ${p.target} done',
    '${p.current} / ${p.target} 完了',
    '${p.current} / ${p.target} 완료',
  );
}

/// Compact inline reward bar embedded inside a habit card or project card.
class RewardBannerStrip extends StatelessWidget {
  final TodoReward reward;
  final RewardProgress progress;
  final bool busy;
  final VoidCallback onRedeem;
  final VoidCallback? onEdit;

  const RewardBannerStrip({
    super.key,
    required this.reward,
    required this.progress,
    required this.busy,
    required this.onRedeem,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final gold = dark ? const Color(0xffe7ba63) : const Color(0xffb57b1c);
    final bg = progress.unlocked
        ? gold.withValues(alpha: dark ? .20 : .13)
        : colors.surfaceContainerLow;
    final border = progress.unlocked
        ? gold.withValues(alpha: .55)
        : colors.outlineVariant;

    return Container(
      key: Key('reward-strip-${reward.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(
            progress.unlocked
                ? Icons.auto_awesome_rounded
                : Icons.card_giftcard_rounded,
            size: 17,
            color: progress.unlocked ? gold : colors.primary,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        reward.targetKind == 'habit'
                            ? dtr(
                                '满 ${reward.targetDays} 天奖励 · ${reward.title}',
                                '${reward.targetDays}-day reward · ${reward.title}',
                                '${reward.targetDays}日達成ご褒美 · ${reward.title}',
                                '${reward.targetDays}일 달성 보상 · ${reward.title}',
                              )
                            : dtr(
                                '完工奖励 · ${reward.title}',
                                'Completion reward · ${reward.title}',
                                '完了ご褒美 · ${reward.title}',
                                '완주 보상 · ${reward.title}',
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: progress.unlocked ? gold : colors.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      progress.unlocked
                          ? dtr('已达成', 'Unlocked', '達成済み', '달성 완료')
                          : _localizedRewardProgressCaption(reward, progress),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: progress.unlocked
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: progress.unlocked ? gold : context.muted,
                      ),
                    ),
                  ],
                ),
                if (!progress.unlocked) ...[
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress.ratio,
                      minHeight: 4,
                      backgroundColor: colors.outlineVariant.withValues(
                        alpha: .45,
                      ),
                      color: colors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (progress.unlocked) ...[
            const SizedBox(width: 10),
            FilledButton(
              key: Key('redeem-reward-${reward.id}'),
              onPressed: busy ? null : onRedeem,
              style: FilledButton.styleFrom(
                backgroundColor: gold,
                foregroundColor:
                    dark ? const Color(0xff141c27) : Colors.white,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(dtr('兑现奖励', 'Redeem', '交換する', '보상 교환')),
            ),
          ] else if (onEdit != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: dtr('编辑奖励', 'Edit reward', 'ご褒美を編集', '보상 편집'),
              visualDensity: VisualDensity.compact,
              onPressed: busy ? null : onEdit,
              icon: Icon(
                Icons.edit_outlined,
                size: 15,
                color: context.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full list body for the "心愿奖励" tab inside HabitsPage.
class RewardsTabBody extends StatelessWidget {
  final WorkspaceController controller;
  final bool busy;
  final VoidCallback onAddReward;
  final ValueChanged<TodoReward> onEditReward;
  final ValueChanged<TodoReward> onRedeemReward;
  final ValueChanged<TodoReward> onDeleteReward;

  const RewardsTabBody({
    super.key,
    required this.controller,
    required this.busy,
    required this.onAddReward,
    required this.onEditReward,
    required this.onRedeemReward,
    required this.onDeleteReward,
  });

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final gold = dark ? const Color(0xffe7ba63) : const Color(0xffb57b1c);

    final active = state.rewards.where((r) => r.status == 'active').toList();
    final unlocked = active
        .where((r) => rewardProgress(state, r).unlocked)
        .toList();
    final charging = active
        .where((r) => !rewardProgress(state, r).unlocked)
        .toList();
    final redeemed = state.rewards
        .where((r) => r.status == 'redeemed')
        .toList()
      ..sort((a, b) => (b.redeemedOn ?? '').compareTo(a.redeemedOn ?? ''));

    final canCreate = state.habits.isNotEmpty || state.projects.isNotEmpty;

    if (state.rewards.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Column(
          children: [
            AnimatedSproutLogo(
              size: 96,
              reduceMotion: state.settings.reduceMotion,
            ),
            const SizedBox(height: 12),
            Text(
              dtr(
                '还没有设定心愿奖励',
                'No wish rewards yet',
                'ご褒美はまだ設定されていません',
                '아직 설정한 소원 보상이 없습니다',
              ),
              style: Journal.heading(18),
            ),
            const SizedBox(height: 6),
            Text(
              canCreate
                  ? dtr(
                      '给正在坚持的习惯或项目约定一份小犒劳，达标后亲手兑现这份回响。',
                      'Promise yourself a gentle treat for a habit or project, and redeem it when you reach the goal.',
                      '続けている習慣やプロジェクトに小さなご褒美を約束して、達成したら自分の手で叶えましょう。',
                      '꾸준히 이어가는 습관이나 프로젝트에 작은 보상을 약속하고, 목표 달성 후 직접 실현해 보세요.',
                    )
                  : dtr(
                      '先新建一个打卡习惯或项目，就可以为它约定一份达标奖励。',
                      'Create a habit or project first, then set a milestone reward for it.',
                      'まずは習慣またはプロジェクトを作成すると、達成ご褒美を設定できます。',
                      '먼저 습관이나 프로젝트를 만들면 목표 달성 보상을 설정할 수 있습니다.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.muted),
            ),
            if (canCreate) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('rewards-empty-add'),
                onPressed: busy ? null : onAddReward,
                icon: const Icon(Icons.card_giftcard_rounded, size: 16),
                label: Text(
                  dtr('设定心愿奖励', 'Add Wish Reward', 'ご褒美を設定', '소원 보상 설정'),
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget card(TodoReward reward) {
      final p = rewardProgress(state, reward);
      final targetLabel = _localizedRewardTargetLabel(p);
      final isRedeemed = reward.status == 'redeemed';
      return Paper(
        key: Key('reward-card-${reward.id}'),
        padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
        border: p.unlocked ? gold.withValues(alpha: .55) : null,
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.unlocked
                        ? gold.withValues(alpha: dark ? .24 : .16)
                        : isRedeemed
                        ? colors.secondaryContainer
                        : colors.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    p.unlocked
                        ? Icons.auto_awesome_rounded
                        : isRedeemed
                        ? Icons.verified_rounded
                        : Icons.card_giftcard_rounded,
                    size: 18,
                    color: p.unlocked
                        ? gold
                        : isRedeemed
                        ? colors.secondary
                        : colors.primary,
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
                          Text(reward.title, style: Journal.heading(17)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.unlocked
                                  ? gold.withValues(alpha: dark ? .24 : .15)
                                  : colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isRedeemed
                                  ? dtr(
                                      '已兑现 · ${reward.redeemedOn ?? ''}',
                                      'Redeemed · ${reward.redeemedOn ?? ''}',
                                      '交換済み · ${reward.redeemedOn ?? ''}',
                                      '교환 완료 · ${reward.redeemedOn ?? ''}',
                                    )
                                  : p.unlocked
                                  ? dtr(
                                      '已达成 · 待兑现',
                                      'Unlocked · Ready',
                                      '達成済み · 交換可能',
                                      '달성 완료 · 교환 대기',
                                    )
                                  : _localizedRewardProgressCaption(reward, p),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: p.unlocked ? gold : context.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reward.targetKind == 'habit'
                            ? dtr(
                                '绑定习惯「$targetLabel」· 累计满 ${reward.targetDays} 天',
                                'Linked habit “$targetLabel” · ${reward.targetDays} days total',
                                '対象習慣「$targetLabel」· 累計 ${reward.targetDays} 日',
                                '연결된 습관 「$targetLabel」 · 누적 ${reward.targetDays}일',
                              )
                            : dtr(
                                '绑定项目「$targetLabel」· 项目完结解锁',
                                'Linked project “$targetLabel” · Unlocks on completion',
                                '対象プロジェクト「$targetLabel」· 完了で解放',
                                '연결된 프로젝트 「$targetLabel」 · 완료 시 잠금 해제',
                              ),
                        style: TextStyle(fontSize: 12.5, color: context.muted),
                      ),
                      if (reward.note.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          reward.note,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.onSurface.withValues(alpha: .85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (p.unlocked)
                  FilledButton.icon(
                    key: Key('reward-tab-redeem-${reward.id}'),
                    onPressed: busy ? null : () => onRedeemReward(reward),
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor:
                          dark ? const Color(0xff141c27) : Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: Text(dtr('兑现奖励', 'Redeem', '交換する', '보상 교환')),
                  ),
                if (!isRedeemed)
                  IconButton(
                    tooltip: dtr('编辑奖励', 'Edit reward', 'ご褒美を編集', '보상 편집'),
                    onPressed: busy ? null : () => onEditReward(reward),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: context.muted,
                    ),
                  ),
                IconButton(
                  tooltip: dtr('删除奖励', 'Delete reward', 'ご褒美を削除', '보상 삭제'),
                  onPressed: busy ? null : () => onDeleteReward(reward),
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: context.muted,
                  ),
                ),
              ],
            ),
            if (!isRedeemed && !p.unlocked) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: p.ratio,
                  minHeight: 5,
                  backgroundColor: colors.surfaceContainerLow,
                  color: colors.primary,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unlocked.isNotEmpty) ...[
          SectionHeading(
            dtr('待兑现的回响', 'Ready to Redeem', '交換可能なご褒美', '교환 대기 중인 메아리'),
            note: dtr(
              '${unlocked.length} 份已解锁',
              '${unlocked.length} unlocked',
              '${unlocked.length} 件解放',
              '${unlocked.length}개 잠금 해제',
            ),
          ),
          for (final r in unlocked) ...[card(r), const SizedBox(height: 10)],
        ],
        if (charging.isNotEmpty) ...[
          SectionHeading(
            dtr('正在蓄力', 'In Progress', 'チャージ中', '차곡차곡 모으는 중'),
            note: dtr(
              '${charging.length} 份进行中',
              '${charging.length} active',
              '${charging.length} 件進行中',
              '${charging.length}개 진행 중',
            ),
          ),
          for (final r in charging) ...[card(r), const SizedBox(height: 10)],
        ],
        if (redeemed.isNotEmpty) ...[
          SectionHeading(
            dtr('已兑现的心愿', 'Redeemed Wishes', '交換済みのご褒美', '실현한 소원'),
            note: dtr(
              '${redeemed.length} 份',
              '${redeemed.length} redeemed',
              '${redeemed.length} 件',
              '${redeemed.length}개',
            ),
          ),
          for (final r in redeemed) ...[card(r), const SizedBox(height: 10)],
        ],
      ],
    );
  }
}

class RewardEditorDialog extends StatefulWidget {
  final WorkspaceController controller;
  final TodoReward? reward;
  final String? initialTargetKind;
  final String? initialTargetId;

  const RewardEditorDialog({
    super.key,
    required this.controller,
    this.reward,
    this.initialTargetKind,
    this.initialTargetId,
  });

  @override
  State<RewardEditorDialog> createState() => _RewardEditorDialogState();
}

class _RewardEditorDialogState extends State<RewardEditorDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.reward?.title ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.reward?.note ?? '',
  );
  late final TextEditingController _daysCtrl = TextEditingController(
    text: '${widget.reward?.targetDays ?? 7}',
  );
  late String _targetKind;
  String? _targetId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = widget.controller.state;
    _targetKind =
        widget.reward?.targetKind ??
        widget.initialTargetKind ??
        (state.habits.isNotEmpty ? 'habit' : 'project');
    _targetId = widget.reward?.targetId ?? widget.initialTargetId;
    _ensureValidTarget();
  }

  void _ensureValidTarget() {
    final state = widget.controller.state;
    if (_targetKind == 'habit') {
      if (_targetId == null || state.habit(_targetId) == null) {
        final active = state.habits.where((h) => h.status == 'active').toList();
        _targetId = active.isNotEmpty
            ? active.first.id
            : (state.habits.isNotEmpty ? state.habits.first.id : null);
      }
    } else {
      if (_targetId == null || state.project(_targetId) == null) {
        final active = state.projects
            .where((p) => p.status != 'archived')
            .toList();
        _targetId = active.isNotEmpty
            ? active.first.id
            : (state.projects.isNotEmpty ? state.projects.first.id : null);
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(
        () => _error = dtr(
          '请填写心愿奖励内容',
          'Please enter a wish reward',
          'ご褒美の内容を入力してください',
          '소원 보상 내용을 입력해 주세요',
        ),
      );
      return;
    }
    if (_targetId == null) {
      setState(
        () => _error = _targetKind == 'habit'
            ? dtr(
                '请先创建一个打卡习惯',
                'Please create a habit first',
                '先に習慣を作成してください',
                '먼저 습관을 만들어 주세요',
              )
            : dtr(
                '请先创建一个项目',
                'Please create a project first',
                '先にプロジェクトを作成してください',
                '먼저 프로젝트를 만들어 주세요',
              ),
      );
      return;
    }
    int? targetDays;
    if (_targetKind == 'habit') {
      final parsed = int.tryParse(_daysCtrl.text.trim());
      if (parsed == null || parsed < 1 || parsed > 3650) {
        setState(
          () => _error = dtr(
            '目标打卡天数须为 1 到 3650 之间的整数',
            'Target days must be between 1 and 3650',
            '目標日数は 1〜3650 の整数で入力してください',
            '목표 일수는 1에서 3650 사이의 정수여야 합니다',
          ),
        );
        return;
      }
      targetDays = parsed;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final reward = TodoReward(
      id: widget.reward?.id ?? newId(),
      title: title,
      note: _note.text.trim(),
      targetKind: _targetKind,
      targetId: _targetId,
      targetDays: targetDays,
      status: widget.reward?.status ?? 'active',
      redeemedOn: widget.reward?.redeemedOn,
    );
    final saved = await widget.controller.mutate(
      (state) => RewardRules.upsertReward(state, reward),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(reward.id);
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
    final state = widget.controller.state;
    final colors = context.palette;
    final editing = widget.reward != null;
    final habits = state.habits;
    final projects = state.projects;
    final currentDays = int.tryParse(_daysCtrl.text.trim());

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
                              '念念不忘，必有回响',
                              'Every small step leaves an echo',
                              '想いを重ねれば、きっと響く',
                              '꾸준한 마음은 반드시 메아리로 돌아옵니다',
                            ),
                            style: TextStyle(fontSize: 12, color: context.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            editing
                                ? dtr(
                                    '编辑心愿奖励',
                                    'Edit Wish Reward',
                                    'ご褒美を編集',
                                    '소원 보상 편집',
                                  )
                                : dtr(
                                    '设定心愿奖励',
                                    'Add Wish Reward',
                                    'ご褒美を設定',
                                    '소원 보상 설정',
                                  ),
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
                  key: const Key('reward-title'),
                  controller: _title,
                  autofocus: !editing,
                  enabled: !_busy,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '达成后怎么犒劳自己',
                      'How will you treat yourself?',
                      '達成したらどんなご褒美にしますか？',
                      '달성 후 나에게 어떤 선물을 줄까요?',
                    ),
                    hintText: dtr(
                      '例如：喝一杯手冲咖啡、周末看一场电影',
                      'e.g. Pour-over coffee, Weekend movie night',
                      '例：ハンドドリップコーヒーを飲む、週末に映画を観る',
                      '예: 핸드드립 커피 한 잔, 주말 영화 관람',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (habits.isNotEmpty && projects.isNotEmpty) ...[
                  JournalSelect<String>(
                    label: dtr('绑定目标类型', 'Goal type', '対象タイプ', '목표 유형'),
                    value: _targetKind,
                    options: [
                      JournalOption(
                        'habit',
                        dtr(
                          '习惯累计打卡达标',
                          'Habit total check-in days',
                          '習慣の累計達成日数',
                          '습관 누적 체크인 달성',
                        ),
                      ),
                      JournalOption(
                        'project',
                        dtr(
                          '项目完结达标',
                          'Project completion',
                          'プロジェクト完了',
                          '프로젝트 완료 달성',
                        ),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                            _targetKind = v;
                            _targetId = null;
                            _ensureValidTarget();
                          }),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_targetKind == 'habit') ...[
                  if (habits.isEmpty)
                    Text(
                      dtr(
                        '暂无打卡习惯，请先去新建一条习惯。',
                        'No habits yet—please create one first.',
                        '習慣がまだありません。先に作成してください。',
                        '아직 습관이 없습니다. 먼저 새 습관을 만들어 주세요.',
                      ),
                      style: TextStyle(color: context.muted, fontSize: 13),
                    )
                  else
                    JournalSelect<String>(
                      label: dtr('绑定习惯', 'Linked habit', '対象の習慣', '연결할 습관'),
                      value: _targetId ?? habits.first.id,
                      options: [
                        for (final h in habits) JournalOption(h.id, h.title),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _targetId = v),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    dtr(
                      '解锁条件：累计打卡天数',
                      'Unlock condition: total check-in days',
                      '解放条件：累計達成日数',
                      '잠금 해제 조건: 누적 체크인 일수',
                    ),
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in rewardPresetDays)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: _busy
                              ? null
                              : () => setState(() => _daysCtrl.text = '$d'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: currentDays == d
                                  ? colors.primaryContainer
                                  : colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: currentDays == d
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: Text(
                              dtr('$d 天', '$d d', '$d 日', '$d일'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: currentDays == d
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: currentDays == d
                                    ? colors.onPrimaryContainer
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('reward-days'),
                    controller: _daysCtrl,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: dtr(
                        '自定义天数（1 ~ 3650）',
                        'Custom days (1 ~ 3650)',
                        'カスタム日数（1〜3650）',
                        '사용자 지정 일수 (1 ~ 3650)',
                      ),
                      suffixText: dtr('天', 'days', '日', '일'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ] else ...[
                  if (projects.isEmpty)
                    Text(
                      dtr(
                        '暂无项目，请先去项目管理新建一个项目。',
                        'No projects yet—please create one in Projects first.',
                        'プロジェクトがまだありません。先に作成してください。',
                        '아직 프로젝트가 없습니다. 프로젝트 탭에서 먼저 만들어 주세요.',
                      ),
                      style: TextStyle(color: context.muted, fontSize: 13),
                    )
                  else
                    JournalSelect<String>(
                      label: dtr(
                        '绑定项目（项目完结时自动解锁）',
                        'Linked project (unlocks when completed)',
                        '対象プロジェクト（完了時に自動解放）',
                        '연결할 프로젝트 (완료 시 자동 잠금 해제)',
                      ),
                      value: _targetId ?? projects.first.id,
                      options: [
                        for (final p in projects) JournalOption(p.id, p.title),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _targetId = v),
                    ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('reward-note'),
                  controller: _note,
                  enabled: !_busy,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '小备注（可选）',
                      'Note (optional)',
                      'メモ（任意）',
                      '메모 (선택)',
                    ),
                    hintText: dtr(
                      '写下期待或想去的店铺',
                      'Jot down a note or favorite spot',
                      '楽しみな気持ちや行きたいお店をメモ',
                      '기대하는 마음이나 가고 싶은 곳을 적어 보세요',
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('reward-save'),
                      onPressed: _busy ? null : _save,
                      child: Text(
                        _busy
                            ? dtr('保存中…', 'Saving…', '保存中…', '저장 중…')
                            : dtr('保存心愿', 'Save Wish', 'ご褒美を保存', '소원 저장'),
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

class RedeemRewardDialog extends StatefulWidget {
  final WorkspaceController controller;
  final TodoReward reward;
  final String today;

  const RedeemRewardDialog({
    super.key,
    required this.controller,
    required this.reward,
    required this.today,
  });

  @override
  State<RedeemRewardDialog> createState() => _RedeemRewardDialogState();
}

class _RedeemRewardDialogState extends State<RedeemRewardDialog> {
  late final TextEditingController _note = TextEditingController(
    text: widget.reward.note,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final saved = await widget.controller.mutate(
      (state) => RewardRules.redeemReward(
        state,
        widget.reward.id,
        widget.today,
        note: _note.text,
      ),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error =
            widget.controller.error ??
            dtr(
              '兑现失败，请稍后重试',
              'Failed to redeem; please try again',
              '交換に失敗しました。後でもう一度お試しください',
              '교환에 실패했습니다. 잠시 후 다시 시도해 주세요',
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = rewardProgress(widget.controller.state, widget.reward);
    final targetLabel = _localizedRewardTargetLabel(progress);
    return PopScope(
      canPop: !_busy,
      child: NoteDialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dtr(
                    '念念不忘，必有回响',
                    'Every small step leaves an echo',
                    '想いを重ねれば、きっと響く',
                    '꾸준한 마음은 반드시 메아리로 돌아옵니다',
                  ),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                const SizedBox(height: 4),
                Text(
                  dtr(
                    '兑现这份心愿奖励',
                    'Redeem This Wish Reward',
                    'このご褒美を交換する',
                    '이 소원 보상 실현하기',
                  ),
                  style: Journal.heading(22),
                ),
                const SizedBox(height: 12),
                Paper(
                  shadow: false,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.reward.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.reward.targetKind == 'habit'
                            ? dtr(
                                '达成目标：「$targetLabel」累计满 ${widget.reward.targetDays} 天',
                                'Goal reached: “$targetLabel” for ${widget.reward.targetDays} days',
                                '達成目標：「$targetLabel」累計 ${widget.reward.targetDays} 日',
                                '달성 목표: 「$targetLabel」 누적 ${widget.reward.targetDays}일',
                              )
                            : dtr(
                                '达成目标：项目「$targetLabel」已完结',
                                'Goal reached: Project “$targetLabel” completed',
                                '達成目標：プロジェクト「$targetLabel」完了',
                                '달성 목표: 프로젝트 「$targetLabel」 완료',
                              ),
                        style: TextStyle(fontSize: 12.5, color: context.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('redeem-note'),
                  controller: _note,
                  enabled: !_busy,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '兑现感言（可选）',
                      'Redemption note (optional)',
                      '交換ひとこと（任意）',
                      '실현 소감 (선택)',
                    ),
                    hintText: dtr(
                      '写一句留给自己的小纪念，兑现后将珍藏进「回响纪念册」',
                      'Write a keepsake note—saved into your Echo Keepsakes once redeemed',
                      '自分への記念メッセージをひとこと。「エコー記念帳」に保存されます',
                      '나에게 남기는 작은 기념 메모를 적어 보세요. 교환 후 「메아리 기념첩」에 간직됩니다',
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: Text(
                        dtr('稍后再兑现', 'Redeem later', 'あとで交換する', '나중에 교환'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      key: const Key('redeem-confirm'),
                      onPressed: _busy ? null : _confirm,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(
                        _busy
                            ? dtr('记录中…', 'Saving…', '記録中…', '기록 중…')
                            : dtr('确认兑现', 'Confirm Redeem', '交換を確定', '교환 확인'),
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
