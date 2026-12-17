import test from 'node:test';
import assert from 'node:assert/strict';
import { parseBackupImport } from '../src/domain/backupImport.ts';

const baseTask = {
  id: 'task-1',
  title: '整理季度复盘',
  description: '核对数据',
  nextStep: '写总结',
  kind: 'task',
  status: 'todo',
  important: true,
  urgent: false,
  category: 'work',
  projectId: 'proj-1',
  parentId: null,
  scheduledOn: '2026-12-17',
  startOn: null,
  dueOn: null,
  reminderAt: null,
  completedAt: null,
};

const baseProject = {
  id: 'proj-1',
  title: '年度整理',
  description: '',
  status: 'active',
  building: 'house',
};

test('解析标准工作区导出与桌面端含 reviewNotes 导出', () => {
  const raw = JSON.stringify({
    schemaVersion: 1,
    revision: 7,
    projects: [baseProject],
    tasks: [baseTask],
    settings: { reduceMotion: true, dailyEntertainmentMinutes: 60 },
    reviewNotes: { '2026-12-17': '保持节奏' },
  });
  const parsed = parseBackupImport(raw);
  assert.equal(parsed.sourceKind, 'workspace');
  assert.equal(parsed.projectCount, 1);
  assert.equal(parsed.taskCount, 1);
  assert.equal(parsed.completedCount, 0);
  assert.equal(parsed.ignoredReviewNotes, true);
  assert.equal(parsed.workspace.settings.reduceMotion, true);
  assert.equal(parsed.workspace.settings.dailyEntertainmentMinutes, 60);
});

test('解析云端快照导出与旧版缺省字段备份', () => {
  const cloudRaw = JSON.stringify({
    serverRevision: 3,
    workspace: {
      schemaVersion: 1,
      projects: [baseProject],
      tasks: [{ ...baseTask, status: 'done', completedAt: '2026-12-17T08:00:00Z' }],
      settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
    },
    recordVersions: { projects: { 'proj-1': 1 }, tasks: { 'task-1': 2 }, settings: 1 },
  });
  const cloudParsed = parseBackupImport(cloudRaw);
  assert.equal(cloudParsed.sourceKind, 'cloud-snapshot');
  assert.equal(cloudParsed.completedCount, 1);

  const legacyTask = { ...baseTask } as Record<string, unknown>;
  delete legacyTask.urgent;
  delete legacyTask.category;
  const legacyRaw = JSON.stringify({
    schemaVersion: 1,
    revision: 1,
    projects: [baseProject],
    tasks: [legacyTask],
    settings: { reduceMotion: false },
  });
  const legacyParsed = parseBackupImport(legacyRaw);
  assert.equal(legacyParsed.workspace.tasks[0].urgent, false);
  assert.equal(legacyParsed.workspace.tasks[0].category, 'work');
  assert.equal(legacyParsed.workspace.settings.dailyEntertainmentMinutes, 90);
});

test('拒绝无效 JSON、重复 ID、断裂关联、状态时间不一致与未知字段', () => {
  assert.throws(() => parseBackupImport('{broken'), /JSON/);
  assert.throws(() => parseBackupImport('[]'), /JSON 对象/);
  assert.throws(
    () =>
      parseBackupImport(
        JSON.stringify({
          schemaVersion: 2,
          projects: [],
          tasks: [],
          settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
        }),
      ),
    /schemaVersion/,
  );
  assert.throws(
    () =>
      parseBackupImport(
        JSON.stringify({
          schemaVersion: 1,
          projects: [],
          tasks: [{ ...baseTask, projectId: 'missing-proj' }],
          settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
        }),
      ),
    /projectId/,
  );
  assert.throws(
    () =>
      parseBackupImport(
        JSON.stringify({
          schemaVersion: 1,
          projects: [baseProject],
          tasks: [{ ...baseTask, status: 'done', completedAt: null }],
          settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
        }),
      ),
    /completedAt/,
  );
  assert.throws(
    () =>
      parseBackupImport(
        JSON.stringify({
          schemaVersion: 1,
          projects: [],
          tasks: [],
          settings: { reduceMotion: false, dailyEntertainmentMinutes: 90 },
          unexpectedField: true,
        }),
      ),
    /无法识别/,
  );
});
