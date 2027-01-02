import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/hall.dart';
import '../domain/planner.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'habits_page.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

/// Public Habit Hall panel rendered inside the Desktop Habits page.
class HabitHallPanel extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final VoidCallback onPublishPublic;
  final VoidCallback onOpenAccount;

  const HabitHallPanel({
    super.key,
    required this.controller,
    required this.today,
    required this.onPublishPublic,
    required this.onOpenAccount,
  });

  @override
  State<HabitHallPanel> createState() => _HabitHallPanelState();
}

class _HabitHallPanelState extends State<HabitHallPanel> {
  String _category = '';
  String _sortBy = 'active';
  bool _joinedOnly = false;
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_reload());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    await widget.controller.hall.refreshHall(
      day: widget.today,
      category: _category,
      query: _search.text,
      sort: _sortBy,
      joinedOnly: _joinedOnly,
    );
    if (widget.controller.isLoggedIn) {
      await widget.controller.hall.refreshMine(widget.today);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      unawaited(
        widget.controller.hall.refreshHall(
          day: widget.today,
          category: _category,
          query: _search.text,
          sort: _sortBy,
          joinedOnly: _joinedOnly,
        ),
      );
    });
  }

  Future<void> _openWall(PublicHabitSummary item) async {
    final detail = await widget.controller.hall.openDetail(
      item.id,
      widget.today,
    );
    if (!mounted || detail == null) return;
    await showJournalDialog<void>(
      context: context,
      reduceMotion: widget.controller.state.settings.reduceMotion,
      builder: (dialogContext) => _HallDetailDialog(
        controller: widget.controller,
        habitId: item.id,
        today: widget.today,
        onOpenAccount: () {
          Navigator.of(dialogContext).pop();
          widget.onOpenAccount();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hall = widget.controller.hall;
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: Listenable.merge([hall, appLangNotifier]),
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _catChip(context, '', dtr('全部', 'All', 'すべて', '전체')),
                for (final c in hallCategories)
                  _catChip(context, c, localizedHallCategoryLabel(c)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: TextField(
                      key: const Key('hall-search-input'),
                      controller: _search,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        hintText: dtr(
                          '搜索公开打卡，例如：早起、背单词、跑步…',
                          'Search public habits, e.g. morning, vocab, running…',
                          '公開習慣を検索（例：早起き、英単語、ランニング…）',
                          '공개 습관 검색 (예: 아침 기상, 영단어, 러닝…)',
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: hall.loading ? null : _reload,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(dtr('刷新', 'Refresh', '更新', '새로고침')),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('hall-publish-btn'),
                  onPressed: hall.busy
                      ? null
                      : widget.controller.isLoggedIn
                      ? widget.onPublishPublic
                      : widget.onOpenAccount,
                  icon: const Icon(Icons.public_rounded, size: 16),
                  label: Text(
                    widget.controller.isLoggedIn
                        ? dtr(
                            '发起公开打卡',
                            'Start Public Habit',
                            '公開習慣を始める',
                            '공개 습관 시작',
                          )
                        : dtr(
                            '登录后发起',
                            'Sign in to start',
                            'ログインして作成',
                            '로그인 후 시작',
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final entry in [
                  ('active', dtr('今日活跃', 'Active Today', '今日アクティブ', '오늘 활발')),
                  ('members', dtr('参与最多', 'Most Joined', '参加者順', '참여자 많은 순')),
                  ('newest', dtr('最新发布', 'Newest', '新着順', '최신순')),
                ])
                  ChoiceChip(
                    label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                    selected: _sortBy == entry.$1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      if (_sortBy == entry.$1) return;
                      setState(() => _sortBy = entry.$1);
                      unawaited(_reload());
                    },
                  ),
                if (widget.controller.isLoggedIn)
                  FilterChip(
                    label: Text(
                      dtr('只看我已加入', 'Joined only', '参加中のみ', '내가 참여한 습관만'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _joinedOnly,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) {
                      setState(() => _joinedOnly = v);
                      unawaited(_reload());
                    },
                  ),
              ],
            ),
            if (!widget.controller.isLoggedIn) ...[
              const SizedBox(height: 12),
              Paper(
                shadow: false,
                color: colors.primaryContainer.withValues(alpha: .55),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        dtr(
                          '当前以游客身份浏览大厅；登录后即可一键加入公开打卡，或发起公开打卡与大家一起坚持。',
                          'Browsing Habit Hall as a guest. Sign in to join public habits or start one together with others.',
                          'ゲストとしてホールを閲覧中です。ログインすると公開習慣への参加や作成ができます。',
                          '현재 게스트로 홀을 둘러보고 있습니다. 로그인하면 공개 습관에 참여하거나 직접 개설해 함께 실천할 수 있습니다.',
                        ),
                        style: TextStyle(fontSize: 12.5, color: colors.onSurface),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onOpenAccount,
                      child: Text(
                        dtr('登录账号 →', 'Sign in →', 'ログイン →', '로그인 →'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (hall.error != null) ...[
              const SizedBox(height: 10),
              Text(
                hall.error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 13,
                ),
              ),
            ],
            if (hall.notice != null) ...[
              const SizedBox(height: 8),
              Text(
                hall.notice!,
                style: TextStyle(color: colors.primary, fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),
            if (hall.loading && hall.hallItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 42),
                child: Center(
                  child: Text(
                    dtr(
                      '正在逛打卡大厅…',
                      'Loading Habit Hall…',
                      'ハビットホールを読み込み中…',
                      '습관 홀을 불러오는 중…',
                    ),
                  ),
                ),
              )
            else if (hall.hallItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 34),
                child: Column(
                  children: [
                    AnimatedSproutLogo(
                      reduceMotion:
                          widget.controller.state.settings.reduceMotion,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      dtr(
                        '大厅里暂时还没有这类公开打卡',
                        'No public habits found here yet',
                        'この条件の公開習慣はまだありません',
                        '아직 해당하는 공개 습관이 없습니다',
                      ),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dtr(
                        '发起第一个公开打卡，让同频伙伴一起点亮每天的小坚持吧。',
                        'Start the first public habit and invite kindred spirits to check in together.',
                        '最初の公開習慣を始めて、仲間と一緒に毎日の小さな継続を灯しましょう。',
                        '첫 공개 습관을 시작해 결이 맞는 동료들과 매일 작은 실천을 밝혀 보세요.',
                      ),
                      style: TextStyle(color: context.muted),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final item in hall.hallItems)
                    SizedBox(
                      width: 340,
                      child: _HallCard(
                        item: item,
                        dark: dark,
                        busy: hall.busy,
                        onJoin: () {
                          if (!widget.controller.isLoggedIn) {
                            widget.onOpenAccount();
                            return;
                          }
                          unawaited(hall.joinHabit(item.id, widget.today));
                        },
                        onCheckIn: () {
                          if (!widget.controller.isLoggedIn) {
                            widget.onOpenAccount();
                            return;
                          }
                          unawaited(hall.checkIn(item.id, widget.today));
                        },
                        onOpenWall: () => unawaited(_openWall(item)),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _catChip(BuildContext context, String value, String label) {
    final colors = context.palette;
    final selected = _category == value;
    return InkWell(
      key: Key('hall-cat-${value.isEmpty ? 'all' : value}'),
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        if (_category == value) return;
        setState(() => _category = value);
        unawaited(
          widget.controller.hall.refreshHall(
            day: widget.today,
            category: value,
            query: _search.text,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.primaryContainer : colors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? colors.primary.withValues(alpha: .5)
                : colors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            color: selected ? colors.onPrimaryContainer : colors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _HallCard extends StatelessWidget {
  final PublicHabitSummary item;
  final bool dark;
  final bool busy;
  final VoidCallback onJoin;
  final VoidCallback onCheckIn;
  final VoidCallback onOpenWall;

  const _HallCard({
    required this.item,
    required this.dark,
    required this.busy,
    required this.onJoin,
    required this.onCheckIn,
    required this.onOpenWall,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final accent = habitAccentColor(item.color, colors.brightness);
    final ownerName = localizedHallDisplayName(
      item.ownerNickname,
      item.ownerUsername,
    );
    return Paper(
      key: Key('hall-card-${item.id}'),
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(
                  localizedHallCategoryLabel(item.category),
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
              ),
              if (item.joined) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? .22 : .12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.isOwner
                        ? dtr('我发起的', 'Started by me', '自分が作成', '내가 시작함')
                        : dtr('已加入', 'Joined', '参加中', '참여 중'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                localizedHallCapacityText(item.memberCount, item.maxMembers),
                style: TextStyle(fontSize: 11.5, color: context.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              item.note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: context.muted, height: 1.4),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                dtr(
                  '发起人：$ownerName',
                  'By: $ownerName',
                  '作成者：$ownerName',
                  '개설자: $ownerName',
                ),
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
              Text(
                dtr(
                  '今日 ${item.checkedInTodayCount} 人点亮',
                  '${item.checkedInTodayCount} lit today',
                  '今日 ${item.checkedInTodayCount} 人が達成',
                  '오늘 ${item.checkedInTodayCount}명 달성',
                ),
                style: TextStyle(fontSize: 12, color: accent),
              ),
              if (item.joined)
                Text(
                  dtr(
                    '我已坚持 ${item.myTotalDays} 天',
                    'My total: ${item.myTotalDays}d',
                    '自分の累計 ${item.myTotalDays} 日',
                    '내 누적 ${item.myTotalDays}일',
                  ),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const JournalRule(),
          const SizedBox(height: 10),
          Row(
            children: [
              if (item.joined)
                item.checkedInToday
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: dark ? .24 : .14),
                          borderRadius: BorderRadius.circular(999),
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
                    : FilledButton(
                        key: Key('hall-checkin-${item.id}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: busy ? null : onCheckIn,
                        child: Text(
                          dtr('一键打卡', 'Check in', '記録する', '체크인'),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      )
              else
                FilledButton(
                  key: Key('hall-join-${item.id}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: busy || item.isFull ? null : onJoin,
                  child: Text(
                    item.isFull
                        ? dtr('人数已满', 'Full', '満員', '인원 마감')
                        : dtr('加入一起打卡', 'Join Habit', '参加して一緒に記録', '함께 체크인 참여'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              const Spacer(),
              TextButton(
                onPressed: busy ? null : onOpenWall,
                child: Text(
                  dtr(
                    '点亮墙 (${item.checkedInTodayCount})',
                    'Echo Wall (${item.checkedInTodayCount})',
                    '達成ウォール (${item.checkedInTodayCount})',
                    '달성 월 (${item.checkedInTodayCount})',
                  ),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HallDetailDialog extends StatelessWidget {
  final WorkspaceController controller;
  final String habitId;
  final String today;
  final VoidCallback onOpenAccount;

  const _HallDetailDialog({
    required this.controller,
    required this.habitId,
    required this.today,
    required this.onOpenAccount,
  });

  @override
  Widget build(BuildContext context) {
    final hall = controller.hall;
    final colors = context.palette;
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
        child: ListenableBuilder(
          listenable: Listenable.merge([hall, appLangNotifier]),
          builder: (context, _) {
            final detail = hall.activeDetail;
            if (detail == null || detail.habit.id != habitId) {
              return Padding(
                padding: const EdgeInsets.all(28),
                child: Center(
                  child: Text(
                    dtr(
                      '打卡详情已关闭',
                      'Habit details closed',
                      '習慣の詳細を閉じました',
                      '습관 상세가 닫혔습니다',
                    ),
                  ),
                ),
              );
            }
            final item = detail.habit;
            final accent = habitAccentColor(item.color, colors.brightness);
            final myUid = controller.user?.id;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${localizedHallCategoryLabel(item.category)} · ${item.isPublic ? dtr('公开大厅', 'Public Hall', '公開ホール', '공개 홀') : dtr('仅成员可见', 'Members Only', 'メンバーのみ', '멤버만 공개')}',
                              style: TextStyle(fontSize: 12, color: context.muted),
                            ),
                            const SizedBox(height: 4),
                            Text(item.title, style: Journal.heading(21)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  if (item.note.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.note,
                      style: TextStyle(color: context.muted, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Paper(
                    shadow: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        Text(
                          localizedHallCapacityText(
                            item.memberCount,
                            item.maxMembers,
                          ),
                          style: TextStyle(fontSize: 12.5, color: context.muted),
                        ),
                        Text(
                          dtr(
                            '今日 ${item.checkedInTodayCount} 人点亮',
                            '${item.checkedInTodayCount} lit today',
                            '今日 ${item.checkedInTodayCount} 人が達成',
                            '오늘 ${item.checkedInTodayCount}명 달성',
                          ),
                          style: TextStyle(fontSize: 12.5, color: accent),
                        ),
                        Text(
                          dtr(
                            '累计 ${item.totalCheckins} 次打卡',
                            '${item.totalCheckins} total check-ins',
                            '累計 ${item.totalCheckins} 回達成',
                            '누적 체크인 ${item.totalCheckins}회',
                          ),
                          style: TextStyle(fontSize: 12.5, color: context.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (item.joined)
                        item.checkedInToday
                            ? Chip(
                                label: Text(
                                  dtr(
                                    '✓ 今日已点亮（不可取消）',
                                    '✓ Lit today (permanent)',
                                    '✓ 今日達成済み（取消不可）',
                                    '✓ 오늘 달성 완료 (취소 불가)',
                                  ),
                                  style: TextStyle(color: accent, fontSize: 12.5),
                                ),
                                backgroundColor: accent.withValues(alpha: .14),
                                side: BorderSide.none,
                              )
                            : FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: hall.busy
                                    ? null
                                    : () => unawaited(hall.checkIn(item.id, today)),
                                child: Text(
                                  dtr(
                                    '一键打卡 · 点亮今日',
                                    'Check in · Light up today',
                                    'ワンタップ記録 · 今日を灯す',
                                    '원클릭 체크인 · 오늘 밝히기',
                                  ),
                                ),
                              )
                      else
                        FilledButton(
                          onPressed: hall.busy || item.isFull
                              ? null
                              : () {
                                  if (!controller.isLoggedIn) {
                                    onOpenAccount();
                                    return;
                                  }
                                  unawaited(hall.joinHabit(item.id, today));
                                },
                          child: Text(
                            item.isFull
                                ? dtr('人数已满', 'Full', '満員', '인원 마감')
                                : dtr(
                                    '加入一起打卡',
                                    'Join Habit',
                                    '参加して一緒に記録',
                                    '함께 체크인 참여',
                                  ),
                          ),
                        ),
                      if (item.joined && item.isOwner) ...[
                        TextButton(
                          onPressed: hall.busy
                              ? null
                              : () async {
                                  await showJournalDialog<void>(
                                    context: context,
                                    reduceMotion: controller
                                        .state
                                        .settings
                                        .reduceMotion,
                                    builder: (_) => _HallOwnerEditDialog(
                                      controller: controller,
                                      habit: item,
                                      today: today,
                                    ),
                                  );
                                },
                          child: Text(
                            dtr('编辑信息', 'Edit info', '情報を編集', '정보 편집'),
                          ),
                        ),
                        TextButton(
                          onPressed: hall.busy
                              ? null
                              : () => unawaited(
                                  hall.updateHabit(
                                    item.id,
                                    visibility: item.isPublic
                                        ? 'private'
                                        : 'public',
                                    day: today,
                                  ),
                                ),
                          child: Text(
                            item.isPublic
                                ? dtr(
                                    '设为不公开',
                                    'Make private',
                                    '非公開にする',
                                    '비공개로 전환',
                                  )
                                : dtr(
                                    '重新公开到大厅',
                                    'Re-publish to Hall',
                                    'ホールに再公開',
                                    '홀에 다시 공개',
                                  ),
                          ),
                        ),
                        TextButton(
                          onPressed: hall.busy
                              ? null
                              : () async {
                                  final ok = await hall.deleteHabit(item.id);
                                  if (ok && context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                          child: Text(
                            dtr('删除', 'Delete', '削除', '삭제'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ] else if (item.joined) ...[
                        TextButton(
                          onPressed: hall.busy
                              ? null
                              : () async {
                                  final ok = await hall.leaveHabit(item.id);
                                  if (ok && context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                          child: Text(
                            dtr('退出打卡', 'Leave habit', '参加をやめる', '습관 나가기'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (item.joined) ...[
                    const JournalRule(),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          dtr(
                            '我的近 14 天轨迹',
                            'My Last 14 Days',
                            '直近 14 日間の軌跡',
                            '최근 14일 발자취',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          dtr(
                            '累计点亮 ${item.myTotalDays} 天',
                            'Lit ${item.myTotalDays} days total',
                            '累計 ${item.myTotalDays} 日達成',
                            '누적 ${item.myTotalDays}일 달성',
                          ),
                          style: TextStyle(fontSize: 12, color: context.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 13; i >= 0; i--) ...[
                          Builder(
                            builder: (_) {
                              final d = shiftDay(today, -i);
                              final checked = detail.myRecentCheckins.contains(
                                d,
                              );
                              final isToday = d == today;
                              return Tooltip(
                                message:
                                    '$d${checked ? dtr(' · 已打卡', ' · Checked in', ' · 達成済み', ' · 체크인 완료') : ''}',
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: checked
                                        ? accent
                                        : colors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: isToday
                                          ? accent
                                          : colors.outlineVariant,
                                      width: isToday ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Text(
                                    '${int.tryParse(d.substring(8)) ?? ''}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: checked || isToday
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: checked
                                          ? Colors.white
                                          : colors.onSurface,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  const JournalRule(),
                  const SizedBox(height: 12),
                  Text(
                    dtr(
                      '今日点亮墙（${detail.todayParticipants.length}）',
                      'Today’s Echo Wall (${detail.todayParticipants.length})',
                      '今日の達成ウォール（${detail.todayParticipants.length}）',
                      '오늘의 달성 월 (${detail.todayParticipants.length})',
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (detail.todayParticipants.isEmpty)
                    Text(
                      dtr(
                        '今天还没有伙伴点亮，成为第一个发出回响的人吧。',
                        'No one has checked in today yet—be the first to leave an echo!',
                        '今日はまだ誰も達成していません。最初のエコーを灯しましょう。',
                        '오늘 아직 달성한 동료가 없습니다. 첫 번째 메아리를 남겨 보세요.',
                      ),
                      style: TextStyle(color: context.muted, fontSize: 13),
                    )
                  else
                    for (final p in detail.todayParticipants)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Paper(
                          shadow: false,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Builder(
                                  builder: (_) {
                                    final participantName =
                                        localizedHallDisplayName(
                                          p.nickname,
                                          p.username,
                                        );
                                    return Text(
                                      dtr(
                                        '$participantName · 今日已打卡',
                                        '$participantName · Checked in today',
                                        '$participantName · 今日達成済み',
                                        '$participantName · 오늘 체크인 완료',
                                      ),
                                      style: const TextStyle(fontSize: 13),
                                    );
                                  },
                                ),
                              ),
                              if (p.echoCount > 0) ...[
                                Text(
                                  '✨ ${p.echoCount}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.tertiary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (item.joined &&
                                  myUid != null &&
                                  p.userId.toString() != myUid)
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 28),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: hall.busy || p.echoedByMe
                                      ? null
                                      : () => unawaited(
                                          hall.echoParticipant(
                                            item.id,
                                            p.userId,
                                            today,
                                          ),
                                        ),
                                  child: Text(
                                    p.echoedByMe
                                        ? dtr(
                                            '已送回响',
                                            'Echo sent',
                                            'エコー送信済み',
                                            '메아리 보냄',
                                          )
                                        : dtr(
                                            '✨ 给个回响',
                                            '✨ Send Echo',
                                            '✨ エコーを送る',
                                            '✨ 메아리 보내기',
                                          ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HallOwnerEditDialog extends StatefulWidget {
  final WorkspaceController controller;
  final PublicHabitSummary habit;
  final String today;

  const _HallOwnerEditDialog({
    required this.controller,
    required this.habit,
    required this.today,
  });

  @override
  State<_HallOwnerEditDialog> createState() => _HallOwnerEditDialogState();
}

class _HallOwnerEditDialogState extends State<_HallOwnerEditDialog> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late String _category;
  late String _color;
  late int _maxMembers;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.habit.title);
    _note = TextEditingController(text: widget.habit.note);
    _category = widget.habit.category;
    _color = widget.habit.color;
    _maxMembers = widget.habit.maxMembers;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _title.text.trim();
    if (t.isEmpty || _saving) return;
    setState(() => _saving = true);
    final updated = await widget.controller.hall.updateHabit(
      widget.habit.id,
      title: t,
      note: _note.text.trim(),
      category: _category,
      color: _color,
      maxMembers: _maxMembers,
      day: widget.today,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (updated != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                dtr(
                  '编辑公开打卡信息',
                  'Edit Public Habit',
                  '公開習慣の編集',
                  '공개 습관 정보 편집',
                ),
                style: Journal.heading(19),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: dtr('打卡标题', 'Habit title', '習慣タイトル', '습관 제목'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                maxLength: 500,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: dtr('初心说明', 'Description', '初心・説明', '다짐 설명'),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  DropdownButton<String>(
                    value: hallCategories.contains(_category)
                        ? _category
                        : 'other',
                    items: [
                      for (final c in hallCategories)
                        DropdownMenuItem(
                          value: c,
                          child: Text(localizedHallCategoryLabel(c)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                  DropdownButton<int>(
                    value: [50, 100, 0].contains(_maxMembers)
                        ? _maxMembers
                        : 50,
                    items: [
                      DropdownMenuItem(
                        value: 50,
                        child: Text(
                          dtr('上限 50 人', 'Max 50 members', '上限 50 人', '최대 50명'),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 100,
                        child: Text(
                          dtr(
                            '上限 100 人',
                            'Max 100 members',
                            '上限 100 人',
                            '최대 100명',
                          ),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          dtr('不限人数', 'Unlimited', '上限なし', '인원 제한 없음'),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _maxMembers = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? dtr('保存中…', 'Saving…', '保存中…', '저장 중…')
                          : dtr('保存修改', 'Save changes', '変更を保存', '변경사항 저장'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
