import type { Task } from './model.ts';
import { taskSchedulePeriod } from './taskSchedule.ts';
type DateWindow = {from:string;through:string};
function overlaps(task:Task,window:DateWindow) {
  const period=taskSchedulePeriod(task);
  return !!period && period.from<=window.through && period.through>=window.from;
}
export type TaskView = 'today' | 'overdue' | 'future' | 'inbox' | 'done';
export type TaskQuadrant = 'do' | 'plan' | 'handle' | 'defer';
export type OverviewRange = 'all' | 'three-days' | 'week' | 'month';
export type OverviewStatus = 'pending' | 'done' | 'all';
export function selectTaskOverview(tasks:Task[],today:string,filters:{range?:OverviewRange;status?:OverviewStatus;projectId?:string|null}={}) {
  const scoped=tasks.filter(task=>filters.projectId===undefined || task.projectId===filters.projectId);
  const range=filters.range ?? 'all';
  const status=filters.status ?? 'pending';
  const start=new Date(`${today}T12:00:00`);
  const end=new Date(start);
  if(range==='three-days')end.setDate(end.getDate()+2);
  if(range==='week') {
    start.setDate(start.getDate()-(start.getDay()+6)%7);
    end.setTime(start.getTime());
    end.setDate(start.getDate()+6);
  }
  if(range==='month') {
    start.setDate(1);
    end.setMonth(end.getMonth()+1,0);
  }
  const from=localDate(start);
  const through=localDate(end);
  return {
    tasks:scoped.filter(task=>(status==='all' || (status==='done' ? task.status==='done' : task.status!=='done'))
      && (range==='all' || overlaps(task,{from,through})))
      .sort((a,b)=>Number(a.status==='done')-Number(b.status==='done') || Number(b.important)-Number(a.important) || (taskSchedulePeriod(a)?.from ?? '9999').localeCompare(taskSchedulePeriod(b)?.from ?? '9999')),
    overdueCount:scoped.filter(task=>task.status!=='done' && !!taskSchedulePeriod(task) && taskSchedulePeriod(task)!.through<today).length,
    inboxCount:scoped.filter(task=>task.status!=='done' && !taskSchedulePeriod(task)).length,
    from:range==='all'?null:from,
    through:range==='all'?null:through,
  };
}
export function groupDailyTasks(tasks:Task[]) {
  const groups:Record<'doing'|'priority'|'todo'|'done',Task[]>={doing:[],priority:[],todo:[],done:[]};
  for(const task of tasks) {
    const group = task.status==='todo' && task.important ? 'priority' : task.status;
    groups[group].push(task);
  }
  return groups;
}

export function groupTasksByQuadrant(tasks:Task[]):Record<TaskQuadrant,Task[]> {
  const groups:Record<TaskQuadrant,Task[]>={do:[],plan:[],handle:[],defer:[]};
  for(const task of tasks) {
    const quadrant:TaskQuadrant=task.important ? task.urgent?'do':'plan' : task.urgent?'handle':'defer';
    groups[quadrant].push(task);
  }
  return groups;
}
export function scheduledTasksByDate(tasks:Task[],window?:DateWindow):Record<string,Task[]> {
  const parents=new Set(tasks.map(task=>task.parentId).filter(Boolean));
  const grouped:Record<string,Task[]>={};
  for(const task of tasks) {
    const period=taskSchedulePeriod(task);
    if(!period || parents.has(task.id))continue;
    const from=window && window.from>period.from?window.from:period.from;
    const through=window && window.through<period.through?window.through:period.through;
    const date=new Date(`${from}T12:00:00Z`);
    const end=new Date(`${through}T12:00:00Z`).getTime();
    for(;date.getTime()<=end;date.setUTCDate(date.getUTCDate()+1)) {
      (grouped[date.toISOString().slice(0,10)] ??= []).push(task);
    }
  }
  for(const day of Object.values(grouped))day.sort((a,b)=>Number(a.status==='done')-Number(b.status==='done') || Number(b.important)-Number(a.important));
  return grouped;
}
export function scheduledTaskCounts(tasks:Task[],window?:DateWindow):Record<string,{pending:number;done:number}> {
  const counts:Record<string,{pending:number;done:number}>={};
  for(const [date,dayTasks] of Object.entries(scheduledTasksByDate(tasks,window))) {
    const done=dayTasks.filter(task=>task.status==='done').length;
    counts[date]={pending:dayTasks.length-done,done};
  }
  return counts;
}
export function localDate(date = new Date()): string {
  return `${date.getFullYear()}-${String(date.getMonth()+1).padStart(2,'0')}-${String(date.getDate()).padStart(2,'0')}`;
}
export function selectTasks(tasks: Task[], view: TaskView, today: string): Task[] {
  return tasks.filter(task => {
    const children = tasks.some(child => child.parentId === task.id);
    if (view === 'done') return task.status === 'done' && !children;
    if (children) return false;
    const period=taskSchedulePeriod(task);
    if (view === 'today') return !!period && period.from<=today && period.through>=today;
    if (task.status === 'done') return false;
    if (view === 'inbox') return !period;
    if (view === 'future') return !!period && period.through > today;
    return !!period && period.through < today;
  }).sort((a,b) => Number(a.status === 'done') - Number(b.status === 'done') || Number(b.important) - Number(a.important) || (taskSchedulePeriod(a)?.from ?? '').localeCompare(taskSchedulePeriod(b)?.from ?? ''));
}
