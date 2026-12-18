import type { Habit, Project, Reward, RewardStatus, RewardTargetKind, Workspace } from './model.ts';

export const REWARD_PRESET_DAYS = [7, 14, 21, 30, 50, 100] as const;

export const REWARD_TARGET_KIND_LABELS: Record<RewardTargetKind, string> = {
  habit: '习惯打卡',
  project: '项目完成',
};

export const REWARD_STATUS_LABELS: Record<RewardStatus, string> = {
  active: '进行中',
  redeemed: '已兑现',
};

export interface RewardProgress {
  current: number;
  target: number;
  ratio: number;
  unlocked: boolean;
  label: string;
  targetName: string;
}

function isValidDay(day: string): boolean {
  return (
    /^\d{4}-\d{2}-\d{2}$/.test(day) &&
    !day.startsWith('0000') &&
    Number.isFinite(Date.parse(day)) &&
    new Date(day).toISOString().slice(0, 10) === day
  );
}

export function validateReward(reward: Reward, state?: Workspace): void {
  const title = reward.title.trim();
  if (!reward.id.trim() || !title) throw new Error('请填写奖励内容');
  if ([...reward.id].length > 128) throw new Error('奖励标识超出限制');
  if ([...title].length > 100) throw new Error('奖励内容不能超过 100 字');
  if ([...reward.note].length > 500) throw new Error('奖励备注不能超过 500 字');
  if (reward.targetKind !== 'habit' && reward.targetKind !== 'project') {
    throw new Error('奖励绑定目标类型无效');
  }
  if (reward.status !== 'active' && reward.status !== 'redeemed') {
    throw new Error('奖励状态无效');
  }
  if ([...reward.targetTitle].length > 200) throw new Error('关联目标名称不能超过 200 字');
  if (reward.targetKind === 'habit') {
    if (
      reward.targetDays === null ||
      !Number.isInteger(reward.targetDays) ||
      reward.targetDays < 1 ||
      reward.targetDays > 3650
    ) {
      throw new Error('习惯奖励的目标天数须在 1 到 3650 之间');
    }
  } else if (reward.targetDays !== null) {
    throw new Error('项目奖励不需要设置目标天数');
  }
  if (reward.status === 'active') {
    if (!reward.targetId || !reward.targetId.trim()) {
      throw new Error('请选择奖励关联的目标');
    }
    if (reward.redeemedOn !== null) {
      throw new Error('未兑现的奖励不能包含兑现日期');
    }
    if (state) {
      if (reward.targetKind === 'habit') {
        if (!(state.habits ?? []).some((h) => h.id === reward.targetId)) {
          throw new Error('关联的习惯不存在');
        }
      } else {
        if (!state.projects.some((p) => p.id === reward.targetId)) {
          throw new Error('关联的项目不存在');
        }
      }
    }
  } else {
    if (!reward.redeemedOn || !isValidDay(reward.redeemedOn)) {
      throw new Error('已兑现奖励缺少有效的兑现日期');
    }
  }
}

export function rewardProgress(state: Workspace, reward: Reward): RewardProgress {
  if (reward.targetKind === 'habit') {
    const habit: Habit | undefined = reward.targetId
      ? (state.habits ?? []).find((h) => h.id === reward.targetId)
      : undefined;
    const target = reward.targetDays ?? 1;
    const current =
      reward.status === 'redeemed' && !habit ? target : (habit?.checkins.length ?? 0);
    const ratio = target > 0 ? Math.min(1, current / target) : 0;
    const unlocked = reward.status === 'redeemed' || current >= target;
    const targetName = habit?.title ?? (reward.targetTitle || '已删除的习惯');
    const label =
      reward.status === 'redeemed'
        ? `达成 ${target} 天`
        : unlocked
          ? `已达标 ${current} / ${target} 天`
          : `已打卡 ${current} / ${target} 天`;
    return { current, target, ratio, unlocked, label, targetName };
  }

  const project: Project | undefined = reward.targetId
    ? state.projects.find((p) => p.id === reward.targetId)
    : undefined;
  const targetName = project?.title ?? (reward.targetTitle || '已删除的项目');
  if (reward.status === 'redeemed' && !project) {
    return {
      current: 1,
      target: 1,
      ratio: 1,
      unlocked: true,
      label: '项目已完成',
      targetName,
    };
  }
  const parents = new Set(state.tasks.map((t) => t.parentId).filter(Boolean));
  const leaves = project
    ? state.tasks.filter((t) => t.projectId === project.id && !parents.has(t.id))
    : [];
  const doneCount = leaves.filter((t) => t.status === 'done').length;
  const totalCount = leaves.length;
  const completed = project?.status === 'completed';
  const ratio = completed ? 1 : totalCount > 0 ? Math.min(0.95, doneCount / totalCount) : 0;
  const label = completed
    ? '项目已完成，可兑现'
    : totalCount > 0
      ? `项目进度 ${doneCount} / ${totalCount} 件`
      : '等待项目标记完成';
  return {
    current: completed ? Math.max(doneCount, 1) : doneCount,
    target: completed ? Math.max(totalCount, 1) : Math.max(totalCount, 1),
    ratio,
    unlocked: reward.status === 'redeemed' || completed,
    label,
    targetName,
  };
}

export function featuredHabitReward(state: Workspace, habitId: string): Reward | null {
  const active = (state.rewards ?? []).filter(
    (r) => r.status === 'active' && r.targetKind === 'habit' && r.targetId === habitId,
  );
  if (!active.length) return null;
  const unlocked = active
    .filter((r) => rewardProgress(state, r).unlocked)
    .sort((a, b) => (a.targetDays ?? 0) - (b.targetDays ?? 0));
  if (unlocked.length) return unlocked[0]!;
  return [...active].sort((a, b) => (a.targetDays ?? 0) - (b.targetDays ?? 0))[0]!;
}

export function featuredProjectReward(state: Workspace, projectId: string): Reward | null {
  const active = (state.rewards ?? []).filter(
    (r) => r.status === 'active' && r.targetKind === 'project' && r.targetId === projectId,
  );
  if (!active.length) return null;
  const unlocked = active.filter((r) => rewardProgress(state, r).unlocked);
  return unlocked[0] ?? active[0]!;
}

export function unlockedRewardsCount(state: Workspace): number {
  return (state.rewards ?? []).filter(
    (r) => r.status === 'active' && rewardProgress(state, r).unlocked,
  ).length;
}

export function createReward(
  input: Partial<Reward> & Pick<Reward, 'title' | 'targetKind' | 'targetId'>,
): Reward {
  const reward: Reward = {
    id: crypto.randomUUID(),
    note: '',
    targetTitle: '',
    targetDays: input.targetKind === 'habit' ? 7 : null,
    status: 'active',
    redeemedOn: null,
    ...input,
    title: input.title.trim(),
  };
  reward.note = reward.note.trim();
  reward.targetTitle = reward.targetTitle.trim();
  if (reward.targetKind === 'project') {
    reward.targetDays = null;
  }
  validateReward(reward);
  return reward;
}

export function upsertReward(state: Workspace, input: Reward): Workspace {
  const current = state.rewards ?? [];
  const existing = current.find((r) => r.id === input.id);
  if (existing && existing.status === 'redeemed' && input.status !== 'redeemed') {
    throw new Error('已兑现的奖励不可撤销');
  }
  let targetTitle = input.targetTitle.trim();
  if (input.targetId) {
    if (input.targetKind === 'habit') {
      const habit = (state.habits ?? []).find((h) => h.id === input.targetId);
      if (habit) targetTitle = habit.title;
    } else {
      const project = state.projects.find((p) => p.id === input.targetId);
      if (project) targetTitle = project.title;
    }
  }
  const normalized: Reward = {
    ...input,
    title: input.title.trim(),
    note: input.note.trim(),
    targetTitle,
    targetDays: input.targetKind === 'habit' ? input.targetDays : null,
    redeemedOn: input.status === 'redeemed' ? input.redeemedOn : null,
  };
  validateReward(normalized, state);
  if (!existing && current.length >= 200) {
    throw new Error('心愿奖励数量已达上限');
  }
  const next = existing
    ? current.map((r) => (r.id === normalized.id ? normalized : r))
    : [...current, normalized];
  return { ...state, rewards: next };
}

export function redeemReward(
  state: Workspace,
  rewardId: string,
  today: string,
  note?: string,
): Workspace {
  if (!isValidDay(today)) throw new Error('兑现日期无效');
  const current = state.rewards ?? [];
  const existing = current.find((r) => r.id === rewardId);
  if (!existing) throw new Error('心愿奖励不存在');
  if (existing.status === 'redeemed') return state;
  const progress = rewardProgress(state, existing);
  if (!progress.unlocked) {
    throw new Error('目标尚未达成，还不能兑现这项奖励');
  }
  const updated: Reward = {
    ...existing,
    note: note !== undefined ? note.trim() : existing.note,
    targetTitle: progress.targetName || existing.targetTitle,
    status: 'redeemed',
    redeemedOn: today,
  };
  validateReward(updated, state);
  return {
    ...state,
    rewards: current.map((r) => (r.id === rewardId ? updated : r)),
  };
}

export function deleteReward(state: Workspace, rewardId: string): Workspace {
  return {
    ...state,
    rewards: (state.rewards ?? []).filter((r) => r.id !== rewardId),
  };
}
