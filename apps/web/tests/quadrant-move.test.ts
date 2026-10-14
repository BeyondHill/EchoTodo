import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace } from '../src/domain/tasks.ts';
import { moveTaskToQuadrant } from '../src/domain/taskActions.ts';
import { groupTasksByQuadrant } from '../src/domain/views.ts';
import type { TaskQuadrant } from '../src/domain/views.ts';

test('移动到四个象限只改变重要和紧急，保留日期、完成记录和其他任务',()=>{
  const task=createTask({title:'已完成的事',status:'done',scheduledOn:'2026-10-09',completedAt:'2026-10-09T10:00:00Z',description:'说明'});
  const other=createTask({title:'其他任务'});
  const state={...emptyWorkspace(),tasks:[task,other]};
  for(const [quadrant,important,urgent] of [
    ['do',true,true],['plan',true,false],['handle',false,true],['defer',false,false],
  ] as [TaskQuadrant,boolean,boolean][]) {
    const next=moveTaskToQuadrant(state,task.id,quadrant);
    assert.deepEqual(next.tasks[0],{...task,important,urgent});
    assert.equal(next.tasks[1],other);
    assert.equal(groupTasksByQuadrant(next.tasks)[quadrant].some(item=>item.id===task.id),true);
  }
  assert.deepEqual(state.tasks[0],task);
});

test('移动使用当前记录，不复用拖动开始时的旧任务副本',()=>{
  const task=createTask({title:'最新标题',nextStep:'最新进展',status:'doing'});
  const state={...emptyWorkspace(),tasks:[task]};
  const next=moveTaskToQuadrant(state,task.id,'plan');
  assert.equal(next.tasks[0]?.title,'最新标题');
  assert.equal(next.tasks[0]?.nextStep,'最新进展');
  assert.equal(next.tasks[0]?.status,'doing');
});

test('任务不存在或象限不合法时拒绝移动，拖回当前象限不修改数据',()=>{
  const task=createTask({title:'原任务'});
  const state={...emptyWorkspace(),tasks:[task]};
  assert.throws(()=>moveTaskToQuadrant(state,'missing','do'),/不存在/);
  assert.throws(()=>moveTaskToQuadrant(state,task.id,'invalid' as TaskQuadrant),/象限/);
  assert.equal(moveTaskToQuadrant(state,task.id,'defer'),state);
});
