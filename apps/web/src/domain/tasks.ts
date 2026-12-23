import type { Project, Task, Workspace } from './model.ts';
import { isTaskCategory } from './activity.ts';

export function emptyWorkspace(): Workspace {
  return {schemaVersion:1,revision:0,projects:[],tasks:[],habits:[],rewards:[],settings:{reduceMotion:false,dailyEntertainmentMinutes:90}};
}
function isValidDayString(day: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(day) && !day.startsWith('0000') && Number.isFinite(Date.parse(day)) && new Date(day).toISOString().slice(0,10) === day;
}
function validateTask(task: Task) {
  if (!task.title.trim()) throw new Error('请填写任务标题');
  if(task.category!==undefined && !isTaskCategory(task.category))throw new Error('活动类型无效');
  for (const day of [task.startOn,task.scheduledOn,task.dueOn]) {
    if (day && !isValidDayString(day)) throw new Error('日期无效');
  }
  if (task.startOn && task.dueOn && task.startOn > task.dueOn) throw new Error('截止日期不能早于开始日期');
}
export function createTask(input: Partial<Task> & Pick<Task,'title'>): Task {
  const task: Task = {id:crypto.randomUUID(),description:'',nextStep:'',kind:'task',status:'todo',important:false,urgent:false,category:'work',projectId:null,parentId:null,scheduledOn:null,startOn:null,dueOn:null,reminderAt:null,completedAt:null,...input};
  task.title = task.title.trim();
  validateTask(task);
  return task;
}
export function stageProgress(tasks: Task[], stageId: string) {
  const children = tasks.filter(t => t.parentId === stageId);
  const completed = children.filter(t => t.status === 'done').length;
  return {completed,total:children.length,ratio:children.length ? completed/children.length : Number(tasks.find(t => t.id === stageId)?.status === 'done')};
}
function deriveStages(state: Workspace, now: string): Workspace {
  return {...state,tasks:state.tasks.map(task => {
    if (!state.tasks.some(t => t.parentId === task.id)) return task;
    const progress = stageProgress(state.tasks,task.id);
    const status = progress.completed === progress.total ? 'done' : state.tasks.some(t => t.parentId === task.id && t.status !== 'todo') ? 'doing' : 'todo';
    return {...task,status,completedAt:status === 'done' ? task.completedAt ?? now : null};
  })};
}
export function taskProjectIssue(project: Project | undefined, status: Task['status']): string {
  return project?.status === 'completed' && status !== 'done' ? '请先恢复已完成项目，再添加未完成任务' : '';
}
export function upsertTask(state: Workspace, input: Task): Workspace {
  const task = {...input,title:input.title.trim()};
  validateTask(task);
  if (task.projectId && !state.projects.some(p => p.id === task.projectId)) throw new Error('关联项目不存在');
  if (task.parentId) {
    const parent = state.tasks.find(t => t.id === task.parentId);
    if (!parent || parent.kind !== 'stage' || parent.parentId || parent.id === task.id || task.kind === 'stage') throw new Error('只支持总任务下的一级子任务');
    if (parent.projectId !== task.projectId) throw new Error('子任务必须与总任务属于同一项目');
  }
  const children = state.tasks.filter(t => t.parentId === task.id);
  if (children.length && (task.kind !== 'stage' || task.parentId)) throw new Error('已有子任务的总任务不能变为普通任务');
  const projectIssue = taskProjectIssue(state.projects.find(p => p.id === task.projectId),task.status);
  if (projectIssue) throw new Error(projectIssue);
  const tasks = state.tasks.some(t => t.id === task.id) ? state.tasks.map(t => t.id === task.id ? task : t.parentId === task.id ? {...t,projectId:task.projectId} : t) : [...state.tasks,task];
  return deriveStages({...state,tasks},new Date().toISOString());
}
export function setTaskCompletion(state: Workspace, id: string, done: boolean, now: string): Workspace {
  const task = state.tasks.find(t => t.id === id);
  if (!task) throw new Error('任务不存在');
  if (state.tasks.some(t => t.parentId === id)) throw new Error('请通过完成或撤回子任务更新总任务进度');
  if (!done && state.projects.find(p => p.id === task.projectId)?.status === 'completed') throw new Error('请先恢复项目，再撤回完成');
  return deriveStages({...state,tasks:state.tasks.map(t => t.id === id ? {...t,status:done ? 'done' : 'todo',completedAt:done ? t.completedAt ?? now : null} : t)},now);
}
export function updateProject(state: Workspace, project: Project): Workspace {
  const title = project.title.trim();
  if (!title) throw new Error('请填写项目名称');
  const startOn = project.startOn ? project.startOn.trim() : null;
  const dueOn = project.dueOn ? project.dueOn.trim() : null;
  if (startOn && !isValidDayString(startOn)) throw new Error('项目开始日期无效');
  if (dueOn && !isValidDayString(dueOn)) throw new Error('项目截止日期无效');
  if (startOn && dueOn && startOn > dueOn) throw new Error('项目截止日期不能早于开始日期');
  const color = project.color ?? 'ocean';
  if (!['ocean','amber','terracotta','sage','lavender'].includes(color)) throw new Error('项目色标无效');
  const notes = project.notes ?? '';
  if ([...notes].length > 10000) throw new Error('项目备忘最多 10000 字');
  if (project.status === 'completed' && state.tasks.some(t => t.projectId === project.id && t.status !== 'done')) throw new Error('项目仍有未完成事项，请先处理后再结束');
  const normalized: Project = {...project,title,color,startOn,dueOn,notes};
  const nextProjects = state.projects.some(p => p.id === project.id) ? state.projects.map(p => p.id === project.id ? normalized : p) : [...state.projects,normalized];
  if (state.rewards === undefined) return {...state,projects:nextProjects};
  const nextRewards = state.rewards.map(r => r.status === 'active' && r.targetKind === 'project' && r.targetId === project.id ? {...r,targetTitle:title} : r);
  return {...state,projects:nextProjects,rewards:nextRewards};
}
