import { localDate } from './views.ts';
import type { TaskCategory } from './model.ts';
import { sessionActivity } from './activity.ts';

export type FocusMode='focus'|'break'|'countup';
export interface FocusSettings {focusMinutes:number;breakMinutes:number}
export interface FocusSession {
  id:string;mode:FocusMode;status:'running'|'paused'|'completed';
  taskId:string|null;taskTitle:string;taskCategory?:TaskCategory;durationMs:number;remainingMs:number;endsAt:number|null;
  elapsedMs?:number;startedAt?:number|null;
  activityByDate?:Record<string,number>;
  entertainmentAcknowledgedOn?:string;
}
export interface FocusRecord {id:string;taskId:string|null;taskTitle:string;taskCategory?:TaskCategory;durationMs:number;completedAt:number;activityByDate?:Record<string,number>}
export interface FocusState {schemaVersion:1;revision:number;settings:FocusSettings;session:FocusSession|null;records:FocusRecord[]}
export function emptyFocusState():FocusState {return {schemaVersion:1,revision:0,settings:{focusMinutes:25,breakMinutes:5},session:null,records:[]};}
export function activeFocusSelection(session:FocusSession|null):{mode:FocusMode;taskId:string}|null {
  return session && session.status!=='completed'?{mode:session.mode,taskId:session.taskId??''}:null;
}
export function remainingTime(session:FocusSession|null,now:number):number {
  if(!session || session.status==='completed')return 0;
  if(session.mode==='countup')return 0;
  return session.status==='running' ? Math.max(0,Math.min(session.remainingMs,session.endsAt!-now)) : session.remainingMs;
}
export function elapsedTime(session:FocusSession|null,now:number):number {
  if(!session || session.mode!=='countup')return 0;
  if(session.status==='completed')return session.durationMs;
  return (session.elapsedMs??0)+(session.status==='running'?Math.max(0,now-(session.startedAt??now)):0);
}
export function startSession(state:FocusState,mode:FocusMode,task:{id:string;title:string;category?:TaskCategory}|null,now:number,id:string):FocusState {
  if(state.session && state.session.status!=='completed')throw new Error('请先结束当前计时，再开始新的一轮');
  if(mode!=='focus' && mode!=='break' && mode!=='countup')throw new Error('计时类型不正确');
  if(mode==='countup')return {...state,session:{id,mode,status:'running',taskId:task?.id??null,taskTitle:task?.title??'独立专注',taskCategory:task?.category,durationMs:0,remainingMs:0,endsAt:null,elapsedMs:0,startedAt:now,activityByDate:{}}};
  const durationMs=(mode==='focus'?state.settings.focusMinutes:state.settings.breakMinutes)*60000;
  return {...state,session:{id,mode,status:'running',taskId:mode==='focus'?task?.id??null:null,taskTitle:mode==='focus'?task?.title??'独立专注':'休息',taskCategory:mode==='focus'?task?.category:undefined,durationMs,remainingMs:durationMs,endsAt:now+durationMs,startedAt:now,activityByDate:{}}};
}
export function pauseSession(state:FocusState,now:number):FocusState {
  if(state.session?.status!=='running')return state;
  if(state.session.mode==='countup')return {...state,session:{...state.session,status:'paused',elapsedMs:elapsedTime(state.session,now),activityByDate:sessionActivity(state.session,now),startedAt:null}};
  const remainingMs=remainingTime(state.session,now);
  return remainingMs===0?completeSession(state,now):{...state,session:{...state.session,status:'paused',remainingMs,endsAt:null,activityByDate:sessionActivity(state.session,now),startedAt:null}};
}
export function resumeSession(state:FocusState,now:number):FocusState {
  if(state.session?.status!=='paused')return state;
  if(state.session.mode==='countup')return {...state,session:{...state.session,status:'running',startedAt:now}};
  return {...state,session:{...state.session,status:'running',endsAt:now+state.session.remainingMs,startedAt:now}};
}
export function completeSession(state:FocusState,now:number):FocusState {
  const session=state.session;
  if(session?.mode==='countup')return state;
  if(!session || session.status!=='running' || remainingTime(session,now)>0)return state;
  const activityByDate=sessionActivity(session,session.endsAt!);
  const record:FocusRecord={id:session.id,taskId:session.taskId,taskTitle:session.taskTitle,taskCategory:session.taskCategory,durationMs:session.durationMs,completedAt:session.endsAt!,activityByDate};
  return {...state,session:{...session,status:'completed',remainingMs:0,endsAt:null,startedAt:null,activityByDate},records:session.mode==='focus' && !state.records.some(item=>item.id===session.id)?[...state.records,record]:state.records};
}
export function stopSession(state:FocusState,now:number):FocusState {
  const session=state.session;
  if(!session || session.status==='completed' || (session.mode!=='countup' && session.taskCategory!=='entertainment'))return state;
  if(session.mode!=='countup' && session.status==='running' && remainingTime(session,now)===0)return completeSession(state,now);
  const durationMs=session.mode==='countup'?elapsedTime(session,now):session.durationMs-remainingTime(session,now);
  const activityByDate=sessionActivity(session,now);
  const completed={...session,status:'completed' as const,durationMs:session.mode==='countup'?durationMs:session.durationMs,remainingMs:0,endsAt:null,elapsedMs:durationMs,startedAt:null,activityByDate};
  const records=durationMs>0 && !state.records.some(item=>item.id===session.id)
    ? [...state.records,{id:session.id,taskId:session.taskId,taskTitle:session.taskTitle,taskCategory:session.taskCategory,durationMs,completedAt:now,activityByDate}]
    : state.records;
  return {...state,session:completed,records};
}
export function resetSession(state:FocusState):FocusState {return {...state,session:null};}
function validSettings(settings:FocusSettings):boolean {
  return Number.isInteger(settings?.focusMinutes) && settings.focusMinutes>=1 && settings.focusMinutes<=180 && Number.isInteger(settings.breakMinutes) && settings.breakMinutes>=1 && settings.breakMinutes<=60;
}
export function updateFocusSettings(state:FocusState,settings:FocusSettings):FocusState {
  if(!validSettings(settings))throw new Error('专注时长需为1–180分钟，休息时长需为1–60分钟的整数');
  if(state.session && state.session.status!=='completed')throw new Error('请先结束当前计时，再调整时长');
  return {...state,settings:{...settings}};
}
export function focusSummary(records:FocusRecord[],date:string):{rounds:number;minutes:number} {
  const today=records.filter(record=>localDate(new Date(record.completedAt))===date);
  return {rounds:today.length,minutes:Math.round(today.reduce((total,record)=>total+record.durationMs,0)/60000)};
}
export function categoryMinutes(records:FocusRecord[],date:string,category:TaskCategory):number {
  return Math.floor(records.filter(record=>record.taskCategory===category).reduce((total,record)=>total+(record.activityByDate?record.activityByDate[date]??0:localDate(new Date(record.completedAt))===date?record.durationMs:0),0)/60000);
}
export function readFocusSnapshot(value:unknown):FocusState {
  if(value===undefined)return emptyFocusState();
  const state=value as FocusState;
  const time=(n:unknown):n is number=>typeof n==='number' && Number.isSafeInteger(n) && n>=0;
  const task=(item:FocusRecord|FocusSession)=>typeof item.id==='string' && !!item.id && (item.taskId===null || typeof item.taskId==='string') && typeof item.taskTitle==='string' && (item.taskCategory===undefined || ['work','study','life','entertainment'].includes(item.taskCategory)) && time(item.durationMs);
  const session=state?.session;
  const validDays=(days:unknown):boolean=>days===undefined || !!days && typeof days==='object' && !Array.isArray(days) && Object.entries(days).every(([date,ms])=>/^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(new Date(`${date}T12:00:00`).getTime()) && localDate(new Date(`${date}T12:00:00`))===date && time(ms));
  const validSession=session===null || (session && task(session) && ['focus','break','countup'].includes(session.mode) && time(session.remainingMs) && (
    session.mode==='countup'
      ? session.endsAt===null && session.remainingMs===0 && time(session.elapsedMs) && (
        session.status==='running'?time(session.startedAt) && session.durationMs===0:
        session.status==='paused'?session.startedAt===null && session.durationMs===0:
        session.status==='completed'?session.startedAt===null && session.durationMs===session.elapsedMs:false
      )
      : session.durationMs>0 && session.durationMs<=10800000 && session.remainingMs<=session.durationMs && (
        session.status==='running'?time(session.endsAt) && session.remainingMs>0:
        session.status==='paused'?session.endsAt===null && session.remainingMs>0:
        session.status==='completed'?session.endsAt===null && session.remainingMs===0:false
      )
  ));
  if(state?.schemaVersion!==1 || !time(state.revision) || !validSettings(state.settings) || !validSession || (session && (!validDays(session.activityByDate) || (session.entertainmentAcknowledgedOn!==undefined && !/^\d{4}-\d{2}-\d{2}$/.test(session.entertainmentAcknowledgedOn)))) || !Array.isArray(state.records) || !state.records.every(record=>record && task(record) && validDays(record.activityByDate) && record.durationMs>0 && time(record.completedAt)) || new Set(state.records.map(record=>record.id)).size!==state.records.length)throw new Error('番茄钟本地数据格式无法读取，未覆盖原记录');
  return state;
}
