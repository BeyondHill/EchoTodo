import 'echoes.dart';
import 'focus.dart';
import 'hall.dart';

class EchoInboxItem {
  final String id;
  final String source;
  final String title;
  final String actorName;
  final String message;
  final String habitId;
  final String teamId;
  final DateTime createdAt;

  const EchoInboxItem({
    required this.id,
    required this.source,
    required this.title,
    required this.actorName,
    required this.message,
    required this.habitId,
    required this.teamId,
    required this.createdAt,
  });

  factory EchoInboxItem.fromJson(Object? raw) {
    final j = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    return EchoInboxItem(
      id: (j['id'] ?? '').toString(),
      source: (j['source'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      actorName: (j['actorName'] ?? '伙伴').toString(),
      message: (j['message'] ?? '').toString(),
      habitId: (j['habitId'] ?? '').toString(),
      teamId: (j['teamId'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((j['createdAt'] ?? '').toString()) ??
          DateTime.now().toUtc(),
    );
  }
}

class EchoInbox {
  final int todayReceivedCount;
  final List<EchoInboxItem> items;

  const EchoInbox({this.todayReceivedCount = 0, this.items = const []});

  factory EchoInbox.fromJson(Object? raw) {
    final j = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    final list = j['items'] is List
        ? (j['items'] as List).map(EchoInboxItem.fromJson).toList()
        : const <EchoInboxItem>[];
    return EchoInbox(
      todayReceivedCount: (j['todayReceivedCount'] as num?)?.toInt() ?? 0,
      items: list,
    );
  }
}

List<FocusRecord> mergeFocusRecords(
  List<FocusRecord> local,
  List<FocusRecord> remote,
) {
  final byId = <String, FocusRecord>{};
  for (final r in remote) {
    byId[r.id] = r;
  }
  for (final l in local) {
    byId.putIfAbsent(l.id, () => l);
  }
  final merged = byId.values.toList()
    ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
  return merged;
}

const List<int> _hallMilestoneTiers = [100, 50, 21, 7];

List<EchoMilestone> hallEchoMilestones(List<PublicHabitSummary> myHallHabits) {
  final out = <EchoMilestone>[];
  for (final h in myHallHabits) {
    int? tier;
    for (final t in _hallMilestoneTiers) {
      if (h.myTotalDays >= t) {
        tier = t;
        break;
      }
    }
    if (tier == null) continue;
    out.add(
      EchoMilestone(
        id: 'hall-${h.id}',
        kind: 'habit',
        title: '${h.title}（大厅共行 · 满 $tier 天）',
        achievedOn: h.updatedAt.length >= 10
            ? h.updatedAt.substring(0, 10)
            : '',
        completedCount: h.myTotalDays,
        note: h.note.isEmpty ? null : h.note,
      ),
    );
  }
  return out;
}
