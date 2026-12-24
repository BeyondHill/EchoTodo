import { readServerSnapshot, readServerWorkspace } from './serverWorkspace.ts';
import type { ServerWorkspace } from './serverWorkspace.ts';

export type BackupSourceKind = 'workspace' | 'cloud-snapshot';

export interface ParsedBackupImport {
  workspace: ServerWorkspace;
  sourceKind: BackupSourceKind;
  projectCount: number;
  taskCount: number;
  habitCount: number;
  rewardCount: number;
  completedCount: number;
  stageCount: number;
  ignoredReviewNotes: boolean;
}

const MAX_IMPORT_BYTES = 5 * 1024 * 1024;
const ALLOWED_TOP_KEYS = new Set([
  'schemaVersion',
  'revision',
  'projects',
  'tasks',
  'habits',
  'rewards',
  'settings',
  'reviewNotes',
]);

function normalizeCandidateWorkspace(raw: Record<string, unknown>): ServerWorkspace {
  if (Object.keys(raw).some((key) => !ALLOWED_TOP_KEYS.has(key))) {
    throw new Error('备份文件包含无法识别的顶层字段；没有替换现有数据');
  }
  if (raw.revision !== undefined && (!Number.isSafeInteger(raw.revision) || (raw.revision as number) < 0)) {
    throw new Error('备份文件版本号无效；没有替换现有数据');
  }
  if (raw.reviewNotes !== undefined && (!raw.reviewNotes || typeof raw.reviewNotes !== 'object' || Array.isArray(raw.reviewNotes))) {
    throw new Error('备份文件回顾备注格式无效；没有替换现有数据');
  }
  const rawSettings = raw.settings;
  if (!rawSettings || typeof rawSettings !== 'object' || Array.isArray(rawSettings)) {
    throw new Error('备份文件缺少有效的 settings 配置；没有替换现有数据');
  }
  const settingsObj = rawSettings as Record<string, unknown>;
  const settings = {
    ...settingsObj,
    dailyEntertainmentMinutes:
      settingsObj.dailyEntertainmentMinutes === undefined ? 90 : settingsObj.dailyEntertainmentMinutes,
  };
  if (!Array.isArray(raw.tasks)) {
    throw new Error('备份文件缺少有效的 tasks 列表；没有替换现有数据');
  }
  const tasks = raw.tasks.map((item) => {
    if (!item || typeof item !== 'object' || Array.isArray(item)) return item;
    const t = item as Record<string, unknown>;
    return {
      ...t,
      urgent: t.urgent === undefined ? false : t.urgent,
      category: t.category === undefined ? 'work' : t.category,
    };
  });
  return readServerWorkspace({
    schemaVersion: raw.schemaVersion,
    projects: raw.projects,
    tasks,
    ...(raw.habits !== undefined ? { habits: raw.habits } : {}),
    ...(raw.rewards !== undefined ? { rewards: raw.rewards } : {}),
    settings,
  });
}

export function parseBackupImport(rawText: string): ParsedBackupImport {
  if (typeof rawText !== 'string' || !rawText.trim()) {
    throw new Error('备份文件内容为空；没有替换现有数据');
  }
  if (new TextEncoder().encode(rawText).length > MAX_IMPORT_BYTES) {
    throw new Error('备份文件超过 5 MB 限制；没有替换现有数据');
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    throw new Error('备份文件不是有效的 JSON 格式；没有替换现有数据');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('备份文件顶层必须是 JSON 对象；没有替换现有数据');
  }
  const record = parsed as Record<string, unknown>;
  let workspace: ServerWorkspace;
  let sourceKind: BackupSourceKind;
  let ignoredReviewNotes = false;

  if ('serverRevision' in record && 'workspace' in record) {
    const snapshot = readServerSnapshot(record);
    workspace = snapshot.workspace;
    sourceKind = 'cloud-snapshot';
  } else {
    ignoredReviewNotes =
      record.reviewNotes !== undefined &&
      record.reviewNotes !== null &&
      typeof record.reviewNotes === 'object' &&
      !Array.isArray(record.reviewNotes) &&
      Object.keys(record.reviewNotes as Record<string, unknown>).length > 0;
    workspace = normalizeCandidateWorkspace(record);
    sourceKind = 'workspace';
  }

  return {
    workspace,
    sourceKind,
    projectCount: workspace.projects.length,
    taskCount: workspace.tasks.length,
    habitCount: workspace.habits?.length ?? 0,
    rewardCount: workspace.rewards?.length ?? 0,
    completedCount: workspace.tasks.filter((t) => t.status === 'done').length,
    stageCount: workspace.tasks.filter((t) => t.kind === 'stage').length,
    ignoredReviewNotes,
  };
}
