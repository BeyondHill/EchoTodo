import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkInHabit, createHabit, deleteHabit, upsertHabit } from '../src/domain/habits.ts';
import { emptyWorkspace, updateProject } from '../src/domain/tasks.ts';
import {
  createReward,
  deleteReward,
  featuredHabitReward,
  featuredProjectReward,
  redeemReward,
  rewardProgress,
  unlockedRewardsCount,
  upsertReward,
} from '../src/domain/rewards.ts';
import { echoMilestones } from '../src/domain/echoes.ts';
import { buildWorkspaceChanges } from '../src/domain/workspaceChanges.ts';
import { readServerSnapshot, toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { parseBackupImport } from '../src/domain/backupImport.ts';

test('习惯多档心愿奖励：真实打卡解锁、顺延下一档、不可提前或撤销兑现，且进入回响纪念册', () => {
  let ws = emptyWorkspace();
  const habit = createHabit({ id: 'h-run', title: '夜跑 3 公里' });
  ws = upsertHabit(ws, habit);

  const r1 = createReward({
    id: 'r-2',
    title: '喝一杯手冲咖啡',
    targetKind: 'habit',
    targetId: 'h-run',
    targetDays: 2,
  });
  const r2 = createReward({
    id: 'r-7',
    title: '买一双新跑鞋',
    targetKind: 'habit',
    targetId: 'h-run',
    targetDays: 7,
  });
  ws = upsertReward(ws, r2);
  ws = upsertReward(ws, r1);

  assert.equal(featuredHabitReward(ws, 'h-run')?.id, 'r-2');
  assert.equal(unlockedRewardsCount(ws), 0);
  assert.throws(() => redeemReward(ws, 'r-2', '2026-12-18'), /尚未达成/);

  ws = checkInHabit(ws, 'h-run', '2026-12-17', '2026-12-17');
  assert.equal(unlockedRewardsCount(ws), 0);
  ws = checkInHabit(ws, 'h-run', '2026-12-18', '2026-12-18');
  assert.equal(unlockedRewardsCount(ws), 1);
  assert.equal(rewardProgress(ws, ws.rewards!.find((r) => r.id === 'r-2')!).unlocked, true);

  // 习惯改名同步更新未兑现奖励 targetTitle
  ws = upsertHabit(ws, { ...ws.habits![0]!, title: '慢跑 3 公里' });
  assert.equal(ws.rewards!.find((r) => r.id === 'r-2')?.targetTitle, '慢跑 3 公里');

  // 兑现第一档后自动顺延到第二档，且不可撤销兑现
  ws = redeemReward(ws, 'r-2', '2026-12-18', '跑完太爽了');
  assert.equal(unlockedRewardsCount(ws), 0);
  assert.equal(featuredHabitReward(ws, 'h-run')?.id, 'r-7');
  assert.throws(
    () =>
      upsertReward(ws, {
        ...ws.rewards!.find((r) => r.id === 'r-2')!,
        status: 'active',
        redeemedOn: null,
      }),
    /不可撤销/,
  );

  // 收入回响纪念册
  const milestones = echoMilestones(ws);
  const rewardMilestone = milestones.find((m) => m.kind === 'reward');
  assert.ok(rewardMilestone);
  assert.equal(rewardMilestone.title, '喝一杯手冲咖啡');
  assert.equal(rewardMilestone.projectTitle, '慢跑 3 公里');
  assert.equal(rewardMilestone.note, '跑完太爽了');
  assert.equal(rewardMilestone.achievedOn, '2026-12-18');

  // 删除习惯时清理未兑现奖励，但保留已兑现纪念快照
  ws = deleteHabit(ws, 'h-run');
  assert.equal(ws.rewards!.length, 1);
  assert.equal(ws.rewards![0]!.id, 'r-2');
  assert.equal(ws.rewards![0]!.targetId, null);
  assert.equal(ws.rewards![0]!.targetTitle, '慢跑 3 公里');
});

test('项目完工奖励在项目标记完成后解锁，云端 diff、快照校验与 JSON 备份导入完整支持 rewards', () => {
  let ws = emptyWorkspace();
  ws = updateProject(ws, {
    id: 'p-book',
    title: '写完技术小册',
    description: '',
    status: 'active',
    building: 'house',
  });
  const reward = createReward({
    id: 'r-proj',
    title: '去海边放空两天',
    targetKind: 'project',
    targetId: 'p-book',
  });
  ws = upsertReward(ws, reward);
  assert.equal(featuredProjectReward(ws, 'p-book')?.id, 'r-proj');
  assert.equal(unlockedRewardsCount(ws), 0);

  ws = updateProject(ws, { ...ws.projects[0]!, status: 'completed' });
  assert.equal(unlockedRewardsCount(ws), 1);

  const before = ws;
  const after = redeemReward(ws, 'r-proj', '2026-12-18', '如约完成');
  const changes = buildWorkspaceChanges(before, after, {
    projects: { 'p-book': 2 },
    tasks: {},
    rewards: { 'r-proj': 1 },
    settings: 1,
  });
  assert.equal(changes.rewards?.length, 1);
  assert.equal(changes.rewards![0]!.id, 'r-proj');
  assert.equal(changes.rewards![0]!.expectedVersion, 1);
  assert.equal(changes.rewards![0]!.value?.status, 'redeemed');

  const snapshot = readServerSnapshot({
    serverRevision: 4,
    workspace: toServerWorkspace(after),
    recordVersions: {
      projects: { 'p-book': 2 },
      tasks: {},
      rewards: { 'r-proj': 2 },
      settings: 1,
    },
  });
  assert.equal(snapshot.workspace.rewards?.length, 1);

  const imported = parseBackupImport(JSON.stringify(after));
  assert.equal(imported.rewardCount, 1);
  assert.equal(imported.workspace.rewards?.[0]?.redeemedOn, '2026-12-18');

  const cleaned = deleteReward(after, 'r-proj');
  assert.equal(cleaned.rewards?.length, 0);
});
