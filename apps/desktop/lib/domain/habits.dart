import 'models.dart';
import 'planner.dart';

const habitColors = ['ocean', 'amber', 'terracotta', 'sage', 'lavender'];

const habitColorLabels = {
  'ocean': '海盐蓝',
  'amber': '暖琥珀',
  'terracotta': '陶土橘',
  'sage': '鼠尾草绿',
  'lavender': '丁香紫',
};

const habitFrequencyLabels = {
  'daily': '每天',
  'weekdays': '工作日',
  'weekly': '每周自选',
};

const habitStatusLabels = {
  'active': '进行中',
  'paused': '暂歇',
  'archived': '已归档',
};

const habitMilestoneThresholds = [7, 21, 50, 100];

class DailyHabitSummary {
  final int checked;
  final int total;
  const DailyHabitSummary({required this.checked, required this.total});
}

List<String> normalizedCheckins(Iterable<String> checkins) {
  final list = checkins.toSet().toList()..sort();
  return list;
}

bool isHabitCheckedOn(TodoHabit habit, String day) =>
    habit.checkins.contains(day);

bool habitScheduledOn(TodoHabit habit, String day) {
  if (habit.frequency != 'weekdays') return true;
  final parsed = DateTime.tryParse(day);
  if (parsed == null) return true;
  return parsed.weekday >= DateTime.monday && parsed.weekday <= DateTime.friday;
}

int habitWeekGoal(TodoHabit habit) => switch (habit.frequency) {
  'daily' => 7,
  'weekdays' => 5,
  'weekly' => habit.weeklyTarget,
  _ => 7,
};

String habitFrequencyCaption(TodoHabit habit) => switch (habit.frequency) {
  'daily' => '每天',
  'weekdays' => '工作日',
  'weekly' => '每周 ${habit.weeklyTarget} 天',
  _ => '每天',
};

int habitWeekCount(TodoHabit habit, String day) {
  final date = DateTime.tryParse(day);
  if (date == null) return 0;
  final monday = DateTime(date.year, date.month, date.day - date.weekday + 1);
  final start = localDay(monday);
  final end = localDay(DateTime(monday.year, monday.month, monday.day + 6));
  var count = 0;
  for (final item in habit.checkins) {
    if (item.compareTo(start) >= 0 && item.compareTo(end) <= 0) count++;
  }
  return count;
}

int habitMonthCount(TodoHabit habit, String day) {
  if (day.length < 7) return 0;
  final month = day.substring(0, 7);
  return habit.checkins.where((d) => d.startsWith(month)).length;
}

List<String> recentCheckinDays(String endDay, {int count = 14}) => [
  for (var offset = -(count - 1); offset <= 0; offset++)
    shiftDay(endDay, offset),
];

DailyHabitSummary dailyHabitSummary(Workspace state, String day) {
  final active = state.habits.where((h) => h.status == 'active').toList();
  final checked = active.where((h) => h.checkins.contains(day)).length;
  return DailyHabitSummary(checked: checked, total: active.length);
}

class HabitRules {
  static Workspace upsertHabit(Workspace state, TodoHabit habit) {
    final normalized = habit.copyWith(
      title: habit.title.trim(),
      note: habit.note.trim(),
      checkins: normalizedCheckins(habit.checkins),
    );
    final exists = state.habits.any((h) => h.id == normalized.id);
    final next = exists
        ? state.habits
              .map((h) => h.id == normalized.id ? normalized : h)
              .toList()
        : [...state.habits, normalized];
    final nextRewards = state.rewards
        .map(
          (r) =>
              r.status == 'active' &&
                  r.targetKind == 'habit' &&
                  r.targetId == normalized.id
              ? r.copyWith(targetTitle: normalized.title)
              : r,
        )
        .toList();
    final updated = state.copyWith(habits: next, rewards: nextRewards);
    validateWorkspace(updated);
    return updated;
  }

  static Workspace deleteHabit(Workspace state, String id) {
    final nextRewards = <TodoReward>[];
    for (final reward in state.rewards) {
      if (reward.targetKind == 'habit' && reward.targetId == id) {
        if (reward.status == 'redeemed') {
          nextRewards.add(reward.copyWith(targetId: null));
        }
        continue;
      }
      nextRewards.add(reward);
    }
    final updated = state.copyWith(
      habits: state.habits.where((h) => h.id != id).toList(),
      rewards: nextRewards,
    );
    validateWorkspace(updated);
    return updated;
  }

  static Workspace checkIn(
    Workspace state,
    String habitId,
    String day, {
    String? today,
  }) {
    if (!validDay(day)) throw const FormatException('打卡日期无效');
    if (today != null && day != today) {
      throw const FormatException('仅支持当天打卡，不支持跨天补卡');
    }
    final existing = state.habit(habitId);
    if (existing == null || existing.checkins.contains(day)) return state;
    final next = normalizedCheckins([...existing.checkins, day]);
    return upsertHabit(state, existing.copyWith(checkins: next));
  }
}
