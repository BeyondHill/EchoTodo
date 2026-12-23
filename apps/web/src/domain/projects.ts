import type { HabitColor, Project, Task, Workspace } from './model.ts';
import { createTask, stageProgress } from './tasks.ts';

export interface ProjectTemplateStage {
  title: string;
  steps: string[];
}

export interface ProjectTemplate {
  id: string;
  name: string;
  summary: string;
  defaultColor: HabitColor;
  stages: ProjectTemplateStage[];
}

export const PROJECT_COLORS: { id: HabitColor; label: string; hex: string }[] = [
  { id: 'ocean', label: '海蓝', hex: '#4B728F' },
  { id: 'amber', label: '琥珀', hex: '#C68A38' },
  { id: 'terracotta', label: '赤陶', hex: '#C06A4B' },
  { id: 'sage', label: '青苔', hex: '#5D8768' },
  { id: 'lavender', label: '薰衣草', hex: '#7D6A9E' },
];

export function projectColorHex(color?: HabitColor | null): string {
  return PROJECT_COLORS.find((c) => c.id === color)?.hex ?? '#4B728F';
}

export const PROJECT_TEMPLATES: ProjectTemplate[] = [
  {
    id: 'blank',
    name: '空白项目',
    summary: '轻装出发，自由添加阶段与步骤',
    defaultColor: 'ocean',
    stages: [],
  },
  {
    id: 'product-launch',
    name: '产品开发上线',
    summary: '需求、实现、联调与上线回响四个阶段',
    defaultColor: 'ocean',
    stages: [
      { title: '需求与设计', steps: ['梳理核心目标与边界', '确认界面草图与数据契约'] },
      { title: '开发实现', steps: ['搭建核心功能与数据层', '打通关键交互流程'] },
      { title: '测试与上线', steps: ['核心路径回归检查', '发布上线并记录复盘'] },
    ],
  },
  {
    id: 'study-sprint',
    name: '学习备考冲刺',
    summary: '夯实基础、刷题演练、复盘查漏',
    defaultColor: 'sage',
    stages: [
      { title: '梳理知识框架', steps: ['整理目录与重点清单', '完成首轮精读笔记'] },
      { title: '专项练习与模拟', steps: ['按模块完成练习题', '限时模拟并统计薄弱项'] },
      { title: '冲刺复盘', steps: ['重做错题本', '调整作息与考前清单'] },
    ],
  },
  {
    id: 'trip-event',
    name: '旅行活动筹备',
    summary: '路线预算、预订确认、行前打包与回味',
    defaultColor: 'amber',
    stages: [
      { title: '路线与预算', steps: ['确定出行日期与同行人', '列出交通住宿与必去清单'] },
      { title: '预订与确认', steps: ['预订车票/机票与住宿', '预约门票或餐厅'] },
      { title: '行前准备', steps: ['核对证件与行李清单', '整理随行备忘与紧急联络'] },
    ],
  },
];

export function instantiateProjectTemplate(
  projectId: string,
  templateId: string,
  category: Task['category'] = 'work',
): Task[] {
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === templateId);
  if (!tpl || !tpl.stages.length) return [];
  const tasks: Task[] = [];
  for (const st of tpl.stages) {
    const stage = createTask({
      title: st.title,
      kind: 'stage',
      category,
      projectId,
    });
    tasks.push(stage);
    for (const stepTitle of st.steps) {
      tasks.push(
        createTask({
          title: stepTitle,
          kind: 'task',
          category,
          projectId,
          parentId: stage.id,
        }),
      );
    }
  }
  return tasks;
}

export function templateInitialTeamTasks(templateId: string): { title: string; stageTitle: string }[] {
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === templateId);
  if (!tpl || !tpl.stages.length) return [];
  const out: { title: string; stageTitle: string }[] = [];
  for (const st of tpl.stages) {
    for (const step of st.steps) {
      out.push({ title: step, stageTitle: st.title });
    }
  }
  return out;
}

export interface ProjectHealthSummary {
  total: number;
  done: number;
  doing: number;
  todo: number;
  ratio: number;
  stagesTotal: number;
  stagesDone: number;
  overdue: number;
  dueThisWeek: number;
  focusMinutes: number;
  daysRemaining: number | null;
  nextStepTask: Task | null;
}

function addDays(day: string, offset: number): string {
  const [y, m, d] = day.split('-').map(Number);
  const dt = new Date(Date.UTC(y!, m! - 1, d! + offset));
  return dt.toISOString().slice(0, 10);
}

export function diffDays(fromDay: string, toDay: string): number {
  const a = Date.parse(`${fromDay}T00:00:00Z`);
  const b = Date.parse(`${toDay}T00:00:00Z`);
  return Math.round((b - a) / 86400000);
}

export function actionableProjectTasks(tasks: Task[], projectId: string): Task[] {
  const all = tasks.filter((t) => t.projectId === projectId);
  const stageIdsWithChildren = new Set(all.filter((t) => t.parentId).map((t) => t.parentId!));
  return all.filter((t) => !(t.kind === 'stage' && stageIdsWithChildren.has(t.id)));
}

export function projectHealthSummary(
  state: Workspace,
  project: Project,
  today: string,
  focusRecords: { taskId?: string | null; durationMs?: number; minutes?: number }[] = [],
): ProjectHealthSummary {
  const all = state.tasks.filter((t) => t.projectId === project.id);
  const allIds = new Set(all.map((t) => t.id));
  const stages = all.filter((t) => t.kind === 'stage');
  const actionable = actionableProjectTasks(state.tasks, project.id);
  const done = actionable.filter((t) => t.status === 'done').length;
  const doing = actionable.filter((t) => t.status === 'doing').length;
  const todo = actionable.filter((t) => t.status === 'todo').length;
  const weekEnd = addDays(today, 7);
  const overdue = actionable.filter((t) => t.status !== 'done' && !!t.dueOn && t.dueOn < today).length;
  const dueThisWeek = actionable.filter(
    (t) => t.status !== 'done' && !!t.dueOn && t.dueOn >= today && t.dueOn <= weekEnd,
  ).length;
  const focusMinutes = focusRecords
    .filter((r) => r.taskId && allIds.has(r.taskId))
    .reduce((sum, r) => sum + (r.minutes ?? Math.round((r.durationMs ?? 0) / 60000)), 0);
  const daysRemaining = project.dueOn ? diffDays(today, project.dueOn) : null;

  const openTasks = actionable.filter((t) => t.status !== 'done');
  openTasks.sort((a, b) => {
    const aDoing = a.status === 'doing' ? 0 : 1;
    const bDoing = b.status === 'doing' ? 0 : 1;
    if (aDoing !== bDoing) return aDoing - bDoing;
    const aDue = a.dueOn ?? a.scheduledOn ?? '9999-99-99';
    const bDue = b.dueOn ?? b.scheduledOn ?? '9999-99-99';
    if (aDue !== bDue) return aDue.localeCompare(bDue);
    return Number(b.important) - Number(a.important);
  });

  return {
    total: actionable.length,
    done,
    doing,
    todo,
    ratio: actionable.length ? done / actionable.length : project.status === 'completed' ? 1 : 0,
    stagesTotal: stages.length,
    stagesDone: stages.filter((s) => s.status === 'done').length,
    overdue,
    dueThisWeek,
    focusMinutes,
    daysRemaining,
    nextStepTask: openTasks[0] ?? null,
  };
}

export interface ProjectKanbanColumns {
  todo: Task[];
  doing: Task[];
  done: Task[];
}

export function projectKanbanColumns(tasks: Task[], projectId: string): ProjectKanbanColumns {
  const actionable = actionableProjectTasks(tasks, projectId);
  return {
    todo: actionable.filter((t) => t.status === 'todo'),
    doing: actionable.filter((t) => t.status === 'doing'),
    done: actionable.filter((t) => t.status === 'done'),
  };
}

export interface RoadmapStageItem {
  stage: Task;
  children: Task[];
  completed: number;
  total: number;
  ratio: number;
  startOn: string | null;
  dueOn: string | null;
  overdue: boolean;
}

export interface ProjectRoadmapData {
  stages: RoadmapStageItem[];
  looseTasks: Task[];
  rangeStart: string | null;
  rangeEnd: string | null;
}

export function projectRoadmap(tasks: Task[], project: Project, today: string): ProjectRoadmapData {
  const all = tasks.filter((t) => t.projectId === project.id);
  const stageTasks = all.filter((t) => t.kind === 'stage');
  const stageIdSet = new Set(stageTasks.map((s) => s.id));
  const looseTasks = all.filter((t) => t.kind !== 'stage' && (!t.parentId || !stageIdSet.has(t.parentId)));

  const dateCandidates: string[] = [];
  if (project.startOn) dateCandidates.push(project.startOn);
  if (project.dueOn) dateCandidates.push(project.dueOn);

  const stages: RoadmapStageItem[] = stageTasks.map((stage) => {
    const children = all.filter((t) => t.parentId === stage.id);
    const prog = stageProgress(all, stage.id);
    const starts = [stage.startOn, ...children.map((c) => c.startOn ?? c.scheduledOn)].filter(Boolean) as string[];
    const dues = [stage.dueOn, ...children.map((c) => c.dueOn ?? c.scheduledOn)].filter(Boolean) as string[];
    const startOn = starts.length ? starts.sort()[0]! : null;
    const dueOn = dues.length ? dues.sort()[dues.length - 1]! : null;
    if (startOn) dateCandidates.push(startOn);
    if (dueOn) dateCandidates.push(dueOn);
    const overdue = stage.status !== 'done' && !!dueOn && dueOn < today;
    return {
      stage,
      children,
      completed: prog.completed,
      total: prog.total,
      ratio: prog.ratio,
      startOn,
      dueOn,
      overdue,
    };
  });

  dateCandidates.sort();
  return {
    stages,
    looseTasks,
    rangeStart: dateCandidates.length ? dateCandidates[0]! : null,
    rangeEnd: dateCandidates.length ? dateCandidates[dateCandidates.length - 1]! : null,
  };
}
