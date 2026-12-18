import type { EchoMilestone } from './echoes.ts';
import type { PublicHabitSummary } from './hall.ts';
import type { TaskCategory } from './model.ts';
import type { FocusRecord } from './pomodoro.ts';

export interface CloudFocusRecord {
  id: string;
  mode: 'focus' | 'countup';
  title: string;
  category: TaskCategory | 'rest';
  taskId: string | null;
  durationMs: number;
  completedAt: string;
  activityByDate?: Record<string, number>;
}

export interface EchoInboxItem {
  id: string;
  source: 'hall_echo' | 'team_event' | string;
  title: string;
  actorName: string;
  message: string;
  habitId?: string;
  teamId?: string;
  createdAt: string;
}

export interface EchoInbox {
  todayReceivedCount: number;
  items: EchoInboxItem[];
}

export function toCloudFocusRecord(record: FocusRecord): CloudFocusRecord {
  return {
    id: record.id,
    mode: 'focus',
    title: record.taskTitle || '独立专注',
    category: record.taskCategory ?? 'work',
    taskId: record.taskId ?? null,
    durationMs: Math.max(1, Math.round(record.durationMs)),
    completedAt: new Date(record.completedAt).toISOString(),
    ...(record.activityByDate && Object.keys(record.activityByDate).length > 0
      ? { activityByDate: record.activityByDate }
      : {}),
  };
}

export function fromCloudFocusRecord(record: CloudFocusRecord): FocusRecord {
  const ts = Date.parse(record.completedAt);
  const category =
    record.category === 'work' ||
    record.category === 'study' ||
    record.category === 'life' ||
    record.category === 'entertainment'
      ? record.category
      : undefined;
  return {
    id: record.id,
    taskId: record.taskId ?? null,
    taskTitle: record.title || '独立专注',
    taskCategory: category,
    durationMs: record.durationMs,
    completedAt: Number.isFinite(ts) ? ts : Date.now(),
    ...(record.activityByDate ? { activityByDate: record.activityByDate } : {}),
  };
}

export function mergeFocusRecords(local: FocusRecord[], remote: FocusRecord[]): FocusRecord[] {
  const map = new Map<string, FocusRecord>();
  for (const item of remote) map.set(item.id, item);
  for (const item of local) {
    if (!map.has(item.id)) map.set(item.id, item);
  }
  return [...map.values()].sort((a, b) => a.completedAt - b.completedAt);
}

const HALL_MILESTONE_TIERS = [100, 50, 21, 7];

export function hallEchoMilestones(myHallHabits: PublicHabitSummary[]): EchoMilestone[] {
  const items: EchoMilestone[] = [];
  for (const habit of myHallHabits) {
    const tier = HALL_MILESTONE_TIERS.find((n) => habit.myTotalDays >= n);
    if (!tier) continue;
    items.push({
      id: `hall-${habit.id}`,
      kind: 'habit',
      title: `${habit.title}（大厅共行 · 满 ${tier} 天）`,
      achievedOn: habit.updatedAt.slice(0, 10),
      completedCount: habit.myTotalDays,
      spanDays: null,
      projectId: null,
      projectTitle: null,
      note: habit.note || undefined,
    });
  }
  return items;
}
