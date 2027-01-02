import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/habits.dart';
import '../domain/teams.dart';
import '../i18n/app_locale.dart';
import '../state/team_controller.dart';
import '../state/workspace_controller.dart';
import 'habits_page.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';
import 'team_projects_section.dart';

/// Compact strip on the Today page showing team tasks assigned to the current user.
class TodayTeamTasksStrip extends StatelessWidget {
  final TeamController teams;
  final String day;
  final VoidCallback onOpenTeams;

  const TodayTeamTasksStrip({
    super.key,
    required this.teams,
    required this.day,
    required this.onOpenTeams,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([teams, appLangNotifier]),
      builder: (context, _) {
        if (!teams.isLoggedIn || teams.myTasks.isEmpty) {
          return const SizedBox.shrink();
        }
        final colors = context.palette;
        final pending = teams.myTasks.where((e) => !e.task.isDone).length;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            key: const Key('today-team-tasks-strip'),
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.groups_outlined, size: 16, color: colors.primary),
                    const SizedBox(width: 6),
                    Text(
                      dtr('小队待办', 'Squad Tasks', '小隊タスク', '소대 할 일'),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      pending > 0
                          ? dtr(
                              '$pending 件待完成',
                              '$pending pending',
                              '$pending 件未完了',
                              '$pending개 남음',
                            )
                          : dtr(
                              '今日已全部完成',
                              'All done today',
                              '今日はすべて完了',
                              '오늘 모두 완료',
                            ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onOpenTeams,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        dtr('进入小队', 'Open Squads', '小隊を開く', '소대 열기'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final item in teams.myTasks.take(6))
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: teams.busy
                            ? null
                            : () => teams.updateTask(
                                item.teamId,
                                item.task.id,
                                status: item.task.isDone ? 'todo' : 'done',
                                day: day,
                              ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: item.task.isDone
                                ? colors.primary.withValues(alpha: 0.12)
                                : colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: item.task.isDone
                                  ? colors.primary.withValues(alpha: 0.45)
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.task.isDone
                                    ? Icons.check_circle_rounded
                                    : item.task.isDoing
                                    ? Icons.play_circle_outline_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 15,
                                color: item.task.isDone || item.task.isDoing
                                    ? colors.primary
                                    : context.muted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.task.projectTitle != null
                                    ? '${item.task.title} · ${item.teamName}/${item.task.projectTitle}'
                                    : '${item.task.title} · ${item.teamName}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  decoration: item.task.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: item.task.isDone
                                      ? context.muted
                                      : colors.onSurface,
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
          ),
        );
      },
    );
  }
}

class TeamsPage extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final double sideInset;
  final String? initialTeamId;
  final String? initialProjectId;
  final VoidCallback onOpenAccount;

  const TeamsPage({
    super.key,
    required this.controller,
    required this.today,
    required this.sideInset,
    this.initialTeamId,
    this.initialProjectId,
    required this.onOpenAccount,
  });

  @override
  State<TeamsPage> createState() => _TeamsPageState();
}

class _TeamsPageState extends State<TeamsPage> {
  String _tab = 'habits'; // 'habits' | 'projects' | 'tasks' | 'rewards' | 'echoes'
  final _quickTaskCtrl = TextEditingController();
  bool _quickAssignToMe = true;
  bool _dialogOpen = false;

  TeamController get _teams => widget.controller.teams;
  String get _myUserId => widget.controller.user?.id ?? '';

  @override
  void initState() {
    super.initState();
    if (widget.initialProjectId != null) {
      _tab = 'projects';
    }
    if (widget.controller.isLoggedIn) {
      Future.microtask(
        () => _teams.refreshAll(
          widget.today,
          selectTeamId: widget.initialTeamId,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant TeamsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialProjectId != widget.initialProjectId &&
        widget.initialProjectId != null) {
      _tab = 'projects';
    }
    if ((oldWidget.today != widget.today ||
            oldWidget.initialTeamId != widget.initialTeamId) &&
        widget.controller.isLoggedIn) {
      Future.microtask(
        () => _teams.refreshAll(
          widget.today,
          selectTeamId: widget.initialTeamId,
        ),
      );
    }
  }

  @override
  void dispose() {
    _quickTaskCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreateTeam([TeamSummary? editing]) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _TeamFormDialog(
          teams: _teams,
          today: widget.today,
          editing: editing,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openJoinTeam() async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _JoinTeamDialog(teams: _teams, today: widget.today),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openCreateHabit(String teamId) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _TeamHabitDialog(
          teams: _teams,
          teamId: teamId,
          today: widget.today,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openCreateReward(TeamDetail detail) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _TeamRewardDialog(
          teams: _teams,
          detail: detail,
          today: widget.today,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openRedeemReward(String teamId, TeamReward reward) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      await showJournalDialog<void>(
        context: context,
        reduceMotion: widget.controller.state.settings.reduceMotion,
        builder: (_) => _RedeemTeamRewardDialog(
          teams: _teams,
          teamId: teamId,
          reward: reward,
          today: widget.today,
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _quickAddTask(String teamId) async {
    final title = _quickTaskCtrl.text.trim();
    if (title.isEmpty || _teams.busy) return;
    final ok = await _teams.createTask(
      teamId,
      title: title,
      scheduledOn: widget.today,
      assignToMe: _quickAssignToMe,
      day: widget.today,
    );
    if (ok && mounted) {
      _quickTaskCtrl.clear();
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          dtr(
            '已复制小队邀请码：$code',
            'Copied squad invite code: $code',
            '小隊招待コードをコピーしました：$code',
            '소대 초대 코드를 복사했습니다: $code',
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, _teams, appLangNotifier]),
      builder: (context, _) {
        if (!widget.controller.isLoggedIn) {
          return _guestView(context);
        }
        final colors = context.palette;
        final detail = _teams.activeTeam;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            widget.sideInset,
            0,
            widget.sideInset,
            32,
          ),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('team-create-btn'),
                  onPressed: _teams.busy ? null : () => _openCreateTeam(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    dtr('新建小队', 'New Squad', '小隊を作成', '새 소대'),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('team-join-btn'),
                  onPressed: _teams.busy ? null : _openJoinTeam,
                  icon: const Icon(Icons.vpn_key_outlined, size: 17),
                  label: Text(
                    dtr(
                      '输入邀请码加入',
                      'Join with Code',
                      '招待コードで参加',
                      '초대 코드로 참여',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: dtr('刷新小队', 'Refresh squads', '小隊を更新', '소대 새로고침'),
                  onPressed: _teams.loading
                      ? null
                      : () => _teams.refreshAll(widget.today),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
                if (_teams.notice != null)
                  Text(
                    _teams.notice!,
                    style: TextStyle(fontSize: 12.5, color: colors.primary),
                  ),
              ],
            ),
            if (_teams.error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: Journal.corners,
                ),
                child: Text(
                  _teams.error!,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_teams.loading && detail == null && _teams.teams.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_teams.teams.isEmpty)
              _emptyTeamsCard(context)
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in _teams.teams)
                    _teamChip(context, item, detail?.team.id == item.id),
                ],
              ),
              const SizedBox(height: 16),
              if (detail != null) ...[
                _teamBannerCard(context, detail),
                const SizedBox(height: 16),
                _subTabs(context, detail),
                const SizedBox(height: 14),
                if (_tab == 'habits')
                  _habitsSection(context, detail)
                else if (_tab == 'projects')
                  TeamProjectsSection(
                    teams: _teams,
                    detail: detail,
                    today: widget.today,
                    myUserId: _myUserId,
                    reduceMotion: widget.controller.state.settings.reduceMotion,
                    initialProjectId: widget.initialProjectId,
                  )
                else if (_tab == 'tasks')
                  _tasksSection(context, detail)
                else if (_tab == 'rewards')
                  _rewardsSection(context, detail)
                else
                  _echoesSection(context, detail),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _guestView(BuildContext context) {
    final colors = context.palette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          key: const Key('teams-guest-card'),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.groups_2_outlined,
                size: 46,
                color: colors.primary,
              ),
              const SizedBox(height: 14),
              Text(
                dtr(
                  '小队回响 · 结伴同行',
                  'Squad Echoes · Better Together',
                  '小隊エコー · 仲間と歩む',
                  '소대 메아리 · 함께 걷기',
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                dtr(
                  '登录后即可用 6 位邀请码创建或加入 2～12 人小队，和朋友一起一键打卡、认领共同任务、攒齐小队心愿。未登录时的本机记录不受任何影响。',
                  'Sign in to create or join a 2–12 member squad with a 6-character invite code—check in together, claim shared tasks, and unlock squad wishes. Your local guest data stays untouched.',
                  'ログインすると6桁の招待コードで2〜12人の小隊を作成・参加できます。仲間と一緒に習慣を記録し、共有タスクや共同ご褒美を楽しめます。端末のローカル記録には影響しません。',
                  '로그인하면 6자리 초대 코드로 2~12인 소대를 만들거나 참여해 친구와 함께 체크인하고, 공동 할 일을 맡고, 소대 소원을 모을 수 있습니다. 비로그인 로컬 기록에는 영향을 주지 않습니다.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.muted,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('teams-login-btn'),
                onPressed: widget.onOpenAccount,
                icon: const Icon(Icons.login_rounded, size: 18),
                label: Text(
                  dtr(
                    '登录云端账号',
                    'Sign in to Cloud',
                    'クラウドにログイン',
                    '클라우드 계정 로그인',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyTeamsCard(BuildContext context) {
    final colors = context.palette;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.groups_outlined, size: 42, color: colors.primary),
          const SizedBox(height: 10),
          Text(
            dtr(
              '还没有加入任何小队',
              'Not in any squad yet',
              'まだ小隊に参加していません',
              '아직 참여한 소대가 없습니다',
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            dtr(
              '建一个学习/早起/项目小队并把 6 位邀请码发给搭子，或者直接输入朋友的邀请码加入。',
              'Create a study, morning, or project squad and share the 6-character invite code, or enter a friend’s code to join.',
              '学習・早起き・プロジェクトの小隊を作って6桁の招待コードを共有するか、仲間のコードを入力して参加しましょう。',
              '스터디·아침 기상·프로젝트 소대를 만들어 6자리 초대 코드를 공유하거나 친구의 초대 코드를 입력해 참여해 보세요.',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _teamChip(BuildContext context, TeamSummary item, bool selected) {
    final colors = context.palette;
    return ChoiceChip(
      selected: selected,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(item.name),
          const SizedBox(width: 6),
          Text(
            dtr(
              '${item.memberCount}人',
              '${item.memberCount}',
              '${item.memberCount}人',
              '${item.memberCount}명',
            ),
            style: TextStyle(fontSize: 11.5, color: context.muted),
          ),
          if (item.unlockedRewardCount > 0) ...[
            const SizedBox(width: 6),
            const Icon(Icons.circle, size: 7, color: Color(0xffd49c2c)),
          ],
        ],
      ),
      selectedColor: colors.primaryContainer,
      onSelected: _teams.loading
          ? null
          : (_) => _teams.selectTeam(item.id, widget.today),
    );
  }

  Widget _teamBannerCard(BuildContext context, TeamDetail detail) {
    final colors = context.palette;
    final team = detail.team;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            team.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            team.isOwner
                                ? dtr('队长', 'Leader', 'リーダー', '대장')
                                : dtr('队员', 'Member', 'メンバー', '대원'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (team.motto.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        team.motto,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              InkWell(
                key: const Key('team-copy-invite'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _copyCode(team.inviteCode),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        dtr(
                          '邀请码 ${team.inviteCode}',
                          'Code ${team.inviteCode}',
                          '招待コード ${team.inviteCode}',
                          '초대 코드 ${team.inviteCode}',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.copy_rounded, size: 14),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                tooltip: dtr('小队操作', 'Squad actions', '小隊メニュー', '소대 메뉴'),
                onSelected: (action) async {
                  if (action == 'edit') {
                    await _openCreateTeam(team);
                  } else if (action == 'rotate') {
                    await _teams.rotateInviteCode(team.id, widget.today);
                  } else if (action == 'leave') {
                    await _teams.leaveOrDeleteTeam(
                      team.id,
                      isDelete: false,
                      day: widget.today,
                    );
                  } else if (action == 'delete') {
                    await _teams.leaveOrDeleteTeam(
                      team.id,
                      isDelete: true,
                      day: widget.today,
                    );
                  }
                },
                itemBuilder: (_) => [
                  if (team.isOwner) ...[
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(
                        dtr(
                          '编辑队名与口号',
                          'Edit name & motto',
                          '名前とスローガンを編集',
                          '소대 이름 및 구호 편집',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'rotate',
                      child: Text(
                        dtr(
                          '刷新邀请码',
                          'Reset invite code',
                          '招待コードを再発行',
                          '초대 코드 재발급',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        dtr('解散小队', 'Disband squad', '小隊を解散', '소대 해산'),
                        style: const TextStyle(color: Color(0xffb84239)),
                      ),
                    ),
                  ] else
                    PopupMenuItem(
                      value: 'leave',
                      child: Text(
                        dtr('退出小队', 'Leave squad', '小隊を退出', '소대 나가기'),
                        style: const TextStyle(color: Color(0xffb84239)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final member in detail.members)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        member.isOwner
                            ? Icons.star_rounded
                            : Icons.person_outline_rounded,
                        size: 14,
                        color: member.isOwner
                            ? const Color(0xffc58a24)
                            : context.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        member.displayName,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      if (team.isOwner && !member.isOwner) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: _teams.busy
                              ? null
                              : () => _teams.removeMember(
                                  team.id,
                                  member.userId,
                                  widget.today,
                                ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: context.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _subTabs(BuildContext context, TeamDetail detail) {
    final unlocked = detail.team.unlockedRewardCount;
    Widget tabBtn(String id, String label) {
      final active = _tab == id;
      final colors = context.palette;
      return InkWell(
        key: Key('team-tab-$id'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _tab = id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? colors.primaryContainer : colors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? colors.primary.withValues(alpha: 0.4) : colors.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              color: active ? colors.onPrimaryContainer : colors.onSurface,
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        tabBtn(
          'habits',
          dtr(
            '结伴打卡（${detail.habits.length}）',
            'Habits (${detail.habits.length})',
            '習慣（${detail.habits.length}）',
            '함께 습관 (${detail.habits.length})',
          ),
        ),
        tabBtn(
          'projects',
          dtr(
            '协作项目（${detail.projects.length}）',
            'Projects (${detail.projects.length})',
            'プロジェクト（${detail.projects.length}）',
            '협업 프로젝트 (${detail.projects.length})',
          ),
        ),
        tabBtn(
          'tasks',
          dtr(
            '一起做（${detail.team.pendingTaskCount} 待办）',
            'Shared Tasks (${detail.team.pendingTaskCount} open)',
            '共有タスク（${detail.team.pendingTaskCount} 未完了）',
            '함께 할 일 (${detail.team.pendingTaskCount} 대기)',
          ),
        ),
        tabBtn(
          'rewards',
          unlocked > 0
              ? dtr(
                  '🎁 共同心愿（$unlocked 待兑）',
                  '🎁 Squad Wishes ($unlocked ready)',
                  '🎁 共同ご褒美（$unlocked 達成）',
                  '🎁 공동 소원 ($unlocked 대기)',
                )
              : dtr(
                  '🎁 共同心愿（${detail.rewards.length}）',
                  '🎁 Squad Wishes (${detail.rewards.length})',
                  '🎁 共同ご褒美（${detail.rewards.length}）',
                  '🎁 공동 소원 (${detail.rewards.length})',
                ),
        ),
        tabBtn(
          'echoes',
          dtr(
            '回响动态（${detail.echoes.length}）',
            'Activity (${detail.echoes.length})',
            'エコー動態（${detail.echoes.length}）',
            '메아리 소식 (${detail.echoes.length})',
          ),
        ),
      ],
    );
  }

  Widget _habitsSection(BuildContext context, TeamDetail detail) {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              dtr(
                '今日 ${detail.team.checkedInTodayCount} / ${detail.team.memberCount} 人已点亮 · 仅当天打卡，不可取消',
                '${detail.team.checkedInTodayCount} / ${detail.team.memberCount} lit today · Same-day only, permanent',
                '今日 ${detail.team.checkedInTodayCount} / ${detail.team.memberCount} 人が達成 · 当日のみ（取消不可）',
                '오늘 ${detail.team.checkedInTodayCount} / ${detail.team.memberCount}명 달성 · 당일만 가능, 취소 불가',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Spacer(),
            OutlinedButton.icon(
              key: const Key('team-add-habit'),
              onPressed: _teams.busy ? null : () => _openCreateHabit(detail.team.id),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                dtr('新建组队习惯', 'New Squad Habit', '小隊習慣を作成', '새 소대 습관'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (detail.habits.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              dtr(
                '还没有组队习惯。新建一个共同想坚持的小习惯，每天和搭子一起点亮吧。',
                'No squad habits yet. Start a small daily habit to check in together with your teammates.',
                '小隊の習慣はまだありません。みんなで続けたい習慣を作って毎日一緒に灯しましょう。',
                '아직 소대 습관이 없습니다. 함께 이어가고 싶은 작은 습관을 만들어 매일 같이 밝혀 보세요.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final habit in detail.habits) ...[
            _teamHabitCard(context, detail, habit),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _teamHabitCard(
    BuildContext context,
    TeamDetail detail,
    TeamHabit habit,
  ) {
    final colors = context.palette;
    final accent = habitAccentColor(habit.color, colors.brightness);
    final canDelete = detail.team.isOwner || habit.createdBy == _myUserId;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (habit.note.isNotEmpty)
                      Text(
                        habit.note,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (habit.myCheckedToday)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    dtr(
                      '✓ 今日已打卡',
                      '✓ Checked Today',
                      '✓ 今日達成済み',
                      '✓ 오늘 체크인 완료',
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                )
              else
                FilledButton(
                  key: Key('team-checkin-${habit.id}'),
                  style: FilledButton.styleFrom(backgroundColor: accent),
                  onPressed: _teams.busy
                      ? null
                      : () => _teams.checkInHabit(
                          detail.team.id,
                          habit.id,
                          widget.today,
                        ),
                  child: Text(dtr('一键打卡', 'Check in', '記録する', '체크인')),
                ),
              if (canDelete)
                IconButton(
                  tooltip: dtr('删除习惯', 'Delete habit', '習慣を削除', '습관 삭제'),
                  onPressed: _teams.busy
                      ? null
                      : () => _teams.deleteHabit(
                          detail.team.id,
                          habit.id,
                          widget.today,
                        ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: context.muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            dtr(
              '今日点亮 ${habit.todayCheckins.length} / ${detail.team.memberCount} 人 · 小队累计 ${habit.totalCheckins} 人次 · 我累计 ${habit.myTotalDays} 天',
              'Today ${habit.todayCheckins.length} / ${detail.team.memberCount} · Squad total ${habit.totalCheckins} · Mine ${habit.myTotalDays}d',
              '今日 ${habit.todayCheckins.length} / ${detail.team.memberCount} 人達成 · 小隊累計 ${habit.totalCheckins} 回 · 自分 ${habit.myTotalDays} 日',
              '오늘 ${habit.todayCheckins.length} / ${detail.team.memberCount}명 달성 · 소대 누적 ${habit.totalCheckins}회 · 내 누적 ${habit.myTotalDays}일',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (habit.todayCheckins.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final checkin in habit.todayCheckins)
                  _checkinEchoChip(context, detail.team.id, habit.id, checkin, accent),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _checkinEchoChip(
    BuildContext context,
    String teamId,
    String habitId,
    TeamHabitCheckin checkin,
    Color accent,
  ) {
    final isMe = checkin.userId == _myUserId;
    final canEcho = !isMe && !checkin.echoedByMe && !_teams.busy;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            checkin.displayName,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 8),
          if (isMe)
            Text(
              checkin.echoCount > 0
                  ? '✨ ${checkin.echoCount}'
                  : dtr('已点亮', 'Lit', '達成済み', '달성'),
              style: TextStyle(fontSize: 11.5, color: context.muted),
            )
          else
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: canEcho
                  ? () => _teams.echoCheckin(
                      teamId,
                      habitId,
                      targetUserId: checkin.userId,
                      day: widget.today,
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                child: Text(
                  checkin.echoedByMe
                      ? dtr(
                          '✨ 已给回响 (${checkin.echoCount})',
                          '✨ Echoed (${checkin.echoCount})',
                          '✨ エコー済み (${checkin.echoCount})',
                          '✨ 메아리 보냄 (${checkin.echoCount})',
                        )
                      : dtr(
                          '✨ 给个回响${checkin.echoCount > 0 ? ' (${checkin.echoCount})' : ''}',
                          '✨ Echo${checkin.echoCount > 0 ? ' (${checkin.echoCount})' : ''}',
                          '✨ エコーを送る${checkin.echoCount > 0 ? ' (${checkin.echoCount})' : ''}',
                          '✨ 메아리 보내기${checkin.echoCount > 0 ? ' (${checkin.echoCount})' : ''}',
                        ),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: checkin.echoedByMe
                        ? const Color(0xffb57f24)
                        : accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tasksSection(BuildContext context, TeamDetail detail) {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('team-quick-task'),
                  controller: _quickTaskCtrl,
                  decoration: InputDecoration(
                    hintText: dtr(
                      '添加一件小队共同任务，回车保存…',
                      'Add a shared squad task, press Enter to save…',
                      '小隊の共有タスクを追加（Enterで保存）…',
                      '소대 공동 할 일을 추가하고 Enter로 저장…',
                    ),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  onSubmitted: (_) => _quickAddTask(detail.team.id),
                ),
              ),
              FilterChip(
                label: Text(
                  dtr('我来认领', 'Claim', '自分が担当', '내가 맡기'),
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _quickAssignToMe,
                onSelected: (v) => setState(() => _quickAssignToMe = v),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('team-quick-task-submit'),
                onPressed: _teams.busy
                    ? null
                    : () => _quickAddTask(detail.team.id),
                child: Text(dtr('添加', 'Add', '追加', '추가')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (detail.tasks.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              dtr(
                '还没有共享任务。把需要分工完成的事项写下来，谁认领了就会同步显示在自己的「今天」页。',
                'No shared tasks yet. Add items to collaborate on—claimed tasks appear right on each member’s Today page.',
                '共有タスクはまだありません。分担したいことを追加すると、担当者の「今日」ページにも表示されます。',
                '아직 공유 할 일이 없습니다. 함께 처리할 일을 적어 두면 맡은 멤버의 「오늘」 페이지에 함께 표시됩니다.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final task in detail.tasks) ...[
            _teamTaskRow(context, detail, task),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _teamTaskRow(BuildContext context, TeamDetail detail, TeamTask task) {
    final colors = context.palette;
    final assignedToMe = task.assigneeUserId == _myUserId;
    final canDelete = detail.team.isOwner || task.createdBy == _myUserId;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Checkbox(
            key: Key('team-task-check-${task.id}'),
            value: task.isDone,
            onChanged: _teams.busy
                ? null
                : (v) => _teams.updateTask(
                    detail.team.id,
                    task.id,
                    status: (v ?? false) ? 'done' : 'todo',
                    day: widget.today,
                  ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: TextStyle(
                    fontSize: 14.5,
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                    color: task.isDone ? context.muted : colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  children: [
                    if (task.projectTitle != null)
                      Text(
                        dtr(
                          '项目：${task.projectTitle}',
                          'Project: ${task.projectTitle}',
                          'プロジェクト：${task.projectTitle}',
                          '프로젝트: ${task.projectTitle}',
                        ),
                        style: TextStyle(fontSize: 12, color: colors.primary),
                      ),
                    if (task.stageTitle.isNotEmpty)
                      Text(
                        task.stageTitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (task.isDoing)
                      Text(
                        dtr('进行中', 'Doing', '進行中', '진행 중'),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (task.assigneeName != null)
                      Text(
                        dtr(
                          '认领：${task.assigneeName}',
                          'Claimed: ${task.assigneeName}',
                          '担当：${task.assigneeName}',
                          '담당: ${task.assigneeName}',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (task.isDone && task.completedByName != null)
                      Text(
                        dtr(
                          '已完成 · ${task.completedByName}',
                          'Done · ${task.completedByName}',
                          '完了 · ${task.completedByName}',
                          '완료 · ${task.completedByName}',
                        ),
                        style: TextStyle(fontSize: 12, color: colors.primary),
                      ),
                    if (task.dueOn != null)
                      Text(
                        dtr(
                          '截止 ${task.dueOn!}',
                          'Due ${task.dueOn!}',
                          '期限 ${task.dueOn!}',
                          '마감 ${task.dueOn!}',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    else if (task.scheduledOn != null)
                      Text(
                        task.scheduledOn!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!task.isDone) ...[
            TextButton(
              onPressed: _teams.busy
                  ? null
                  : () => _teams.updateTask(
                      detail.team.id,
                      task.id,
                      status: task.isDoing ? 'todo' : 'doing',
                      day: widget.today,
                    ),
              child: Text(
                task.isDoing
                    ? dtr('暂停', 'Pause', '一時停止', '일시 중지')
                    : dtr('开始做', 'Start', '着手する', '시작'),
              ),
            ),
            TextButton(
              onPressed: _teams.busy
                  ? null
                  : () => _teams.updateTask(
                      detail.team.id,
                      task.id,
                      claim: !assignedToMe,
                      unclaim: assignedToMe,
                      day: widget.today,
                    ),
              child: Text(
                assignedToMe
                    ? dtr('取消认领', 'Unclaim', '担当を外す', '맡기 취소')
                    : dtr('我来认领', 'Claim', '自分が担当', '내가 맡기'),
              ),
            ),
          ],
          if (canDelete)
            IconButton(
              tooltip: dtr('删除任务', 'Delete task', 'タスクを削除', '할 일 삭제'),
              onPressed: _teams.busy
                  ? null
                  : () => _teams.deleteTask(
                      detail.team.id,
                      task.id,
                      widget.today,
                    ),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: context.muted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _rewardsSection(BuildContext context, TeamDetail detail) {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              dtr(
                '全队一起攒进度，达成后兑现共同心愿',
                'Build progress as a squad and redeem shared wishes together',
                '小隊みんなで進捗を貯めて、共同ご褒美を叶えましょう',
                '소대원이 함께 진행도를 모아 목표 달성 후 공동 소원을 실현하세요',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Spacer(),
            OutlinedButton.icon(
              key: const Key('team-add-reward'),
              onPressed: _teams.busy ? null : () => _openCreateReward(detail),
              icon: const Icon(Icons.card_giftcard_rounded, size: 17),
              label: Text(
                dtr('设定小队心愿', 'Add Squad Wish', '小隊ご褒美を設定', '소대 소원 설정'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (detail.rewards.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              dtr(
                '还没有小队共同心愿。比如“全队累计点亮 30 人次 → 周末一起去吃顿火锅”。',
                'No squad wishes yet—e.g. “30 total squad check-ins → Weekend hotpot together”.',
                '共同ご褒美はまだありません（例：「小隊累計30回達成 → 週末みんなで鍋パーティー」）。',
                '아직 소대 공동 소원이 없습니다. 예: "소대 누적 30회 달성 → 주말에 다 같이 훠궈 먹기".',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final reward in detail.rewards) ...[
            _teamRewardCard(context, detail, reward),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _teamRewardCard(
    BuildContext context,
    TeamDetail detail,
    TeamReward reward,
  ) {
    final colors = context.palette;
    const amber = Color(0xffb57f24);
    final canDelete = detail.team.isOwner || reward.createdBy == _myUserId;
    final targetLabel = reward.targetKind == 'tasks_done'
        ? dtr(
            '共享任务已完成 ${reward.currentCount} / ${reward.targetCount} 件',
            'Shared tasks done: ${reward.currentCount} / ${reward.targetCount}',
            '共有タスク完了 ${reward.currentCount} / ${reward.targetCount} 件',
            '공유 할 일 완료 ${reward.currentCount} / ${reward.targetCount}개',
          )
        : dtr(
            '全队累计点亮 ${reward.currentCount} / ${reward.targetCount} 人次',
            'Total squad check-ins: ${reward.currentCount} / ${reward.targetCount}',
            '小隊累計達成 ${reward.currentCount} / ${reward.targetCount} 回',
            '소대 누적 달성 ${reward.currentCount} / ${reward.targetCount}회',
          );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: reward.unlocked && !reward.isRedeemed
            ? amber.withValues(alpha: 0.11)
            : colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: reward.unlocked && !reward.isRedeemed
              ? amber.withValues(alpha: 0.5)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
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
                            color: reward.isRedeemed
                                ? const Color(0xff4d7c60).withValues(alpha: 0.15)
                                : amber.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            reward.isRedeemed
                                ? dtr(
                                    '已兑现 · ${reward.redeemedOn ?? ''}',
                                    'Redeemed · ${reward.redeemedOn ?? ''}',
                                    '交換済み · ${reward.redeemedOn ?? ''}',
                                    '교환 완료 · ${reward.redeemedOn ?? ''}',
                                  )
                                : reward.unlocked
                                ? dtr(
                                    '✨ 已达成可兑现',
                                    '✨ Ready to Redeem',
                                    '✨ 達成・交換可能',
                                    '✨ 달성 · 교환 가능',
                                  )
                                : dtr(
                                    '🎁 共同心愿',
                                    '🎁 Squad Wish',
                                    '🎁 共同ご褒美',
                                    '🎁 공동 소원',
                                  ),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: reward.isRedeemed
                                  ? const Color(0xff4d7c60)
                                  : amber,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            reward.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      targetLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (reward.note.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        reward.isRedeemed ? '“${reward.note}”' : reward.note,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (!reward.isRedeemed && reward.unlocked)
                FilledButton(
                  key: Key('team-redeem-${reward.id}'),
                  style: FilledButton.styleFrom(backgroundColor: amber),
                  onPressed: _teams.busy
                      ? null
                      : () => _openRedeemReward(detail.team.id, reward),
                  child: Text(
                    dtr('✨ 兑现心愿', '✨ Redeem Wish', '✨ ご褒美を交換', '✨ 소원 실현'),
                  ),
                ),
              if (canDelete)
                IconButton(
                  tooltip: dtr('删除心愿', 'Delete wish', 'ご褒美を削除', '소원 삭제'),
                  onPressed: _teams.busy
                      ? null
                      : () => _teams.deleteReward(
                          detail.team.id,
                          reward.id,
                          widget.today,
                        ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: context.muted,
                  ),
                ),
            ],
          ),
          if (!reward.isRedeemed) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: reward.ratio,
                minHeight: 6,
                backgroundColor: colors.surfaceContainerLow,
                valueColor: const AlwaysStoppedAnimation(amber),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _echoesSection(BuildContext context, TeamDetail detail) {
    final colors = context.palette;
    if (detail.echoes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Text(
          dtr(
            '小队还没有动态。点亮一次打卡或完成一件任务，这里就会留下共同回响。',
            'No squad activity yet. Check in or finish a task to leave your first shared echo.',
            '小隊の動態はまだありません。習慣の記録やタスク完了で共同エコーが残ります。',
            '아직 소대 소식이 없습니다. 체크인하거나 할 일을 완료하면 이곳에 함께한 메아리가 남습니다.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < detail.echoes.length; i++) ...[
            if (i > 0) const Divider(height: 18),
            Row(
              children: [
                Icon(
                  switch (detail.echoes[i].kind) {
                    'checkin' => Icons.wb_sunny_outlined,
                    'echo' => Icons.auto_awesome_rounded,
                    'task_done' => Icons.check_circle_outline_rounded,
                    'reward_redeemed' => Icons.card_giftcard_rounded,
                    _ => Icons.group_add_outlined,
                  },
                  size: 17,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${detail.echoes[i].actorName} ${detail.echoes[i].message}',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TeamFormDialog extends StatefulWidget {
  final TeamController teams;
  final String today;
  final TeamSummary? editing;

  const _TeamFormDialog({
    required this.teams,
    required this.today,
    this.editing,
  });

  @override
  State<_TeamFormDialog> createState() => _TeamFormDialogState();
}

class _TeamFormDialogState extends State<_TeamFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _motto;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.editing?.name ?? '');
    _motto = TextEditingController(text: widget.editing?.motto ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _motto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    return AlertDialog(
      title: Text(
        editing == null
            ? dtr('新建回响小队', 'New Echo Squad', 'エコー小隊を作成', '새 메아리 소대')
            : dtr('编辑小队信息', 'Edit Squad Info', '小隊情報を編集', '소대 정보 편집'),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('team-name-field'),
              controller: _name,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: dtr('小队名称', 'Squad name', '小隊名', '소대 이름'),
                hintText: dtr(
                  '例如：早起喝水小分队、周末露营组',
                  'e.g. Morning Hydration Crew, Weekend Campers',
                  '例：早起き白湯チーム、週末キャンプ組',
                  '예: 아침 물 한 잔 소대, 주말 캠핑 모임',
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _motto,
              maxLength: 200,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: dtr(
                  '小队口号（可选）',
                  'Squad motto (optional)',
                  'スローガン（任意）',
                  '소대 구호 (선택)',
                ),
                hintText: dtr(
                  '写一句温暖的共同约定',
                  'A warm shared promise',
                  '温かい共通の約束をひとこと',
                  '따뜻한 공동 다짐 한마디',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
        ),
        FilledButton(
          key: const Key('team-save-btn'),
          onPressed: () async {
            final ok = editing == null
                ? await widget.teams.createTeam(
                    name: _name.text,
                    motto: _motto.text,
                    day: widget.today,
                  )
                : await widget.teams.updateTeam(
                    editing.id,
                    name: _name.text,
                    motto: _motto.text,
                    day: widget.today,
                  );
            if (ok && context.mounted) Navigator.of(context).pop();
          },
          child: Text(dtr('保存', 'Save', '保存', '저장')),
        ),
      ],
    );
  }
}

class _JoinTeamDialog extends StatefulWidget {
  final TeamController teams;
  final String today;

  const _JoinTeamDialog({required this.teams, required this.today});

  @override
  State<_JoinTeamDialog> createState() => _JoinTeamDialogState();
}

class _JoinTeamDialogState extends State<_JoinTeamDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        dtr(
          '输入邀请码加入小队',
          'Join Squad with Invite Code',
          '招待コードで小隊に参加',
          '초대 코드로 소대 참여',
        ),
      ),
      content: SizedBox(
        width: 340,
        child: TextField(
          key: const Key('team-join-code-field'),
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: dtr(
              '6 位小队邀请码',
              '6-character invite code',
              '6桁の小隊招待コード',
              '6자리 소대 초대 코드',
            ),
            hintText: dtr('例如：E7K9M2', 'e.g. E7K9M2', '例：E7K9M2', '예: E7K9M2'),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
        ),
        FilledButton(
          key: const Key('team-join-submit'),
          onPressed: () async {
            final ok = await widget.teams.joinTeam(
              inviteCode: _code.text,
              day: widget.today,
            );
            if (ok && context.mounted) Navigator.of(context).pop();
          },
          child: Text(dtr('加入小队', 'Join Squad', '小隊に参加', '소대 참여')),
        ),
      ],
    );
  }
}

class _TeamHabitDialog extends StatefulWidget {
  final TeamController teams;
  final String teamId;
  final String today;

  const _TeamHabitDialog({
    required this.teams,
    required this.teamId,
    required this.today,
  });

  @override
  State<_TeamHabitDialog> createState() => _TeamHabitDialogState();
}

class _TeamHabitDialogState extends State<_TeamHabitDialog> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  String _color = 'sage';

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        dtr('新建组队习惯', 'New Squad Habit', '小隊習慣を作成', '새 소대 습관'),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('team-habit-title'),
              controller: _title,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: dtr('习惯名称', 'Habit name', '習慣の名前', '습관 이름'),
                hintText: dtr(
                  '例如：早起喝温水、每天背 20 个单词',
                  'e.g. Morning warm water, Learn 20 words daily',
                  '例：朝白湯を飲む、毎日英単語を20個覚える',
                  '예: 아침 따뜻한 물 마시기, 매일 영단어 20개',
                ),
              ),
            ),
            TextField(
              controller: _note,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: dtr(
                  '说明（可选）',
                  'Note (optional)',
                  '説明（任意）',
                  '설명 (선택)',
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final c in habitColors)
                  ChoiceChip(
                    selected: _color == c,
                    label: Text(localizedHabitColorLabel(c)),
                    onSelected: (_) => setState(() => _color = c),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
        ),
        FilledButton(
          key: const Key('team-habit-save'),
          onPressed: () async {
            final ok = await widget.teams.createHabit(
              widget.teamId,
              title: _title.text,
              note: _note.text,
              color: _color,
              day: widget.today,
            );
            if (ok && context.mounted) Navigator.of(context).pop();
          },
          child: Text(dtr('添加', 'Add', '追加', '추가')),
        ),
      ],
    );
  }
}

class _TeamRewardDialog extends StatefulWidget {
  final TeamController teams;
  final TeamDetail detail;
  final String today;

  const _TeamRewardDialog({
    required this.teams,
    required this.detail,
    required this.today,
  });

  @override
  State<_TeamRewardDialog> createState() => _TeamRewardDialogState();
}

class _TeamRewardDialogState extends State<_TeamRewardDialog> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _target = TextEditingController(text: '20');
  String _kind = 'habit_checkins';
  String? _habitId;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        dtr(
          '设定小队共同心愿',
          'Add Squad Shared Wish',
          '小隊の共同ご褒美を設定',
          '소대 공동 소원 설정',
        ),
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  selected: _kind == 'habit_checkins',
                  label: Text(
                    dtr(
                      '全队累计打卡人次',
                      'Total squad check-ins',
                      '小隊の累計達成回数',
                      '소대 누적 체크인 횟수',
                    ),
                  ),
                  onSelected: (_) => setState(() => _kind = 'habit_checkins'),
                ),
                ChoiceChip(
                  selected: _kind == 'tasks_done',
                  label: Text(
                    dtr(
                      '共享任务完成件数',
                      'Completed shared tasks',
                      '共有タスクの完了数',
                      '공유 할 일 완료 개수',
                    ),
                  ),
                  onSelected: (_) => setState(() {
                    _kind = 'tasks_done';
                    _habitId = null;
                  }),
                ),
              ],
            ),
            if (_kind == 'habit_checkins' && widget.detail.habits.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: _habitId,
                decoration: InputDecoration(
                  labelText: dtr('统计范围', 'Scope', '集計対象', '집계 범위'),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      dtr(
                        '全队全部组队习惯',
                        'All squad habits',
                        '小隊のすべての習慣',
                        '소대 전체 습관',
                      ),
                    ),
                  ),
                  for (final h in widget.detail.habits)
                    DropdownMenuItem<String?>(
                      value: h.id,
                      child: Text(h.title),
                    ),
                ],
                onChanged: (v) => setState(() => _habitId = v),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              key: const Key('team-reward-target'),
              controller: _target,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: _kind == 'tasks_done'
                    ? dtr(
                        '目标完成任务件数',
                        'Target completed tasks',
                        '目標完了タスク数',
                        '목표 완료 할 일 수',
                      )
                    : dtr(
                        '目标累计打卡人次',
                        'Target total check-ins',
                        '目標累計達成回数',
                        '목표 누적 체크인 횟수',
                      ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('team-reward-title'),
              controller: _title,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: dtr(
                  '达成后一起兑现什么心愿？',
                  'What shared wish will you redeem?',
                  '達成したらみんなで何を叶えますか？',
                  '달성 후 함께 어떤 소원을 이룰까요?',
                ),
                hintText: dtr(
                  '例如：周末一起去吃顿火锅',
                  'e.g. Weekend hotpot together',
                  '例：週末みんなで鍋を食べに行く',
                  '예: 주말에 다 같이 훠궈 먹으러 가기',
                ),
              ),
            ),
            TextField(
              controller: _note,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: dtr(
                  '备注（可选）',
                  'Note (optional)',
                  'メモ（任意）',
                  '메모 (선택)',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
        ),
        FilledButton(
          key: const Key('team-reward-save'),
          onPressed: () async {
            final count = int.tryParse(_target.text.trim()) ?? 0;
            final ok = await widget.teams.createReward(
              widget.detail.team.id,
              title: _title.text,
              note: _note.text,
              targetKind: _kind,
              habitId: _kind == 'habit_checkins' ? _habitId : null,
              targetCount: count,
              day: widget.today,
            );
            if (ok && context.mounted) Navigator.of(context).pop();
          },
          child: Text(dtr('保存心愿', 'Save Wish', 'ご褒美を保存', '소원 저장')),
        ),
      ],
    );
  }
}

class _RedeemTeamRewardDialog extends StatefulWidget {
  final TeamController teams;
  final String teamId;
  final TeamReward reward;
  final String today;

  const _RedeemTeamRewardDialog({
    required this.teams,
    required this.teamId,
    required this.reward,
    required this.today,
  });

  @override
  State<_RedeemTeamRewardDialog> createState() =>
      _RedeemTeamRewardDialogState();
}

class _RedeemTeamRewardDialogState extends State<_RedeemTeamRewardDialog> {
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    _note = TextEditingController(text: widget.reward.note);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        dtr(
          '✨ 兑现小队共同心愿',
          '✨ Redeem Squad Wish',
          '✨ 小隊の共同ご褒美を交換',
          '✨ 소대 공동 소원 실현',
        ),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.reward.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: dtr(
                  '留一句全队兑现感言（可选）',
                  'Shared redemption note (optional)',
                  '交換のひとこと記念（任意）',
                  '함께 남기는 실현 소감 (선택)',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(dtr('稍后再兑', 'Later', 'あとで交換', '나중에 교환')),
        ),
        FilledButton(
          key: const Key('team-redeem-confirm'),
          onPressed: () async {
            final ok = await widget.teams.redeemReward(
              widget.teamId,
              widget.reward.id,
              day: widget.today,
              note: _note.text,
            );
            if (ok && context.mounted) Navigator.of(context).pop();
          },
          child: Text(dtr('确认兑现', 'Confirm Redeem', '交換を確定', '교환 확인')),
        ),
      ],
    );
  }
}
