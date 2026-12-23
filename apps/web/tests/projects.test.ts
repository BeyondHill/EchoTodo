import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createTask, emptyWorkspace, setTaskCompletion, updateProject, upsertTask } from '../src/domain/tasks.ts';
import {
  instantiateProjectTemplate,
  PROJECT_TEMPLATES,
  projectHealthSummary,
  projectKanbanColumns,
  projectRoadmap,
  templateInitialTeamTasks,
} from '../src/domain/projects.ts';
import { readServerWorkspace, toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { parseBackupImport } from '../src/domain/backupImport.ts';
import { buildWorkspaceChanges } from '../src/domain/workspaceChanges.ts';

test('项目扩展字段校验、默认值兼容旧备份与增量同步', () => {
  const legacyJson = JSON.stringify({
    schemaVersion: 1,
    projects: [{ id: 'p1', title: '旧项目', description: '说明', status: 'active', building: 'house' }],
    tasks: [],
    settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
  });
  const parsed = parseBackupImport(legacyJson);
  assert.equal(parsed.projectCount, 1);
  assert.equal(parsed.workspace.projects[0]?.color, 'ocean');
  assert.equal(parsed.workspace.projects[0]?.startOn, null);
  assert.equal(parsed.workspace.projects[0]?.dueOn, null);
  assert.equal(parsed.workspace.projects[0]?.notes, '');

  let ws = emptyWorkspace();
  assert.throws(
    () =>
      updateProject(ws, {
        id: 'p-bad',
        title: '日期倒挂',
        description: '',
        status: 'active',
        building: 'house',
        startOn: '2026-12-28',
        dueOn: '2026-12-20',
      }),
    /截止日期不能早于开始日期/,
  );

  ws = updateProject(ws, {
    id: 'p1',
    title: '冬季上线',
    description: '打通看板与路线图',
    status: 'active',
    building: 'house',
    color: 'sage',
    startOn: '2026-12-20',
    dueOn: '2026-12-31',
    notes: '每周五复盘',
  });
  const serverWs = readServerWorkspace(toServerWorkspace(ws));
  assert.equal(serverWs.projects[0]?.color, 'sage');
  assert.equal(serverWs.projects[0]?.notes, '每周五复盘');

  const next = updateProject(ws, { ...ws.projects[0]!, notes: '上线完成复盘' });
  const diff = buildWorkspaceChanges(ws, next, { projects: { p1: 1 }, tasks: {}, settings: 1 });
  assert.equal(diff.projects.length, 1);
  assert.equal(diff.projects[0]?.value?.notes, '上线完成复盘');
});

test('项目模板实例化、健康概览、看板分列与阶段路线图', () => {
  assert.equal(PROJECT_TEMPLATES.length, 4);
  assert.ok(templateInitialTeamTasks('product-launch').length >= 4);

  let ws = emptyWorkspace();
  ws = updateProject(ws, {
    id: 'proj-1',
    title: '产品上线',
    description: '年底冲刺',
    status: 'active',
    building: 'house',
    color: 'amber',
    startOn: '2026-12-20',
    dueOn: '2026-12-30',
  });

  const starter = instantiateProjectTemplate('proj-1', 'product-launch');
  for (const t of starter) ws = upsertTask(ws, t);

  const leaves = ws.tasks.filter((t) => t.parentId !== null);
  assert.equal(leaves.length, 6);

  // 完成第一条、把第二条设为 doing 且逾期
  ws = setTaskCompletion(ws, leaves[0]!.id, true, '2026-12-23T08:00:00Z');
  ws = upsertTask(ws, { ...leaves[1]!, status: 'doing', dueOn: '2026-12-21' });
  // 新增一条零散任务，本周到期
  ws = upsertTask(
    ws,
    createTask({
      id: 'loose-1',
      title: '准备发布公告',
      projectId: 'proj-1',
      dueOn: '2026-12-25',
    }),
  );

  const health = projectHealthSummary(ws, ws.projects[0]!, '2026-12-23', [
    { taskId: leaves[0]!.id, minutes: 25 },
    { taskId: 'loose-1', minutes: 15 },
    { taskId: 'other', minutes: 40 },
  ]);
  assert.equal(health.total, 7);
  assert.equal(health.done, 1);
  assert.equal(health.doing, 1);
  assert.equal(health.overdue, 1);
  assert.equal(health.dueThisWeek, 1);
  assert.equal(health.stagesTotal, 3);
  assert.equal(health.focusMinutes, 40);
  assert.equal(health.daysRemaining, 7);
  assert.equal(health.nextStepTask?.id, leaves[1]!.id);

  const kanban = projectKanbanColumns(ws.tasks, 'proj-1');
  assert.equal(kanban.todo.length, 5);
  assert.equal(kanban.doing.length, 1);
  assert.equal(kanban.done.length, 1);

  const roadmap = projectRoadmap(ws.tasks, ws.projects[0]!, '2026-12-23');
  assert.equal(roadmap.stages.length, 3);
  assert.equal(roadmap.looseTasks.length, 1);
  assert.equal(roadmap.stages[0]?.completed, 1);
  assert.equal(roadmap.stages[0]?.overdue, true);
  assert.equal(roadmap.rangeStart, '2026-12-20');
  assert.equal(roadmap.rangeEnd, '2026-12-30');
});
