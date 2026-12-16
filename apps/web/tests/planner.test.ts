import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace, setTaskCompletion } from '../src/domain/tasks.ts';
import { buildWorkspaceChanges } from '../src/domain/workspaceChanges.ts';
import { toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { addSeries, repeatDates, dailyReview, dueReminders, respondToReminder, searchWorkspace } from '../src/domain/planner.ts';

const day='2026-12-18';
const at=new Date(day+'T09:15').toISOString();

test('重复日期跳过周末，支持闰日、每周和自定义间隔，限制总次数',()=>{
  assert.deepEqual(repeatDates(day,'weekday',3),[day,'2026-12-21','2026-12-22']);
  assert.deepEqual(repeatDates('2028-02-28','daily',3),['2028-02-28','2028-02-29','2028-03-01']);
  assert.equal(repeatDates(day,'weekly',4).at(-1),'2027-01-08');
  assert.equal(repeatDates(day,'custom',3,4).at(-1),'2026-12-26');
  assert.throws(()=>repeatDates('2026-12-19','weekday',3));
  assert.throws(()=>repeatDates(day,'daily',53));
  assert.throws(()=>repeatDates(day,'custom',3,0));
});

test('独立实例平移提醒和截止，云端可保存，完成再撤回不会增殖',()=>{
  const first=createTask({title:'复盘',scheduledOn:day,reminderAt:at,dueOn:'2026-12-19',status:'doing'});
  const state=addSeries(emptyWorkspace(),first,'weekday',3);
  const tasks=toServerWorkspace(state).tasks;
  const batch=buildWorkspaceChanges(emptyWorkspace(),state,{projects:{},tasks:{},settings:0});
  assert.deepEqual(batch.tasks.map(change=>change.value),tasks);
  assert.ok(batch.tasks.every(change=>change.expectedVersion===0));
  assert.equal(new Set(tasks.map(t=>t.id)).size,3);
  assert.equal(tasks[1].reminderAt,new Date('2026-12-21T09:15').toISOString());
  assert.equal(tasks[1].dueOn,'2026-12-22');
  assert.equal(tasks[1].status,'todo');
  assert.equal(setTaskCompletion(setTaskCompletion(state,first.id,true,at),first.id,false,at).tasks.length,3);
  assert.throws(()=>addSeries(state,first,'daily',3));
  assert.throws(()=>addSeries({...state,tasks:Array(4999).fill(tasks[1])},first,'daily',3));
});

test('提醒按到期先后排序，忽略已完成，稍后与关闭不会覆盖变更',()=>{
  const time=Date.parse(at);
  const task=createTask({title:'阅读',reminderAt:at});
  const late=createTask({title:'补提醒',reminderAt:new Date(time-1000).toISOString()});
  const state={...emptyWorkspace(),tasks:[task,late,createTask({title:'完成',status:'done',completedAt:at,reminderAt:at})]};
  assert.deepEqual(dueReminders(state.tasks,time),[late,task]);
  const next=respondToReminder(state,late,time+600000);
  assert.deepEqual(dueReminders(next.tasks,time),[task]);
  assert.throws(()=>respondToReminder(next,late,null));
  const cleared=respondToReminder(next,task,null);
  assert.equal(dueReminders(cleared.tasks,time+599999).length,0);
  assert.equal(dueReminders(cleared.tasks,time+600000).length,1);
});

test('搜索已完成记录、项目、说明和下一步，回顾按本地完成日排除总任务',()=>{
  const state=emptyWorkspace();
  state.projects.push({id:'p',title:'Echo',description:'书房',status:'active',building:'house'});
  const done=createTask({title:'整理',parentId:'s',projectId:'p',scheduledOn:'2026-12-17',completedAt:at,status:'done',nextStep:'归档'});
  const pending=createTask({title:'看书',description:'数学',startOn:day,dueOn:'2026-12-19'});
  state.tasks=[createTask({...done,id:'s',parentId:null,kind:'stage',nextStep:''}),done,pending];
  assert.equal(searchWorkspace(state,' echo ').tasks.length,2);
  assert.equal(searchWorkspace(state,'书房').projects[0].id,'p');
  assert.deepEqual(searchWorkspace(state,'归档').tasks,[done]);
  assert.deepEqual(searchWorkspace(state,'数学').tasks,[pending]);
  assert.equal(searchWorkspace(state,' ').tasks.length,0);
  const review=dailyReview(state.tasks,day);
  assert.deepEqual(review.completed,[done]);
  assert.deepEqual(review.pending,[pending]);
  assert.deepEqual(review.tomorrow,[pending]);
});
