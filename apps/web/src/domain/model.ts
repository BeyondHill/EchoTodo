export type TaskStatus = 'todo' | 'doing' | 'done';
export type TaskCategory = 'work' | 'study' | 'life' | 'entertainment';
export type ProjectStatus = 'active' | 'paused' | 'completed' | 'archived';
export interface Project {
  id: string; title: string; description: string; status: ProjectStatus;
  building: 'house' | 'lighthouse' | 'garden';
}
export interface Task {
  id: string; title: string; description: string; nextStep: string;
  kind: 'task' | 'stage'; status: TaskStatus; important: boolean; urgent?: boolean;
  category: TaskCategory;
  projectId: string | null; parentId: string | null;
  scheduledOn: string | null; startOn: string | null; dueOn: string | null;
  reminderAt: string | null; completedAt: string | null;
}
export interface Workspace {
  schemaVersion: 1; revision: number; projects: Project[]; tasks: Task[];
  settings: { reduceMotion: boolean; dailyEntertainmentMinutes: number };
}
