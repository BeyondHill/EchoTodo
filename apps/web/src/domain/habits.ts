import type { Habit, HabitColor, HabitFrequency, HabitStatus, Workspace } from './model.ts';
import { shiftDay } from './planner.ts';
import { localDate } from './views.ts';

export const HABIT_COLORS: HabitColor[] = ['ocean', 'amber', 'terracotta', 'sage', 'lavender'];

export const HABIT_COLOR_LABELS: Record<HabitColor, string> = {
  ocean: '海盐蓝',
  amber: '暖琥珀',
  terracotta: '陶土橘',
  sage: '鼠尾草绿',
  lavender: '丁香紫',
};

export const HABIT_COLOR_HEX: Record<HabitColor, string> = {
  ocean: '#3c6e91',
  amber: '#b57f24',
  terracotta: '#b85d44',
  sage: '#4d7c60',
  lavender: '#75619c',
};

export const HABIT_FREQUENCY_LABELS: Record<HabitFrequency, string> = {
  daily: '每天',
  weekdays: '工作日',
  weekly: '每周自选',
};

export const HABIT_STATUS_LABELS: Record<HabitStatus, string> = {
  active: '进行中',
  paused: '暂歇',
  archived: '已归档',
};

export const HABIT_MILESTONE_THRESHOLDS = [7, 21, 50, 100] as const;

export interface DailyHabitSummary {
  checked: number;
  total: number;
}

function isValidDay(day: string): boolean {
  return (
    /^\d{4}-\d{2}-\d{2}$/.test(day) &&
    !day.startsWith('0000') &&
    Number.isFinite(Date.parse(day)) &&
    new Date(day).toISOString().slice(0, 10) === day
  );
}

export function normalizeCheckins(checkins: string[]): string[] {
  return [...new Set(checkins)].sort();
}

export function validateHabit(habit: Habit): void {
  const title = habit.title.trim();
  if (!habit.id.trim() || !title) throw new Error('请填写习惯名称');
  if ([...title].length > 100) throw new Error('习惯名称不能超过 100 字');
  if ([...habit.note].length > 500) throw new Error('习惯备注不能超过 500 字');
  if (!HABIT_COLORS.includes(habit.color)) throw new Error('习惯色标无效');
  if (!['daily', 'weekdays', 'weekly'].includes(habit.frequency)) throw new Error('打卡频率无效');
  if (!['active', 'paused', 'archived'].includes(habit.status)) throw new Error('习惯状态无效');
  if (!Number.isInteger(habit.weeklyTarget) || habit.weeklyTarget < 1 || habit.weeklyTarget > 7) {
    throw new Error('每周目标天数须在 1 到 7 之间');
  }
  if (habit.checkins.length > 4000) throw new Error('打卡记录数量超出限制');
  const seen = new Set<string>();
  for (const day of habit.checkins) {
    if (!isValidDay(day) || seen.has(day)) throw new Error('打卡日期无效或重复');
    seen.add(day);
  }
}

export function createHabit(input: Partial<Habit> & Pick<Habit, 'title'>): Habit {
  const habit: Habit = {
    id: crypto.randomUUID(),
    note: '',
    color: 'ocean',
    frequency: 'daily',
    weeklyTarget: 3,
    status: 'active',
    checkins: [],
    ...input,
    title: input.title.trim(),
  };
  habit.note = habit.note.trim();
  habit.checkins = normalizeCheckins(habit.checkins);
  validateHabit(habit);
  return habit;
}

export function upsertHabit(state: Workspace, input: Habit): Workspace {
  const habit: Habit = {
    ...input,
    title: input.title.trim(),
    note: input.note.trim(),
    checkins: normalizeCheckins(input.checkins),
  };
  validateHabit(habit);
  const current = state.habits ?? [];
  const exists = current.some((h) => h.id === habit.id);
  const next = exists ? current.map((h) => (h.id === habit.id ? habit : h)) : [...current, habit];
  const rewards = (state.rewards ?? []).map((r) =>
    r.status === 'active' && r.targetKind === 'habit' && r.targetId === habit.id
      ? { ...r, targetTitle: habit.title }
      : r,
  );
  return { ...state, habits: next, ...(state.rewards !== undefined ? { rewards } : {}) };
}

export function deleteHabit(state: Workspace, id: string): Workspace {
  const habit = (state.habits ?? []).find((h) => h.id === id);
  const nextHabits = (state.habits ?? []).filter((h) => h.id !== id);
  if (state.rewards === undefined) {
    return { ...state, habits: nextHabits };
  }
  const nextRewards = state.rewards
    .filter((r) => !(r.status === 'active' && r.targetKind === 'habit' && r.targetId === id))
    .map((r) =>
      r.status === 'redeemed' && r.targetKind === 'habit' && r.targetId === id
        ? { ...r, targetId: null, targetTitle: r.targetTitle || habit?.title || '' }
        : r,
    );
  return { ...state, habits: nextHabits, rewards: nextRewards };
}

export function checkInHabit(
  state: Workspace,
  habitId: string,
  day: string,
  today?: string,
): Workspace {
  if (!isValidDay(day)) throw new Error('打卡日期无效');
  if (today !== undefined && day !== today) {
    throw new Error('仅支持当天打卡，不支持跨天补卡');
  }
  const existing = (state.habits ?? []).find((h) => h.id === habitId);
  if (!existing || existing.checkins.includes(day)) return state;
  return upsertHabit(state, {
    ...existing,
    checkins: normalizeCheckins([...existing.checkins, day]),
  });
}

export function isHabitCheckedOn(habit: Habit, day: string): boolean {
  return habit.checkins.includes(day);
}

export function habitWeekGoal(habit: Habit): number {
  if (habit.frequency === 'weekdays') return 5;
  if (habit.frequency === 'weekly') return habit.weeklyTarget;
  return 7;
}

export function habitFrequencyCaption(habit: Habit): string {
  if (habit.frequency === 'weekdays') return '工作日';
  if (habit.frequency === 'weekly') return `每周 ${habit.weeklyTarget} 天`;
  return '每天';
}

export function habitWeekCount(habit: Habit, day: string): number {
  const date = new Date(`${day}T12:00:00`);
  if (!Number.isFinite(date.getTime())) return 0;
  const offset = (date.getDay() + 6) % 7;
  const monday = new Date(date);
  monday.setDate(date.getDate() - offset);
  const sunday = new Date(monday);
  sunday.setDate(monday.getDate() + 6);
  const start = localDate(monday);
  const end = localDate(sunday);
  let count = 0;
  for (const item of habit.checkins) {
    if (item >= start && item <= end) count++;
  }
  return count;
}

export function habitMonthCount(habit: Habit, day: string): number {
  const month = day.slice(0, 7);
  return habit.checkins.filter((d) => d.startsWith(month)).length;
}

export function recentCheckinDays(endDay: string, count = 14): string[] {
  const days: string[] = [];
  for (let offset = -(count - 1); offset <= 0; offset++) {
    days.push(shiftDay(endDay, offset));
  }
  return days;
}

export function dailyHabitSummary(state: Workspace, day: string): DailyHabitSummary {
  const active = (state.habits ?? []).filter((h) => h.status === 'active');
  const checked = active.filter((h) => h.checkins.includes(day)).length;
  return { checked, total: active.length };
}

export function nextHabitMilestoneHint(totalDays: number): string {
  for (const threshold of HABIT_MILESTONE_THRESHOLDS) {
    if (totalDays < threshold) {
      return `距 ${threshold} 天回响还差 ${threshold - totalDays} 天`;
    }
  }
  return '已点亮百日回响';
}
