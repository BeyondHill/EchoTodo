import 'models.dart';

const rewardPresetDays = [7, 14, 21, 30, 50, 100];

class RewardProgress {
  final int current;
  final int target;
  final bool unlocked;
  final String targetLabel;
  final String progressCaption;

  const RewardProgress({
    required this.current,
    required this.target,
    required this.unlocked,
    required this.targetLabel,
    required this.progressCaption,
  });

  double get ratio => target <= 0 ? 0 : (current / target).clamp(0.0, 1.0);
}

RewardProgress rewardProgress(Workspace state, TodoReward reward) {
  if (reward.targetKind == 'habit') {
    final habit = state.habit(reward.targetId);
    final label = habit?.title ??
        (reward.targetTitle.isNotEmpty ? reward.targetTitle : '已移除的习惯');
    final target = reward.targetDays ?? 1;
    final current = reward.status == 'redeemed'
        ? target
        : (habit?.checkins.length ?? 0);
    final unlocked =
        reward.status == 'active' && habit != null && current >= target;
    return RewardProgress(
      current: current,
      target: target,
      unlocked: unlocked,
      targetLabel: label,
      progressCaption: reward.status == 'redeemed'
          ? '累计满 $target 天'
          : '${current.clamp(0, target)} / $target 天',
    );
  }

  final project = state.project(reward.targetId);
  final label = project?.title ??
      (reward.targetTitle.isNotEmpty ? reward.targetTitle : '已移除的项目');
  if (reward.status == 'redeemed') {
    return RewardProgress(
      current: 1,
      target: 1,
      unlocked: false,
      targetLabel: label,
      progressCaption: '项目已完结',
    );
  }
  final parents = state.tasks
      .map((t) => t.parentId)
      .whereType<String>()
      .toSet();
  final leaves = state.tasks
      .where((t) => t.projectId == reward.targetId && !parents.contains(t.id))
      .toList();
  final done = leaves.where((t) => t.status == 'done').length;
  final completed = project?.status == 'completed';
  return RewardProgress(
    current: completed ? (leaves.isEmpty ? 1 : leaves.length) : done,
    target: leaves.isEmpty ? 1 : leaves.length,
    unlocked: completed,
    targetLabel: label,
    progressCaption: completed
        ? '项目已完结'
        : (leaves.isEmpty ? '项目进行中' : '已完成 $done / ${leaves.length} 件'),
  );
}

TodoReward? featuredHabitReward(Workspace state, String habitId) {
  final list = state.rewards
      .where(
        (r) =>
            r.status == 'active' &&
            r.targetKind == 'habit' &&
            r.targetId == habitId,
      )
      .toList();
  if (list.isEmpty) return null;
  list.sort((a, b) {
    final pa = rewardProgress(state, a);
    final pb = rewardProgress(state, b);
    if (pa.unlocked != pb.unlocked) return pa.unlocked ? -1 : 1;
    return (a.targetDays ?? 0).compareTo(b.targetDays ?? 0);
  });
  return list.first;
}

TodoReward? featuredProjectReward(Workspace state, String projectId) {
  final list = state.rewards
      .where(
        (r) =>
            r.status == 'active' &&
            r.targetKind == 'project' &&
            r.targetId == projectId,
      )
      .toList();
  if (list.isEmpty) return null;
  list.sort((a, b) {
    final pa = rewardProgress(state, a);
    final pb = rewardProgress(state, b);
    if (pa.unlocked != pb.unlocked) return pa.unlocked ? -1 : 1;
    return a.title.compareTo(b.title);
  });
  return list.first;
}

int unlockedRewardsCount(Workspace state) => state.rewards
    .where((r) => r.status == 'active' && rewardProgress(state, r).unlocked)
    .length;

class RewardRules {
  static Workspace upsertReward(Workspace state, TodoReward input) {
    String targetTitle = input.targetTitle.trim();
    if (input.targetId != null) {
      if (input.targetKind == 'habit') {
        targetTitle = state.habit(input.targetId)?.title ?? targetTitle;
      } else {
        targetTitle = state.project(input.targetId)?.title ?? targetTitle;
      }
    }
    final normalized = input.copyWith(
      title: input.title.trim(),
      note: input.note.trim(),
      targetTitle: targetTitle,
      targetDays: input.targetKind == 'habit' ? input.targetDays : null,
    );
    final exists = state.rewards.any((r) => r.id == normalized.id);
    final next = exists
        ? state.rewards
              .map((r) => r.id == normalized.id ? normalized : r)
              .toList()
        : [...state.rewards, normalized];
    final updated = state.copyWith(rewards: next);
    validateWorkspace(updated);
    return updated;
  }

  static Workspace redeemReward(
    Workspace state,
    String rewardId,
    String today, {
    String? note,
  }) {
    if (!validDay(today)) throw const FormatException('兑现日期无效');
    final existing = state.reward(rewardId);
    if (existing == null) return state;
    if (existing.status == 'redeemed') return state;
    final progress = rewardProgress(state, existing);
    if (!progress.unlocked) {
      throw const FormatException('尚未达到解锁条件，继续坚持后再来兑现');
    }
    final nextReward = existing.copyWith(
      status: 'redeemed',
      redeemedOn: today,
      targetTitle: progress.targetLabel,
      note: note != null ? note.trim() : existing.note,
    );
    return upsertReward(state, nextReward);
  }

  static Workspace deleteReward(Workspace state, String id) {
    final updated = state.copyWith(
      rewards: state.rewards.where((r) => r.id != id).toList(),
    );
    validateWorkspace(updated);
    return updated;
  }
}
