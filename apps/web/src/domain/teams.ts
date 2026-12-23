import type { HabitColor } from './model.ts';

export type TeamRole = 'owner' | 'member';
export type TeamTaskStatus = 'todo' | 'doing' | 'done';
export type TeamProjectStatus = 'active' | 'paused' | 'completed' | 'archived';
export type TeamRewardTargetKind = 'habit_checkins' | 'tasks_done';

export interface TeamSummary {
  id: string;
  name: string;
  motto: string;
  inviteCode: string;
  myRole: TeamRole;
  memberCount: number;
  checkedInTodayCount: number;
  pendingTaskCount: number;
  unlockedRewardCount: number;
}

export interface TeamMember {
  userId: string;
  username: string;
  nickname: string;
  role: TeamRole;
  joinedAt: string;
}

export interface TeamHabitCheckin {
  userId: string;
  username: string;
  nickname: string;
  day: string;
  echoCount: number;
  echoedByMe: boolean;
}

export interface TeamHabit {
  id: string;
  title: string;
  note: string;
  color: HabitColor;
  status: 'active' | 'archived';
  createdBy: string;
  totalCheckins: number;
  myCheckedToday: boolean;
  myTotalDays: number;
  todayCheckins: TeamHabitCheckin[];
}

export interface TeamProject {
  id: string;
  title: string;
  description: string;
  color: HabitColor;
  status: TeamProjectStatus;
  startOn: string | null;
  dueOn: string | null;
  notes: string;
  createdBy: string;
  totalTasks: number;
  doingTasks: number;
  doneTasks: number;
  overdueTasks: number;
}

export interface MyTeamProjectItem {
  teamId: string;
  teamName: string;
  project: TeamProject;
}

export interface TeamTask {
  id: string;
  projectId: string | null;
  projectTitle?: string | null;
  title: string;
  note: string;
  stageTitle: string;
  status: TeamTaskStatus;
  scheduledOn: string | null;
  dueOn: string | null;
  assigneeUserId: string | null;
  assigneeName: string | null;
  completedByUserId: string | null;
  completedByName: string | null;
  completedAt: string | null;
  createdBy: string;
  version: number;
}

export interface TeamReward {
  id: string;
  title: string;
  note: string;
  targetKind: TeamRewardTargetKind;
  habitId: string | null;
  targetCount: number;
  currentCount: number;
  unlocked: boolean;
  status: 'active' | 'redeemed';
  redeemedOn: string | null;
  redeemedByName: string | null;
  createdBy: string;
}

export interface TeamEchoEvent {
  id: string;
  kind: 'joined' | 'checkin' | 'echo' | 'task_done' | 'reward_redeemed' | 'project_created' | 'project_done';
  actorUserId: string;
  actorName: string;
  message: string;
  createdAt: string;
}

export interface TeamDetail {
  team: TeamSummary;
  day: string;
  members: TeamMember[];
  habits: TeamHabit[];
  projects: TeamProject[];
  tasks: TeamTask[];
  rewards: TeamReward[];
  echoes: TeamEchoEvent[];
}

export interface MyTeamTaskItem {
  teamId: string;
  teamName: string;
  task: TeamTask;
}

export function memberDisplayName(member: { nickname: string; username: string }): string {
  return member.nickname.trim() || member.username;
}
