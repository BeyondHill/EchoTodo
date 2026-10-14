import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace, upsertTask, stageProgress } from '../src/domain/tasks.ts';
import { selectTasks } from '../src/domain/views.ts';
import { scheduleTask, setTaskActivity } from '../src/domain/taskActions.ts';

test('快捷安排只改安排日，从待安排进入今天或明天，保留截止与其他内容',()=>{
  const task=createTask({title:'写介绍',dueOn:'2026-10-09',startOn:'2026-10-01',nextStep:'补截图',important:true});
  const state=upsertTask(emptyWorkspace(),task);
  const today=scheduleTask(state,task.id,'2026-10-08');
  assert.deepEqual(today.tasks[0],{...task,scheduledOn:'2026-10-08'});
  assert.equal(state.tasks[0]!.scheduledOn,null);
  assert.equal(selectTasks(today.tasks,'inbox','2026-10-08').length,0);
  assert.equal(selectTasks(today.tasks,'today','2026-10-08').length,1);
  const tomorrow=scheduleTask(today,task.id,'2026-10-09');
  assert.equal(selectTasks(tomorrow.tasks,'today','2026-10-08').length,0);
  assert.equal(selectTasks(tomorrow.tasks,'future','2026-10-08').length,1);
  assert.throws(()=>scheduleTask(state,task.id,'2026-02-30'),/日期/);
});

test('开始与回到待办只更新执行状态，子任务驱动总任务状态但不增加完成进度',()=>{
  const parent=createTask({title:'发布初版',kind:'stage'});
  const child=createTask({title:'写介绍',parentId:parent.id});
  const state=upsertTask(upsertTask(emptyWorkspace(),parent),child);
  const active=setTaskActivity(state,child.id,'doing');
  assert.equal(active.tasks.find(t=>t.id===child.id)!.status,'doing');
  assert.equal(active.tasks.find(t=>t.id===parent.id)!.status,'doing');
  assert.equal(stageProgress(active.tasks,parent.id).ratio,0);
  assert.equal(active.tasks.find(t=>t.id===child.id)!.completedAt,null);
  const pending=setTaskActivity(active,child.id,'todo');
  assert.equal(pending.tasks.find(t=>t.id===parent.id)!.status,'todo');
  assert.equal(state.tasks.find(t=>t.id===child.id)!.status,'todo');
});

test('快捷操作拒绝已完成任务、带子任务的总任务及失效任务，不隐式撤回完成',()=>{
  const done=createTask({title:'已完成',status:'done',completedAt:'2026-10-08T10:00:00Z'});
  const parent=createTask({title:'总任务',kind:'stage'});
  const child=createTask({title:'步骤',parentId:parent.id});
  const state=upsertTask(upsertTask(upsertTask(emptyWorkspace(),done),parent),child);
  assert.throws(()=>scheduleTask(state,done.id,'2026-10-09'),/已完成/);
  assert.throws(()=>setTaskActivity(state,done.id,'doing'),/已完成/);
  assert.throws(()=>setTaskActivity(state,parent.id,'doing'),/子任务/);
  assert.throws(()=>scheduleTask(state,parent.id,'2026-10-08'),/子任务/);
  assert.throws(()=>scheduleTask(state,'missing','2026-10-08'),/不存在/);
  assert.equal(state.tasks.find(t=>t.id===done.id)!.completedAt,'2026-10-08T10:00:00Z');
});
