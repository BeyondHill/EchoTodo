import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

class EchoInboxDialog extends StatefulWidget {
  final WorkspaceController controller;
  final VoidCallback onOpenHall;
  final VoidCallback onOpenTeams;

  const EchoInboxDialog({
    super.key,
    required this.controller,
    required this.onOpenHall,
    required this.onOpenTeams,
  });

  @override
  State<EchoInboxDialog> createState() => _EchoInboxDialogState();
}

class _EchoInboxDialogState extends State<EchoInboxDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.controller.refreshEchoInbox();
      if (mounted) widget.controller.markInboxRead();
    });
  }

  String _formatWhen(DateTime dt) {
    final local = dt.toLocal();
    final day = localDay(local);
    final today = localDay(DateTime.now());
    final hm =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return day == today
        ? dtr('今天 $hm', 'Today $hm', '今日 $hm', '오늘 $hm')
        : '${day.substring(5)} $hm';
  }

  void _openItem(EchoInboxItem item) {
    Navigator.of(context).pop();
    if (item.source == 'hall_echo') {
      widget.onOpenHall();
    } else if (item.source == 'team_event') {
      widget.onOpenTeams();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final colors = context.palette;
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 560),
        child: AnimatedBuilder(
          animation: Listenable.merge([c, appLangNotifier]),
          builder: (context, _) {
            final inbox = c.echoInbox;
            return Padding(
              padding: const EdgeInsets.all(22),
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
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dtr('回响动态', 'Echo Activity', 'エコー動態', '메아리 소식'),
                              style: Journal.heading(22),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: dtr('刷新', 'Refresh', '更新', '새로고침'),
                        onPressed: c.inboxLoading
                            ? null
                            : () => unawaited(c.refreshEchoInbox()),
                        icon: const Icon(Icons.refresh_rounded, size: 19),
                      ),
                      IconButton(
                        tooltip: dtr('关闭', 'Close', '閉じる', '닫기'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    inbox.todayReceivedCount > 0
                        ? dtr(
                            '今天收到 ${inbox.todayReceivedCount} 份来自伙伴的温暖回响与同行动态。',
                            'Received ${inbox.todayReceivedCount} warm echoes and squad updates today.',
                            '今日は仲間から ${inbox.todayReceivedCount} 件の温かいエコーと活動が届いています。',
                            '오늘 동료들로부터 따뜻한 메아리와 소식 ${inbox.todayReceivedCount}건을 받았습니다.',
                          )
                        : dtr(
                            '安静汇总打卡大厅收到的回响与小队伙伴动态，不打扰你的专注节奏。',
                            'Quietly gathers echoes from Habit Hall and Squad updates without interrupting your focus.',
                            'ハビットホールのエコーや小隊の動態を静かにまとめ、集中を妨げません。',
                            '집중 흐름을 방해하지 않도록 습관 홀의 메아리와 소대 소식을 조용히 모아 둡니다.',
                          ),
                    style: TextStyle(fontSize: 12.5, color: context.muted),
                  ),
                  if (c.inboxError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      c.inboxError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Flexible(
                    child: c.inboxLoading && inbox.items.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: Center(
                              child: Text(
                                dtr(
                                  '正在读取回响动态…',
                                  'Loading Echo Activity…',
                                  'エコー動態を読み込み中…',
                                  '메아리 소식을 불러오는 중…',
                                ),
                              ),
                            ),
                          )
                        : inbox.items.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 34),
                            child: Center(
                              child: Text(
                                dtr(
                                  '暂时还没有新的动态。加入公开打卡或小队后，伙伴送来的回响会安静停在这里。',
                                  'No activity yet. Once you join a public habit or squad, warm echoes from partners will rest here.',
                                  'まだ新しい動態はありません。公開習慣や小隊に参加すると、仲間からのエコーがここに届きます。',
                                  '아직 새로운 소식이 없습니다. 공개 습관이나 소대에 참여하면 동료가 보낸 메아리가 이곳에 조용히 머뭅니다.',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: context.muted,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: inbox.items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final item = inbox.items[index];
                              final isHall = item.source == 'hall_echo';
                              return InkWell(
                                borderRadius: Journal.corners,
                                onTap: () => _openItem(item),
                                child: Paper(
                                  shadow: false,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isHall
                                              ? colors.tertiaryContainer
                                              : colors.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                        ),
                                        child: Text(
                                          isHall
                                              ? dtr(
                                                  '大厅回响',
                                                  'Hall Echo',
                                                  'ホールエコー',
                                                  '홀 메아리',
                                                )
                                              : (item.title.isEmpty
                                                    ? dtr(
                                                        '小队动态',
                                                        'Squad Update',
                                                        '小隊動態',
                                                        '소대 소식',
                                                      )
                                                    : item.title),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.actorName,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.message,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: context.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _formatWhen(item.createdAt),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: context.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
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
