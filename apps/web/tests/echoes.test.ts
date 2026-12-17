import test from 'node:test';
import assert from 'node:assert/strict';
import type { Workspace } from '../src/domain/model.ts';
import type { FocusRecord } from '../src/domain/pomodoro.ts';
import {
  echoMilestones,
  monthlyEchoSummary,
  weeklyEchoTrend,
} from '../src/domain/echoes.ts';

function sampleWorkspace(): Workspace {
  return {
    schemaVersion: 1,
    revision: 5,
    settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
    projects: [
      { id: 'p1', title: '完成个人站', description: '', status: 'completed', building: 'lighthouse' },
      { id: 'p2', title: '进行中项目', description: '', status: 'active', building: 'house' },
    ],
    tasks: [
      {
        id: 's1',
        title: '上线准备阶段',
        description: '',
        nextStep: '',
        kind: 'stage',
        status: 'done',
        important: true,
        urgent: false,
        category: 'work',
        projectId: 'p1',
        parentId: null,
        scheduledOn: '2026-12-10',
        startOn: '2026-12-10',
        dueOn: '2026-12-15',
        reminderAt: null,
        completedAt: '2026-12-15T10:00:00Z',
      },
      {
        id: 'c1',
        title: '配置域名',
        description: '',
        nextStep: '',
        kind: 'task',
        status: 'done',
        important: false,
        urgent: false,
        category: 'work',
        projectId: 'p1',
        parentId: 's1',
        scheduledOn: '2026-12-12',
        startOn: null,
        dueOn: null,
        reminderAt: null,
        completedAt: '2026-12-12T08:00:00Z',
      },
      {
        id: 'c2',
        title: '回归验收',
        description: '',
        nextStep: '',
        kind: 'task',
        status: 'done',
        important: false,
        urgent: false,
        category: 'work',
        projectId: 'p1',
        parentId: 's1',
        scheduledOn: '2026-12-15',
        startOn: null,
        dueOn: null,
        reminderAt: null,
        completedAt: '2026-12-15T09:30:00Z',
      },
      {
        id: 't1',
        title: '阅读一章书',
        description: '',
        nextStep: '',
        kind: 'task',
        status: 'done',
        important: false,
        urgent: false,
        category: 'study',
        projectId: null,
        parentId: null,
        scheduledOn: '2026-12-17',
        startOn: null,
        dueOn: null,
        reminderAt: null,
        completedAt: '2026-12-17T06:00:00Z',
      },
    ],
  };
}

const sampleRecords: FocusRecord[] = [
  {
    id: 'r1',
    taskId: 't1',
    taskTitle: '阅读一章书',
    taskCategory: 'study',
    durationMs: 25 * 60000,
    completedAt: Date.parse('2026-12-17T06:30:00Z'),
  },
  {
    id: 'r2',
    taskId: 'c2',
    taskTitle: '回归验收',
    taskCategory: 'work',
    durationMs: 50 * 60000,
    completedAt: Date.parse('2026-12-15T09:00:00Z'),
  },
];

test('成果纪念汇总已完成项目与跨天总任务，计算完成件数与跨度天数', () => {
  const milestones = echoMilestones(sampleWorkspace());
  assert.equal(milestones.length, 2);
  assert.equal(milestones[0].kind, 'project');
  assert.equal(milestones[0].title, '完成个人站');
  assert.equal(milestones[0].completedCount, 2);
  assert.equal(milestones[0].achievedOn, '2026-12-15');
  assert.equal(milestones[0].spanDays, 4);

  assert.equal(milestones[1].kind, 'stage');
  assert.equal(milestones[1].title, '上线准备阶段');
  assert.equal(milestones[1].completedCount, 2);
  assert.equal(milestones[1].spanDays, 6);
});

test('周趋势与月概览排除有子任务的总任务，避免父子重复计数', () => {
  const ws = sampleWorkspace();
  const week = weeklyEchoTrend(ws.tasks, sampleRecords, '2026-12-17');
  assert.equal(week.days.length, 7);
  // 2026-12-11..12-17 内完成 c1(12-12)、c2(12-15)、t1(12-17)，不含父任务 s1
  assert.equal(week.totalCompleted, 3);
  assert.equal(week.activeDays, 3);
  assert.equal(week.totalFocusMinutes, 75);

  const month = monthlyEchoSummary(ws, sampleRecords, '2026-12-17');
  assert.equal(month.month, '2026-12');
  assert.equal(month.totalCompleted, 3);
  assert.equal(month.milestonesCount, 2);
  assert.equal(month.totalFocusMinutes, 75);
  assert.equal(month.byCategory.find((c) => c.category === 'work')?.count, 2);
  assert.equal(month.byCategory.find((c) => c.category === 'study')?.count, 1);
});
