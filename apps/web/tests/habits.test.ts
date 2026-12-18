import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  checkInHabit,
  createHabit,
  dailyHabitSummary,
  deleteHabit,
  habitMonthCount,
  habitWeekCount,
  isHabitCheckedOn,
  upsertHabit,
} from '../src/domain/habits.ts';
import { emptyWorkspace } from '../src/domain/tasks.ts';
import { echoMilestones } from '../src/domain/echoes.ts';
import { buildWorkspaceChanges } from '../src/domain/workspaceChanges.ts';
import { readServerSnapshot, toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { parseBackupImport } from '../src/domain/backupImport.ts';

test('习惯支持新建、当天一键打卡（不可取消且禁止跨天补卡）与周月统计', () => {
  let ws = emptyWorkspace();
  const h = createHabit({
    id: 'h-water',
    title: '  早起喝温水  ',
    note: ' 唤醒一天 ',
    color: 'sage',
    frequency: 'weekly',
    weeklyTarget: 5,
  });
  ws = upsertHabit(ws, h);
  assert.equal(ws.habits?.length, 1);
  assert.equal(ws.habits?.[0]?.title, '早起喝温水');

  ws = checkInHabit(ws, 'h-water', '2026-12-17', '2026-12-17');
  ws = checkInHabit(ws, 'h-water', '2026-12-15', '2026-12-15');
  ws = checkInHabit(ws, 'h-water', '2026-12-16', '2026-12-16');
  const saved = ws.habits![0]!;
  assert.deepEqual(saved.checkins, ['2026-12-15', '2026-12-16', '2026-12-17']);
  assert.equal(isHabitCheckedOn(saved, '2026-12-17'), true);
  assert.equal(habitWeekCount(saved, '2026-12-17'), 3);
  assert.equal(habitMonthCount(saved, '2026-12-17'), 3);
  assert.deepEqual(dailyHabitSummary(ws, '2026-12-17'), { checked: 1, total: 1 });

  // 打卡成功后再次打卡不会取消
  ws = checkInHabit(ws, 'h-water', '2026-12-17', '2026-12-17');
  assert.deepEqual(ws.habits![0]!.checkins, ['2026-12-15', '2026-12-16', '2026-12-17']);
  assert.throws(
    () => checkInHabit(ws, 'h-water', '2026-12-14', '2026-12-17'),
    /不支持跨天补卡/,
  );

  ws = deleteHabit(ws, 'h-water');
  assert.deepEqual(ws.habits, []);
});

test('累计打卡达到 7/21 天自动写入回响纪念册', () => {
  const days = Array.from({ length: 21 }, (_, idx) => `2026-12-${String(idx + 1).padStart(2, '0')}`);
  const ws = upsertHabit(
    emptyWorkspace(),
    createHabit({ id: 'h-read', title: '睡前阅读', checkins: days }),
  );
  const milestones = echoMilestones(ws);
  assert.equal(milestones.length, 2);
  assert.equal(milestones[0]!.kind, 'habit');
  assert.equal(milestones[0]!.title, '睡前阅读 · 累计 21 天');
  assert.equal(milestones[0]!.achievedOn, '2026-12-21');
  assert.equal(milestones[1]!.title, '睡前阅读 · 累计 7 天');
  assert.equal(milestones[1]!.achievedOn, '2026-12-07');
});

test('云端 diff、快照校验与 JSON 备份导入支持 habits', () => {
  const h1 = createHabit({ id: 'h1', title: '拉伸', checkins: ['2026-12-16'] });
  const h2 = createHabit({ id: 'h2', title: '早睡', color: 'lavender' });
  const current = { ...emptyWorkspace(), revision: 2, habits: [h1] };
  const candidate = {
    ...emptyWorkspace(),
    revision: 2,
    habits: [{ ...h1, checkins: ['2026-12-16', '2026-12-17'] }, h2],
  };
  const changes = buildWorkspaceChanges(current, candidate, {
    projects: {},
    tasks: {},
    habits: { h1: 2 },
    settings: 1,
  });
  assert.equal(changes.habits?.length, 2);
  const byId = new Map(changes.habits!.map((c) => [c.id, c]));
  assert.equal(byId.get('h1')?.expectedVersion, 2);
  assert.deepEqual(byId.get('h1')?.value?.checkins, ['2026-12-16', '2026-12-17']);
  assert.equal(byId.get('h2')?.expectedVersion, 0);

  const snapshot = readServerSnapshot({
    serverRevision: 3,
    workspace: toServerWorkspace(candidate),
    recordVersions: { projects: {}, tasks: {}, habits: { h1: 3, h2: 3 }, settings: 1 },
  });
  assert.equal(snapshot.workspace.habits?.length, 2);

  const imported = parseBackupImport(JSON.stringify(candidate));
  assert.equal(imported.habitCount, 2);
  assert.deepEqual(imported.workspace.habits?.[0]?.checkins, ['2026-12-16', '2026-12-17']);
});
