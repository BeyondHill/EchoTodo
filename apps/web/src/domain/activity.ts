import type { TaskCategory, Workspace } from './model.ts';
import type { FocusSession, FocusState } from './pomodoro.ts';
import { localDate } from './views.ts';

export const categoryLabels:Record<TaskCategory,string>={work:'工作',study:'学习',life:'生活',entertainment:'娱乐'};
export const categoryOptions=Object.entries(categoryLabels).map(([value,label])=>({value:value as TaskCategory,label}));
export function isTaskCategory(value:unknown):value is TaskCategory {
  return typeof value==='string' && Object.hasOwn(categoryLabels,value);
}
export function updateEntertainmentBudget(state:Workspace,minutes:number):Workspace {
  if(!Number.isInteger(minutes) || minutes<0 || minutes>720)throw new Error('娱乐预算需为0–720分钟的整数');
  return {...state,settings:{...state.settings,dailyEntertainmentMinutes:minutes}};
}
// Keep only daily duration totals, not a surveillance log of games or windows.
export function addActivitySpan(totals:Record<string,number>={},from:number,to:number):Record<string,number> {
  const result={...totals};
  let cursor=from;
  while(cursor<to) {
    const date=new Date(cursor);
    const end=Math.min(to,new Date(date.getFullYear(),date.getMonth(),date.getDate()+1).getTime());
    const key=localDate(date);
    result[key]=(result[key]??0)+end-cursor;
    cursor=end;
  }
  return result;
}
export function sessionActivity(session:FocusSession,now:number):Record<string,number> {
  if(session.status!=='running' || session.startedAt==null)return session.activityByDate??{};
  return addActivitySpan(session.activityByDate,session.startedAt,session.mode==='countup'?now:Math.min(now,session.endsAt??now));
}
export function entertainmentBudget(state:FocusState,minutes:number,now:number) {
  const date=localDate(new Date(now));
  const recordsMs=state.records.filter(record=>record.taskCategory==='entertainment').reduce((sum,record)=>sum+(record.activityByDate ? record.activityByDate[date]??0 : localDate(new Date(record.completedAt))===date?record.durationMs:0),0);
  const session=state.session;
  const activeMs=session?.taskCategory==='entertainment' && session.status!=='completed'?sessionActivity(session,now)[date]??0:0;
  const usedMs=recordsMs+activeMs;
  const budgetMs=minutes*60000;
  const level=usedMs>=budgetMs?'reached':usedMs>=budgetMs*.8?'near':'normal';
  return {usedMs,remainingMs:Math.max(0,budgetMs-usedMs),level,budgetMs};
}
export function entertainmentNeedsConfirmation(state:FocusState,minutes:number,now:number):boolean {
  return state.session?.taskCategory==='entertainment' && state.session.entertainmentAcknowledgedOn!==localDate(new Date(now)) && entertainmentBudget(state,minutes,now).level==='reached';
}
