import type { Task } from './model.ts';

export type ScheduleMode = 'single' | 'range';
export function isDateRange(task:Pick<Task,'scheduledOn'|'startOn'|'dueOn'>):boolean {
  return !task.scheduledOn && !!task.startOn && !!task.dueOn;
}
export function taskSchedulePeriod(task:Pick<Task,'scheduledOn'|'startOn'|'dueOn'>):{from:string;through:string}|null {
  if(task.scheduledOn)return {from:task.scheduledOn,through:task.scheduledOn};
  return isDateRange(task)?{from:task.startOn!,through:task.dueOn!}:null;
}
export function taskDateFields(mode:ScheduleMode,dates:{scheduledOn:string;startOn:string;dueOn:string}):Pick<Task,'scheduledOn'|'startOn'|'dueOn'> {
  if(mode==='range') {
    if(!dates.startOn)throw new Error('请选择开始日期');
    if(!dates.dueOn)throw new Error('请选择截止日期');
    if(dates.startOn>dates.dueOn)throw new Error('截止日期不能早于开始日期');
    return {scheduledOn:null,startOn:dates.startOn,dueOn:dates.dueOn};
  }
  return {scheduledOn:dates.scheduledOn || null,startOn:dates.scheduledOn?dates.startOn || null:null,dueOn:dates.dueOn || null};
}
