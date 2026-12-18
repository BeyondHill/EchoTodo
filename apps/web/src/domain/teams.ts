import type { HabitColor } from './model.ts';

export type TeamRole = 'owner' | 'member';
export type TeamTaskStatus = 'todo' | 'done';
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

export interface TeamTask {
  id: string;
  title: string;
  note: string;
  status: TeamTaskStatus;
  scheduledOn: string | null;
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
  kind: 'joined' | 'checkin' | 'echo' | 'task_done' | 'reward_redeemed';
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
