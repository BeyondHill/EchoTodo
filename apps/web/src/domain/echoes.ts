import type { Task, TaskCategory, Workspace } from './model.ts';
import type { FocusRecord } from './pomodoro.ts';
import { HABIT_MILESTONE_THRESHOLDS } from './habits.ts';
import { shiftDay } from './planner.ts';
import { localDate } from './views.ts';

export interface EchoMilestone {
  id: string;
  kind: 'project' | 'stage' | 'habit' | 'reward';
  title: string;
  projectId: string | null;
  projectTitle: string | null;
  achievedOn: string;
  completedCount: number;
  spanDays: number | null;
  note?: string;
}

export interface EchoDayPoint {
  day: string;
  label: string;
  completedCount: number;
  focusMinutes: number;
}

export interface WeeklyEchoTrend {
  days: EchoDayPoint[];
  totalCompleted: number;
  activeDays: number;
  totalFocusMinutes: number;
  maxCompleted: number;
}

export interface CategoryStat {
  category: TaskCategory;
  label: string;
  count: number;
}

export interface MonthlyEchoSummary {
  month: string;
  totalCompleted: number;
  activeDays: number;
  totalFocusMinutes: number;
  milestonesCount: number;
  byCategory: CategoryStat[];
}

const categoryLabels: Record<TaskCategory, string> = {
  work: '工作',
  study: '学习',
  life: '生活',
  entertainment: '娱乐',
};

const categoryOrder: TaskCategory[] = ['work', 'study', 'life', 'entertainment'];

function completedDay(task: Task): string | null {
  if (task.status !== 'done' || !task.completedAt) return null;
  const time = Date.parse(task.completedAt);
  return Number.isFinite(time) ? localDate(new Date(time)) : null;
}

function spanBetween(startDay: string | null, endDay: string): number | null {
  if (!startDay || !endDay || startDay > endDay) return null;
  const diff = Math.round((Date.parse(`${endDay}T00:00:00Z`) - Date.parse(`${startDay}T00:00:00Z`)) / 86400000);
  return diff >= 0 ? diff + 1 : null;
}

function focusMinutesByDay(records: FocusRecord[]): Map<string, number> {
  const msByDay = new Map<string, number>();
  for (const record of records) {
    if (record.activityByDate) {
      for (const [day, ms] of Object.entries(record.activityByDate)) {
        msByDay.set(day, (msByDay.get(day) ?? 0) + ms);
      }
    } else {
      const day = localDate(new Date(record.completedAt));
      msByDay.set(day, (msByDay.get(day) ?? 0) + record.durationMs);
    }
  }
  const minutes = new Map<string, number>();
  for (const [day, ms] of msByDay) {
    minutes.set(day, Math.round(ms / 60000));
  }
  return minutes;
}

export function echoMilestones(state: Workspace): EchoMilestone[] {
  const projectsById = new Map(state.projects.map((p) => [p.id, p]));
  const parents = new Set(state.tasks.map((t) => t.parentId).filter(Boolean));
  const milestones: EchoMilestone[] = [];

  for (const project of state.projects) {
    if (project.status !== 'completed') continue;
    const leaves = state.tasks.filter((t) => t.projectId === project.id && !parents.has(t.id));
    const doneDays = leaves.map(completedDay).filter((d): d is string => d !== null).sort();
    const achievedOn = doneDays.length ? doneDays[doneDays.length - 1]! : '';
    const startCandidates = [
      ...leaves.map((t) => t.startOn).filter((d): d is string => !!d),
      ...leaves.map((t) => t.scheduledOn).filter((d): d is string => !!d),
      ...doneDays,
    ].sort();
    const earliest = startCandidates.length ? startCandidates[0]! : null;
    milestones.push({
      id: project.id,
      kind: 'project',
      title: project.title,
      projectId: project.id,
      projectTitle: project.title,
      achievedOn,
      completedCount: leaves.filter((t) => t.status === 'done').length,
      spanDays: achievedOn ? spanBetween(earliest, achievedOn) : null,
    });
  }

  for (const task of state.tasks) {
    if (task.kind !== 'stage' || task.status !== 'done') continue;
    const children = state.tasks.filter((t) => t.parentId === task.id);
    const childDoneDays = children.map(completedDay).filter((d): d is string => d !== null).sort();
    const achievedOn = completedDay(task) ?? (childDoneDays.length ? childDoneDays[childDoneDays.length - 1]! : '');
    const startCandidates = [
      task.startOn,
      task.scheduledOn,
      ...children.map((t) => t.startOn),
      ...children.map((t) => t.scheduledOn),
      ...childDoneDays,
    ].filter((d): d is string => !!d).sort();
    const earliest = startCandidates.length ? startCandidates[0]! : null;
    const project = task.projectId ? projectsById.get(task.projectId) ?? null : null;
    milestones.push({
      id: task.id,
      kind: 'stage',
      title: task.title,
      projectId: task.projectId,
      projectTitle: project?.title ?? null,
      achievedOn,
      completedCount: children.length ? children.filter((t) => t.status === 'done').length : 1,
      spanDays: achievedOn ? spanBetween(earliest, achievedOn) : null,
    });
  }

  for (const habit of state.habits ?? []) {
    const days = [...habit.checkins].sort();
    for (const threshold of HABIT_MILESTONE_THRESHOLDS) {
      if (days.length < threshold) break;
      const achievedOn = days[threshold - 1]!;
      milestones.push({
        id: `habit:${habit.id}:${threshold}`,
        kind: 'habit',
        title: `${habit.title} · 累计 ${threshold} 天`,
        projectId: null,
        projectTitle: null,
        achievedOn,
        completedCount: threshold,
        spanDays: spanBetween(days[0]!, achievedOn),
      });
    }
  }

  for (const reward of state.rewards ?? []) {
    if (reward.status !== 'redeemed') continue;
    milestones.push({
      id: `reward:${reward.id}`,
      kind: 'reward',
      title: reward.title,
      projectId: reward.targetKind === 'project' ? reward.targetId : null,
      projectTitle: reward.targetTitle || null,
      achievedOn: reward.redeemedOn ?? '',
      completedCount: reward.targetDays ?? 1,
      spanDays: null,
      ...(reward.note ? { note: reward.note } : {}),
    });
  }

  return milestones.sort((a, b) => {
    if (a.achievedOn !== b.achievedOn) return b.achievedOn.localeCompare(a.achievedOn);
    if (a.kind !== b.kind) {
      const rank = { project: 0, stage: 1, habit: 2, reward: 3 };
      return rank[a.kind] - rank[b.kind];
    }
    return a.title.localeCompare(b.title, 'zh-CN');
  });
}

export function weeklyEchoTrend(
  tasks: Task[],
  records: FocusRecord[],
  endDay: string,
): WeeklyEchoTrend {
  const parents = new Set(tasks.map((t) => t.parentId).filter(Boolean));
  const counts = new Map<string, number>();
  for (const task of tasks) {
    if (parents.has(task.id)) continue;
    const day = completedDay(task);
    if (day) counts.set(day, (counts.get(day) ?? 0) + 1);
  }
  const focusByDay = focusMinutesByDay(records);
  const days: EchoDayPoint[] = [];
  let totalCompleted = 0;
  let activeDays = 0;
  let totalFocusMinutes = 0;
  let maxCompleted = 0;
  for (let offset = -6; offset <= 0; offset++) {
    const day = shiftDay(endDay, offset);
    const completedCount = counts.get(day) ?? 0;
    const focusMinutes = focusByDay.get(day) ?? 0;
    totalCompleted += completedCount;
    totalFocusMinutes += focusMinutes;
    if (completedCount > 0 || focusMinutes > 0) activeDays++;
    if (completedCount > maxCompleted) maxCompleted = completedCount;
    days.push({ day, label: day.slice(5), completedCount, focusMinutes });
  }
  return { days, totalCompleted, activeDays, totalFocusMinutes, maxCompleted };
}

export function monthlyEchoSummary(
  state: Workspace,
  records: FocusRecord[],
  monthDay: string,
): MonthlyEchoSummary {
  const month = monthDay.slice(0, 7);
  const parents = new Set(state.tasks.map((t) => t.parentId).filter(Boolean));
  const active = new Set<string>();
  const categoryCounts: Record<TaskCategory, number> = {
    work: 0,
    study: 0,
    life: 0,
    entertainment: 0,
  };
  let totalCompleted = 0;
  for (const task of state.tasks) {
    if (parents.has(task.id)) continue;
    const day = completedDay(task);
    if (!day || !day.startsWith(month)) continue;
    totalCompleted++;
    active.add(day);
    categoryCounts[task.category]++;
  }
  const focusByDay = focusMinutesByDay(records);
  let totalFocusMinutes = 0;
  for (const [day, mins] of focusByDay) {
    if (!day.startsWith(month)) continue;
    totalFocusMinutes += mins;
    if (mins > 0) active.add(day);
  }
  const milestonesCount = echoMilestones(state).filter((m) =>
    m.achievedOn.startsWith(month),
  ).length;
  const byCategory: CategoryStat[] = categoryOrder.map((category) => ({
    category,
    label: categoryLabels[category],
    count: categoryCounts[category],
  }));
  return {
    month,
    totalCompleted,
    activeDays: active.size,
    totalFocusMinutes,
    milestonesCount,
    byCategory,
  };
}
