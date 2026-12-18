import 'focus.dart';
import 'habits.dart';
import 'models.dart';
import 'planner.dart';

class EchoMilestone {
  final String id;
  final String kind; // 'project' | 'stage' | 'habit' | 'reward'
  final String title;
  final String? projectId;
  final String? projectTitle;
  final String achievedOn;
  final int completedCount;
  final int? spanDays;
  final String? note;

  const EchoMilestone({
    required this.id,
    required this.kind,
    required this.title,
    this.projectId,
    this.projectTitle,
    required this.achievedOn,
    required this.completedCount,
    this.spanDays,
    this.note,
  });
}

class EchoDayPoint {
  final String day;
  final String label;
  final int completedCount;
  final int focusMinutes;

  const EchoDayPoint({
    required this.day,
    required this.label,
    required this.completedCount,
    required this.focusMinutes,
  });
}

class WeeklyEchoTrend {
  final List<EchoDayPoint> days;
  final int totalCompleted;
  final int activeDays;
  final int totalFocusMinutes;
  final int maxCompleted;

  const WeeklyEchoTrend({
    required this.days,
    required this.totalCompleted,
    required this.activeDays,
    required this.totalFocusMinutes,
    required this.maxCompleted,
  });
}

class CategoryEchoStat {
  final String category;
  final String label;
  final int count;

  const CategoryEchoStat({
    required this.category,
    required this.label,
    required this.count,
  });
}

class MonthlyEchoSummary {
  final String month;
  final int totalCompleted;
  final int activeDays;
  final int totalFocusMinutes;
  final int milestonesCount;
  final List<CategoryEchoStat> byCategory;

  const MonthlyEchoSummary({
    required this.month,
    required this.totalCompleted,
    required this.activeDays,
    required this.totalFocusMinutes,
    required this.milestonesCount,
    required this.byCategory,
  });
}

const _categoryLabels = {
  'work': '工作',
  'study': '学习',
  'life': '生活',
  'entertainment': '娱乐',
};

String? _completedDay(TodoTask task) {
  if (task.status != 'done' || task.completedAt == null) return null;
  final parsed = DateTime.tryParse(task.completedAt!);
  return parsed == null ? null : localDay(parsed.toLocal());
}

int? _spanBetween(String? startDay, String endDay) {
  if (startDay == null || endDay.isEmpty || startDay.compareTo(endDay) > 0) {
    return null;
  }
  final s = DateTime.tryParse('${startDay}T00:00:00Z');
  final e = DateTime.tryParse('${endDay}T00:00:00Z');
  if (s == null || e == null) return null;
  final diff = e.difference(s).inDays;
  return diff >= 0 ? diff + 1 : null;
}

Map<String, int> _focusMinutesByDay(List<FocusRecord> records) {
  final msByDay = <String, int>{};
  for (final record in records) {
    final byDate = record.activityByDate;
    if (byDate != null && byDate.isNotEmpty) {
      for (final entry in byDate.entries) {
        msByDay[entry.key] = (msByDay[entry.key] ?? 0) + entry.value;
      }
    } else {
      final day = localDay(record.completedAt.toLocal());
      msByDay[day] = (msByDay[day] ?? 0) + record.durationMs;
    }
  }
  return {
    for (final entry in msByDay.entries)
      entry.key: (entry.value / 60000).round(),
  };
}

List<EchoMilestone> echoMilestones(Workspace state) {
  final projectsById = {for (final p in state.projects) p.id: p};
  final parents = state.tasks.map((t) => t.parentId).whereType<String>().toSet();
  final milestones = <EchoMilestone>[];

  for (final project in state.projects) {
    if (project.status != 'completed') continue;
    final leaves = state.tasks
        .where((t) => t.projectId == project.id && !parents.contains(t.id))
        .toList();
    final doneDays = leaves
        .map(_completedDay)
        .whereType<String>()
        .toList()
      ..sort();
    final achievedOn = doneDays.isEmpty ? '' : doneDays.last;
    final starts = <String>[
      ...leaves.map((t) => t.startOn).whereType<String>(),
      ...leaves.map((t) => t.scheduledOn).whereType<String>(),
      ...doneDays,
    ]..sort();
    final earliest = starts.isEmpty ? null : starts.first;
    milestones.add(
      EchoMilestone(
        id: project.id,
        kind: 'project',
        title: project.title,
        projectId: project.id,
        projectTitle: project.title,
        achievedOn: achievedOn,
        completedCount: leaves.where((t) => t.status == 'done').length,
        spanDays: achievedOn.isEmpty ? null : _spanBetween(earliest, achievedOn),
      ),
    );
  }

  for (final task in state.tasks) {
    if (task.kind != 'stage' || task.status != 'done') continue;
    final children = state.tasks.where((t) => t.parentId == task.id).toList();
    final childDoneDays = children
        .map(_completedDay)
        .whereType<String>()
        .toList()
      ..sort();
    final achievedOn =
        _completedDay(task) ?? (childDoneDays.isEmpty ? '' : childDoneDays.last);
    final starts = <String>[
      if (task.startOn != null) task.startOn!,
      if (task.scheduledOn != null) task.scheduledOn!,
      ...children.map((t) => t.startOn).whereType<String>(),
      ...children.map((t) => t.scheduledOn).whereType<String>(),
      ...childDoneDays,
    ]..sort();
    final earliest = starts.isEmpty ? null : starts.first;
    final project = task.projectId == null ? null : projectsById[task.projectId!];
    milestones.add(
      EchoMilestone(
        id: task.id,
        kind: 'stage',
        title: task.title,
        projectId: task.projectId,
        projectTitle: project?.title,
        achievedOn: achievedOn,
        completedCount: children.isNotEmpty
            ? children.where((t) => t.status == 'done').length
            : 1,
        spanDays: achievedOn.isEmpty ? null : _spanBetween(earliest, achievedOn),
      ),
    );
  }

  for (final habit in state.habits) {
    final days = [...habit.checkins]..sort();
    for (final threshold in habitMilestoneThresholds) {
      if (days.length < threshold) break;
      final achievedOn = days[threshold - 1];
      milestones.add(
        EchoMilestone(
          id: 'habit:${habit.id}:$threshold',
          kind: 'habit',
          title: '${habit.title} · 累计 $threshold 天',
          achievedOn: achievedOn,
          completedCount: threshold,
          spanDays: _spanBetween(days.first, achievedOn),
        ),
      );
    }
  }

  for (final reward in state.rewards) {
    if (reward.status != 'redeemed' || reward.redeemedOn == null) continue;
    final targetName = reward.targetKind == 'habit'
        ? (state.habit(reward.targetId)?.title ?? reward.targetTitle)
        : (state.project(reward.targetId)?.title ?? reward.targetTitle);
    milestones.add(
      EchoMilestone(
        id: 'reward:${reward.id}',
        kind: 'reward',
        title: reward.title,
        projectId: reward.targetKind == 'project' ? reward.targetId : null,
        projectTitle: targetName.isEmpty ? null : targetName,
        achievedOn: reward.redeemedOn!,
        completedCount: reward.targetDays ?? 1,
        note: reward.note.isEmpty ? null : reward.note,
      ),
    );
  }

  milestones.sort((a, b) {
    final byDate = b.achievedOn.compareTo(a.achievedOn);
    if (byDate != 0) return byDate;
    if (a.kind != b.kind) {
      const rank = {'reward': 0, 'project': 1, 'stage': 2, 'habit': 3};
      return (rank[a.kind] ?? 4).compareTo(rank[b.kind] ?? 4);
    }
    return a.title.compareTo(b.title);
  });
  return milestones;
}

WeeklyEchoTrend weeklyEchoTrend(
  List<TodoTask> tasks,
  List<FocusRecord> records,
  String endDay,
) {
  final parents = tasks.map((t) => t.parentId).whereType<String>().toSet();
  final counts = <String, int>{};
  for (final task in tasks) {
    if (parents.contains(task.id)) continue;
    final day = _completedDay(task);
    if (day != null) counts[day] = (counts[day] ?? 0) + 1;
  }
  final focusByDay = _focusMinutesByDay(records);
  final days = <EchoDayPoint>[];
  var totalCompleted = 0;
  var activeDays = 0;
  var totalFocusMinutes = 0;
  var maxCompleted = 0;
  for (var offset = -6; offset <= 0; offset++) {
    final day = shiftDay(endDay, offset);
    final count = counts[day] ?? 0;
    final mins = focusByDay[day] ?? 0;
    totalCompleted += count;
    totalFocusMinutes += mins;
    if (count > 0 || mins > 0) activeDays++;
    if (count > maxCompleted) maxCompleted = count;
    days.add(
      EchoDayPoint(
        day: day,
        label: day.substring(5),
        completedCount: count,
        focusMinutes: mins,
      ),
    );
  }
  return WeeklyEchoTrend(
    days: days,
    totalCompleted: totalCompleted,
    activeDays: activeDays,
    totalFocusMinutes: totalFocusMinutes,
    maxCompleted: maxCompleted,
  );
}

MonthlyEchoSummary monthlyEchoSummary(
  Workspace state,
  List<FocusRecord> records,
  String monthDay,
) {
  final month = monthDay.substring(0, 7);
  final parents = state.tasks.map((t) => t.parentId).whereType<String>().toSet();
  final active = <String>{};
  final byCat = <String, int>{
    'work': 0,
    'study': 0,
    'life': 0,
    'entertainment': 0,
  };
  var totalCompleted = 0;
  for (final task in state.tasks) {
    if (parents.contains(task.id)) continue;
    final day = _completedDay(task);
    if (day == null || !day.startsWith(month)) continue;
    totalCompleted++;
    active.add(day);
    byCat[task.category] = (byCat[task.category] ?? 0) + 1;
  }
  final focusByDay = _focusMinutesByDay(records);
  var totalFocusMinutes = 0;
  for (final entry in focusByDay.entries) {
    if (!entry.key.startsWith(month)) continue;
    totalFocusMinutes += entry.value;
    if (entry.value > 0) active.add(entry.key);
  }
  final milestonesCount = echoMilestones(
    state,
  ).where((m) => m.achievedOn.startsWith(month)).length;
  return MonthlyEchoSummary(
    month: month,
    totalCompleted: totalCompleted,
    activeDays: active.length,
    totalFocusMinutes: totalFocusMinutes,
    milestonesCount: milestonesCount,
    byCategory: [
      for (final key in ['work', 'study', 'life', 'entertainment'])
        CategoryEchoStat(
          category: key,
          label: _categoryLabels[key]!,
          count: byCat[key] ?? 0,
        ),
    ],
  );
}
