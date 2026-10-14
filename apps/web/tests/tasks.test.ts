import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace, upsertTask, setTaskCompletion, stageProgress, updateProject } from '../src/domain/tasks.ts';
import { selectTasks, localDate } from '../src/domain/views.ts';

test('下一步不增加进度，完成可撤回且不重复累计', () => {
  let state = emptyWorkspace();
  const stage = createTask({title: '作品集', kind: 'stage'});
  const child = createTask({title: '首页', parentId: stage.id, nextStep: '做任务卡片'});
  state = upsertTask(upsertTask(state, stage), child);
  assert.equal(stageProgress(state.tasks, stage.id).ratio, 0);
  assert.throws(() => setTaskCompletion(state, stage.id, true, new Date().toISOString()), /子任务/);
  state = setTaskCompletion(state, child.id, true, '2026-10-08T10:00:00Z');
  state = setTaskCompletion(state, child.id, true, '2026-10-08T11:00:00Z');
  assert.equal(stageProgress(state.tasks, stage.id).completed, 1);
  assert.equal(state.tasks.find(t => t.id === child.id)?.completedAt, '2026-10-08T10:00:00Z');
  assert.equal(state.tasks.find(t => t.id === stage.id)?.status, 'done');
  state = setTaskCompletion(state, child.id, false, '2026-10-08T12:00:00Z');
  assert.equal(stageProgress(state.tasks, stage.id).ratio, 0);
  assert.equal(state.tasks.find(t => t.id === stage.id)?.completedAt, null);
});

test('此前任务不自动改期，今日可有多项，阶段不重复进入每日清单', () => {
  const tasks = [createTask({title:'昨天',scheduledOn:'2026-10-07'}), createTask({title:'今天一',scheduledOn:'2026-10-08'}), createTask({title:'今天二',scheduledOn:'2026-10-08'}),createTask({title:'想法'}),createTask({title:'阶段',kind:'stage',scheduledOn:'2026-10-08'})];
  const child = createTask({title:'步骤',parentId:tasks[4]!.id,scheduledOn:'2026-10-08'});
  tasks.push(child);
  assert.equal(selectTasks(tasks,'today','2026-10-08').length,3);
  assert.equal(selectTasks(tasks,'overdue','2026-10-08').length,1);
  assert.equal(tasks[0]!.scheduledOn,'2026-10-07');
  assert.equal(selectTasks(tasks,'inbox','2026-10-08').length,1);
  assert.equal(localDate(new Date(2026,9,8,0,5)),'2026-10-08');
});

test('拒绝无效日期、二级嵌套、失效引用及有未完成任务的项目完结', () => {
  assert.throws(() => createTask({title:' '}), /标题/);
  assert.throws(() => createTask({title:'错误',dueOn:'2026-02-30'}), /日期/);
  let state = emptyWorkspace();
  state.projects.push({id:'p',title:'作品集',description:'',status:'active',building:'house'});
  const stage = createTask({title:'阶段',kind:'stage',projectId:'p'});
  state = upsertTask(state,stage);
  const child = createTask({title:'步骤',parentId:stage.id,projectId:'p'});
  state = upsertTask(state,child);
  assert.throws(() => upsertTask(state,createTask({title:'再嵌套',parentId:child.id,projectId:'p'})), /一级/);
  assert.throws(() => upsertTask(state,createTask({title:'错误项目',projectId:'missing'})), /项目/);
  assert.throws(() => updateProject(state,{...state.projects[0]!,status:'completed'}), /未完成/);
});
