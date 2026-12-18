import type { HabitColor } from './model.ts';

export type PublicHabitCategory = 'morning' | 'study' | 'fitness' | 'reading' | 'life' | 'other';
export type PublicHabitVisibility = 'public' | 'private';

export const HALL_CATEGORIES: readonly PublicHabitCategory[] = [
  'morning',
  'study',
  'fitness',
  'reading',
  'life',
  'other',
] as const;

export const HALL_CATEGORY_LABELS: Record<PublicHabitCategory, string> = {
  morning: '早起',
  study: '学习',
  fitness: '运动',
  reading: '阅读',
  life: '生活',
  other: '其他',
};

export interface PublicHabitSummary {
  id: string;
  title: string;
  note: string;
  category: PublicHabitCategory;
  color: HabitColor;
  visibility: PublicHabitVisibility;
  maxMembers: number;
  ownerUserId: number;
  ownerUsername: string;
  ownerNickname: string;
  memberCount: number;
  checkedInTodayCount: number;
  totalCheckins: number;
  joined: boolean;
  myRole?: 'owner' | 'member' | '';
  checkedInToday: boolean;
  myTotalDays: number;
  createdAt: string;
  updatedAt: string;
}

export interface TodayParticipant {
  userId: number;
  username: string;
  nickname: string;
  checkedAt: string;
  echoCount: number;
  echoedByMe: boolean;
}

export interface PublicHabitDetail {
  habit: PublicHabitSummary;
  day: string;
  todayParticipants: TodayParticipant[];
  myRecentCheckins: string[];
}

export function hallDisplayName(nickname?: string, username?: string): string {
  const nick = (nickname ?? '').trim();
  if (nick) return nick;
  const user = (username ?? '').trim();
  return user ? `@${user}` : '伙伴';
}

export function hallCapacityText(memberCount: number, maxMembers: number): string {
  if (maxMembers <= 0) return `${memberCount} 人参与`;
  return `${memberCount} / ${maxMembers} 人`;
}

export function isHallHabitFull(item: Pick<PublicHabitSummary, 'memberCount' | 'maxMembers' | 'joined'>): boolean {
  return !item.joined && item.maxMembers > 0 && item.memberCount >= item.maxMembers;
}
