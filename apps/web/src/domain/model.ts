export type TaskStatus = 'todo' | 'doing' | 'done';
export type TaskCategory = 'work' | 'study' | 'life' | 'entertainment';
export type ProjectStatus = 'active' | 'paused' | 'completed' | 'archived';
export type HabitColor = 'ocean' | 'amber' | 'terracotta' | 'sage' | 'lavender';
export type HabitFrequency = 'daily' | 'weekdays' | 'weekly';
export type HabitStatus = 'active' | 'paused' | 'archived';
export type RewardTargetKind = 'habit' | 'project';
export type RewardStatus = 'active' | 'redeemed';
export interface Project {
  id: string; title: string; description: string; status: ProjectStatus;
  building: 'house' | 'lighthouse' | 'garden';
  color?: HabitColor;
  startOn?: string | null;
  dueOn?: string | null;
  notes?: string;
}
export interface Task {
  id: string; title: string; description: string; nextStep: string;
  kind: 'task' | 'stage'; status: TaskStatus; important: boolean; urgent?: boolean;
  category: TaskCategory;
  projectId: string | null; parentId: string | null;
  scheduledOn: string | null; startOn: string | null; dueOn: string | null;
  reminderAt: string | null; completedAt: string | null;
}
export interface Habit {
  id: string;
  title: string;
  note: string;
  color: HabitColor;
  frequency: HabitFrequency;
  weeklyTarget: number;
  status: HabitStatus;
  checkins: string[];
}
export interface Reward {
  id: string;
  title: string;
  note: string;
  targetKind: RewardTargetKind;
  targetId: string | null;
  targetTitle: string;
  targetDays: number | null;
  status: RewardStatus;
  redeemedOn: string | null;
}
export interface Workspace {
  schemaVersion: 1; revision: number; projects: Project[]; tasks: Task[];
  habits?: Habit[];
  rewards?: Reward[];
  settings: { reduceMotion: boolean; dailyEntertainmentMinutes: number };
}
