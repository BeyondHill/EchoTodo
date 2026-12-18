import assert from 'node:assert/strict';
import test from 'node:test';
import {
  fromCloudFocusRecord,
  hallEchoMilestones,
  mergeFocusRecords,
  toCloudFocusRecord,
} from '../src/domain/journal.ts';
import type { PublicHabitSummary } from '../src/domain/hall.ts';

test('专注记录云端双向转换与去重合并按完成时间升序排列', () => {
  const local = [
    { id: 'r1', taskId: 't1', taskTitle: '整理代码', taskCategory: 'work' as const, durationMs: 1500000, completedAt: 1734500000000 },
    { id: 'r2', taskId: null, taskTitle: '独立专注', durationMs: 900000, completedAt: 1734505000000 },
  ];
  const cloud = toCloudFocusRecord(local[0]!);
  assert.equal(cloud.title, '整理代码');
  assert.equal(cloud.category, 'work');
  const back = fromCloudFocusRecord(cloud);
  assert.equal(back.id, 'r1');
  assert.equal(back.taskTitle, '整理代码');

  const remote = [
    back,
    { id: 'r0', taskId: null, taskTitle: '清晨阅读', taskCategory: 'study' as const, durationMs: 1200000, completedAt: 1734490000000 },
  ];
  const merged = mergeFocusRecords(local, remote);
  assert.deepEqual(
    merged.map((m) => m.id),
    ['r0', 'r1', 'r2'],
  );
});

test('已加入的大厅打卡累计达到 7/21/50/100 天自动生成回响纪念项', () => {
  const habits: PublicHabitSummary[] = [
    {
      id: 'h1',
      title: '早起喝温水',
      note: '迎接清晨',
      category: 'morning',
      color: 'sage',
      visibility: 'public',
      maxMembers: 50,
      ownerUserId: 1,
      ownerUsername: 'hua',
      ownerNickname: '小花',
      memberCount: 10,
      checkedInTodayCount: 4,
      totalCheckins: 40,
      joined: true,
      myRole: 'owner',
      checkedInToday: true,
      myTotalDays: 23,
      createdAt: '2026-11-01T00:00:00Z',
      updatedAt: '2026-12-18T00:00:00Z',
    },
    {
      id: 'h2',
      title: '夜跑',
      note: '',
      category: 'fitness',
      color: 'ocean',
      visibility: 'public',
      maxMembers: 50,
      ownerUserId: 2,
      ownerUsername: 'qing',
      ownerNickname: '阿青',
      memberCount: 5,
      checkedInTodayCount: 1,
      totalCheckins: 10,
      joined: true,
      myRole: 'member',
      checkedInToday: false,
      myTotalDays: 3,
      createdAt: '2026-12-10T00:00:00Z',
      updatedAt: '2026-12-18T00:00:00Z',
    },
  ];
  const milestones = hallEchoMilestones(habits);
  assert.equal(milestones.length, 1);
  assert.match(milestones[0]!.title, /满 21 天/);
  assert.equal(milestones[0]!.completedCount, 23);
});
