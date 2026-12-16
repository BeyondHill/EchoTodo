import type { Task, Workspace } from './model.ts';
import { createTask, upsertTask } from './tasks.ts';
import { taskSchedulePeriod } from './taskSchedule.ts';
import { localDate } from './views.ts';

export const repeats = [
  {value:'none',label:'不重复'}, {value:'daily',label:'每天'},
  {value:'weekday',label:'工作日（周一至周五）'}, {value:'weekly',label:'每周'},
  {value:'custom',label:'每隔几天'},
] as const;
export type Frequency = typeof repeats[number]['value'];

export function shiftDay(day:string, offset:number) {
  // Calendar days, independent of the number of hours in a local day.
  const date=new Date(day+'T00:00:00Z');
  date.setUTCDate(date.getUTCDate()+offset);
  if(!Number.isFinite(date.getTime()) || date.getUTCFullYear()<1 || date.getUTCFullYear()>9999) throw new Error('日期超出范围');
  return date.toISOString().slice(0,10);
}

export function repeatDates(day:string, frequency:Frequency, count:number, interval=2) {
  if(!day || shiftDay(day,0)!==day) throw new Error('请先选择安排日期');
  if(frequency==='none') return [day];
  if(!Number.isInteger(count) || count<2 || count>52) throw new Error('总次数应为 2 到 52 次');
  const step=frequency==='weekly'?7:frequency==='custom'?interval:1;
  if(!Number.isInteger(step) || step<1 || step>365) throw new Error('间隔应为 1 到 365 天');
  const dates=[];
  for(let date=day; dates.length<count; date=shiftDay(date,step)) {
    if(frequency==='weekday' && [0,6].includes(new Date(date).getUTCDay())) {
      if(date===day) throw new Error('首次安排请选择周一至周五');
      continue;
    }
    dates.push(date);
    if(dates.length===count) break;
  }
  return dates;
}

export function addSeries(state:Workspace, first:Task, frequency:Frequency, count:number, interval=2):Workspace {
  if(first.kind!=='task' || first.parentId || first.status==='done' || !first.scheduledOn) throw new Error('请为新建的普通任务选择安排日期');
  if(state.tasks.some(t=>t.id===first.id)) throw new Error('这组任务已经保存');
  const dates=repeatDates(first.scheduledOn,frequency,count,interval);
  if(state.tasks.length+dates.length>5000) throw new Error('超出 5000 件任务上限，请减少次数');
  const next=upsertTask(state,first);
  // Only independent leaf tasks are appended, so parent progress is unaffected.
  for(const day of dates.slice(1)) {
    const delta=(Date.parse(day)-Date.parse(first.scheduledOn))/86400000;
    const reminder=first.reminderAt ? new Date(first.reminderAt) : null;
    if(reminder) reminder.setDate(reminder.getDate()+delta);
    next.tasks.push(createTask({...first,id:crypto.randomUUID(),scheduledOn:day,status:'todo',completedAt:null,
      startOn:first.startOn && shiftDay(first.startOn,delta),dueOn:first.dueOn && shiftDay(first.dueOn,delta),
      reminderAt:reminder?.toISOString() ?? null}));
  }
  return next;
}

export function localTime(instant:string) {
  const date=new Date(instant);
  return localDate(date)+'T'+String(date.getHours()).padStart(2,'0')+':'+String(date.getMinutes()).padStart(2,'0');
}

export function dueReminders(tasks:Task[], now:number) {
  return tasks.filter(t=>t.status!=='done' && t.reminderAt && Date.parse(t.reminderAt)<=now)
    .sort((a,b)=>Date.parse(a.reminderAt!)-Date.parse(b.reminderAt!));
}

export function respondToReminder(state:Workspace, shown:Task, next:number|null):Workspace {
  const current=state.tasks.find(t=>t.id===shown.id);
  if(!current?.reminderAt || current.reminderAt!==shown.reminderAt || current.status==='done') throw new Error('提醒已更新，请核对后重试');
  return {...state,tasks:state.tasks.map(t=>t===current ? {...t,reminderAt:next===null?null:new Date(next).toISOString()} : t)};
}

export function searchWorkspace(state:Workspace, query:string) {
  const term=query.trim().toLowerCase();
  const matches=(value:string)=>value.toLowerCase().includes(term);
  const projects=term ? state.projects.filter(p=>matches(p.title) || matches(p.description)) : [];
  const ids=new Set(projects.map(p=>p.id));
  const tasks=term ? state.tasks.filter(t=>matches(t.title) || matches(t.nextStep) || matches(t.description) || (t.projectId && ids.has(t.projectId))) : [];
  return {projects,tasks};
}

export function dailyReview(tasks:Task[], day:string) {
  const parents=new Set(tasks.map(t=>t.parentId));
  const next=shiftDay(day,1);
  const completed:Task[]=[], pending:Task[]=[], tomorrow:Task[]=[];
  for(const task of tasks) {
    if(parents.has(task.id)) continue;
    if(task.status==='done') {
      if(task.completedAt && localDate(new Date(task.completedAt))===day) completed.push(task);
      continue;
    }
    const period=taskSchedulePeriod(task);
    if(!period) continue;
    if(period.from<=day && day<=period.through) pending.push(task);
    if(period.from<=next && next<=period.through) tomorrow.push(task);
  }
  return {completed,pending,tomorrow};
}
