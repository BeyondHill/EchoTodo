import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/rewards.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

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
                            ? '满 ${reward.targetDays} 天奖励 · ${reward.title}'
                            : '完工奖励 · ${reward.title}',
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
                      progress.unlocked ? '已达成' : progress.progressCaption,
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
              child: const Text('兑现奖励'),
            ),
          ] else if (onEdit != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: '编辑奖励',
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
            Text('还没有设定心愿奖励', style: Journal.heading(18)),
            const SizedBox(height: 6),
            Text(
              canCreate
                  ? '给正在坚持的习惯或项目约定一份小犒劳，达标后亲手兑现这份回响。'
                  : '先新建一个打卡习惯或项目，就可以为它约定一份达标奖励。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.muted),
            ),
            if (canCreate) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('rewards-empty-add'),
                onPressed: busy ? null : onAddReward,
                icon: const Icon(Icons.card_giftcard_rounded, size: 16),
                label: const Text('设定心愿奖励'),
              ),
            ],
          ],
        ),
      );
    }

    Widget card(TodoReward reward) {
      final p = rewardProgress(state, reward);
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
                                  ? '已兑现 · ${reward.redeemedOn ?? ''}'
                                  : p.unlocked
                                  ? '已达成 · 待兑现'
                                  : p.progressCaption,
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
                            ? '绑定习惯「${p.targetLabel}」· 累计满 ${reward.targetDays} 天'
                            : '绑定项目「${p.targetLabel}」· 项目完结解锁',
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
                    label: const Text('兑现奖励'),
                  ),
                if (!isRedeemed)
                  IconButton(
                    tooltip: '编辑奖励',
                    onPressed: busy ? null : () => onEditReward(reward),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: context.muted,
                    ),
                  ),
                IconButton(
                  tooltip: '删除奖励',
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
          SectionHeading('待兑现的回响', note: '${unlocked.length} 份已解锁'),
          for (final r in unlocked) ...[card(r), const SizedBox(height: 10)],
        ],
        if (charging.isNotEmpty) ...[
          SectionHeading('正在蓄力', note: '${charging.length} 份进行中'),
          for (final r in charging) ...[card(r), const SizedBox(height: 10)],
        ],
        if (redeemed.isNotEmpty) ...[
          SectionHeading('已兑现的心愿', note: '${redeemed.length} 份'),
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
      setState(() => _error = '请填写心愿奖励内容');
      return;
    }
    if (_targetId == null) {
      setState(
        () => _error = _targetKind == 'habit' ? '请先创建一个打卡习惯' : '请先创建一个项目',
      );
      return;
    }
    int? targetDays;
    if (_targetKind == 'habit') {
      final parsed = int.tryParse(_daysCtrl.text.trim());
      if (parsed == null || parsed < 1 || parsed > 3650) {
        setState(() => _error = '目标打卡天数须为 1 到 3650 之间的整数');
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
        _error = widget.controller.error ?? '保存失败，请稍后重试';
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
                            '念念不忘，必有回响',
                            style: TextStyle(fontSize: 12, color: context.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            editing ? '编辑心愿奖励' : '设定心愿奖励',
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
                  decoration: const InputDecoration(
                    labelText: '达成后怎么犒劳自己',
                    hintText: '例如：喝一杯手冲咖啡、周末看一场电影',
                  ),
                ),
                const SizedBox(height: 10),
                if (habits.isNotEmpty && projects.isNotEmpty) ...[
                  JournalSelect<String>(
                    label: '绑定目标类型',
                    value: _targetKind,
                    options: const [
                      JournalOption('habit', '习惯累计打卡达标'),
                      JournalOption('project', '项目完结达标'),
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
                      '暂无打卡习惯，请先去新建一条习惯。',
                      style: TextStyle(color: context.muted, fontSize: 13),
                    )
                  else
                    JournalSelect<String>(
                      label: '绑定习惯',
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
                    '解锁条件：累计打卡天数',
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
                              '$d 天',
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
                    decoration: const InputDecoration(
                      labelText: '自定义天数（1 ~ 3650）',
                      suffixText: '天',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ] else ...[
                  if (projects.isEmpty)
                    Text(
                      '暂无项目，请先去项目管理新建一个项目。',
                      style: TextStyle(color: context.muted, fontSize: 13),
                    )
                  else
                    JournalSelect<String>(
                      label: '绑定项目（项目完结时自动解锁）',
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
                  decoration: const InputDecoration(
                    labelText: '小备注（可选）',
                    hintText: '写下期待或想去的店铺',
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
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('reward-save'),
                      onPressed: _busy ? null : _save,
                      child: Text(_busy ? '保存中…' : '保存心愿'),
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
        _error = widget.controller.error ?? '兑现失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = rewardProgress(widget.controller.state, widget.reward);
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
                  '念念不忘，必有回响',
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                const SizedBox(height: 4),
                Text('兑现这份心愿奖励', style: Journal.heading(22)),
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
                            ? '达成目标：「${progress.targetLabel}」累计满 ${widget.reward.targetDays} 天'
                            : '达成目标：项目「${progress.targetLabel}」已完结',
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
                  decoration: const InputDecoration(
                    labelText: '兑现感言（可选）',
                    hintText: '写一句留给自己的小纪念，兑现后将珍藏进「回响纪念册」',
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
                      child: const Text('稍后再兑现'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      key: const Key('redeem-confirm'),
                      onPressed: _busy ? null : _confirm,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(_busy ? '记录中…' : '确认兑现'),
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
