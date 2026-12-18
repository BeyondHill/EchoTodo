import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/journal.dart';
import '../domain/models.dart';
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
    return day == today ? '今天 $hm' : '${day.substring(5)} $hm';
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
          animation: c,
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
                              '念念不忘，必有回响',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text('回响动态', style: Journal.heading(22)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '刷新',
                        onPressed: c.inboxLoading
                            ? null
                            : () => unawaited(c.refreshEchoInbox()),
                        icon: const Icon(Icons.refresh_rounded, size: 19),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    inbox.todayReceivedCount > 0
                        ? '今天收到 ${inbox.todayReceivedCount} 份来自伙伴的温暖回响与同行动态。'
                        : '安静汇总打卡大厅收到的回响与小队伙伴动态，不打扰你的专注节奏。',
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
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 36),
                            child: Center(child: Text('正在读取回响动态…')),
                          )
                        : inbox.items.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 34),
                            child: Center(
                              child: Text(
                                '暂时还没有新的动态。加入公开打卡或小队后，伙伴送来的回响会安静停在这里。',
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
                                              ? '大厅回响'
                                              : (item.title.isEmpty
                                                    ? '小队动态'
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
