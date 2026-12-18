import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/hall.dart';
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
      listenable: hall,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _catChip(context, '', '全部'),
                for (final c in hallCategories)
                  _catChip(context, c, hallCategoryLabels[c] ?? c),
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
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        hintText: '搜索公开打卡，例如：早起、背单词、跑步…',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: hall.loading ? null : _reload,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('刷新'),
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
                    widget.controller.isLoggedIn ? '发起公开打卡' : '登录后发起',
                  ),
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
                        '当前以游客身份浏览大厅；登录后即可一键加入公开打卡，或发起公开打卡与大家一起坚持。',
                        style: TextStyle(fontSize: 12.5, color: colors.onSurface),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onOpenAccount,
                      child: const Text('登录账号 →'),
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
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 42),
                child: Center(child: Text('正在逛打卡大厅…')),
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
                    const Text(
                      '大厅里暂时还没有这类公开打卡',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '发起第一个公开打卡，让同频伙伴一起点亮每天的小坚持吧。',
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
                  hallCategoryLabels[item.category] ?? '其他',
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
                    item.isOwner ? '我发起的' : '已加入',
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
                hallCapacityText(item.memberCount, item.maxMembers),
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
                '发起人：${hallDisplayName(item.ownerNickname, item.ownerUsername)}',
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
              Text(
                '今日 ${item.checkedInTodayCount} 人点亮',
                style: TextStyle(fontSize: 12, color: accent),
              ),
              if (item.joined)
                Text(
                  '我已坚持 ${item.myTotalDays} 天',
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
                          '✓ 今日已打卡',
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
                        child: const Text('一键打卡', style: TextStyle(fontSize: 12.5)),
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
                    item.isFull ? '人数已满' : '加入一起打卡',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              const Spacer(),
              TextButton(
                onPressed: busy ? null : onOpenWall,
                child: Text(
                  '点亮墙 (${item.checkedInTodayCount})',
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
          listenable: hall,
          builder: (context, _) {
            final detail = hall.activeDetail;
            if (detail == null || detail.habit.id != habitId) {
              return const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: Text('打卡详情已关闭')),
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
                              '${hallCategoryLabels[item.category] ?? '其他'} · ${item.isPublic ? '公开大厅' : '仅成员可见'}',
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
                          hallCapacityText(item.memberCount, item.maxMembers),
                          style: TextStyle(fontSize: 12.5, color: context.muted),
                        ),
                        Text(
                          '今日 ${item.checkedInTodayCount} 人点亮',
                          style: TextStyle(fontSize: 12.5, color: accent),
                        ),
                        Text(
                          '累计 ${item.totalCheckins} 次打卡',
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
                                  '✓ 今日已点亮（不可取消）',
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
                                child: const Text('一键打卡 · 点亮今日'),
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
                          child: Text(item.isFull ? '人数已满' : '加入一起打卡'),
                        ),
                      if (item.joined && item.isOwner) ...[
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
                          child: Text(item.isPublic ? '设为不公开' : '重新公开到大厅'),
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
                            '删除',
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
                            '退出打卡',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  const JournalRule(),
                  const SizedBox(height: 12),
                  Text(
                    '今日点亮墙（${detail.todayParticipants.length}）',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (detail.todayParticipants.isEmpty)
                    Text(
                      '今天还没有伙伴点亮，成为第一个发出回响的人吧。',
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
                                child: Text(
                                  '${hallDisplayName(p.nickname, p.username)} · 今日已打卡',
                                  style: const TextStyle(fontSize: 13),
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
                                  child: Text(p.echoedByMe ? '已送回响' : '✨ 给个回响'),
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
