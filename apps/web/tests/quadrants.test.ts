import assert from 'node:assert/strict';
import test from 'node:test';
import type { Task } from '../src/domain/model.ts';
import { createTask, emptyWorkspace, upsertTask } from '../src/domain/tasks.ts';
import { groupTasksByQuadrant } from '../src/domain/views.ts';
import { mergeEdits, mergeTaskEdits } from '../src/domain/edits.ts';

test('新任务默认不紧急，不因安排日或截止日期自动变成紧急',()=>{
  assert.equal(createTask({title:'随手记下'}).urgent,false);
  assert.equal(createTask({title:'有截止日期',scheduledOn:'2026-10-09',dueOn:'2026-10-09'}).urgent,false);
});

test('每项任务根据重要和紧急标记恰好进入一个象限，包含完成记录',()=>{
  const tasks=[
    createTask({title:'立即做',important:true,urgent:true}),
    createTask({title:'计划做',important:true}),
    createTask({title:'集中处理',urgent:true}),
    createTask({title:'默认记录'}),
    createTask({title:'完成记录',status:'done'}),
  ];
  const groups=groupTasksByQuadrant(tasks);
  assert.deepEqual(groups.do.map(task=>task.title),['立即做']);
  assert.deepEqual(groups.plan.map(task=>task.title),['计划做']);
  assert.deepEqual(groups.handle.map(task=>task.title),['集中处理']);
  assert.deepEqual(groups.defer.map(task=>task.title),['默认记录','完成记录']);
  assert.equal(Object.values(groups).flat().length,5);
});

test('旧任务缺少紧急字段仍自动归类，不修改原记录',()=>{
  const legacy=createTask({title:'旧的重要任务',important:true});
  delete legacy.urgent;
  const before=structuredClone(legacy);
  assert.equal(groupTasksByQuadrant([legacy]).plan[0],legacy);
  assert.deepEqual(legacy,before);
  assert.deepEqual(groupTasksByQuadrant([]),{do:[],plan:[],handle:[],defer:[]});
});

test('保存优先级后任务换象限，同时保留其他字段及其他任务',()=>{
  const task=createTask({title:'一件事',description:'原说明',scheduledOn:'2026-10-09'});
  const other=createTask({title:'另一件事'});
  const state={...emptyWorkspace(),tasks:[task,other]};
  const draft:Task={...task,important:true,urgent:true};
  const next=upsertTask(state,mergeEdits(task,{...task,nextStep:'继续做'},draft));
  assert.deepEqual(groupTasksByQuadrant(next.tasks).do.map(task=>task.id),[task.id]);
  assert.equal(next.tasks[0]?.nextStep,'继续做');
  assert.equal(next.tasks[0]?.description,'原说明');
  assert.equal(next.tasks[0]?.scheduledOn,'2026-10-09');
  assert.equal(next.tasks[1]?.id,other.id);
  assert.equal(state.tasks[0]?.important,false);
});

test('编辑旧任务标题时不把缺少紧急字段误判为修改，也不覆盖其他页面的新标记',()=>{
  const legacy=createTask({title:'旧任务'});
  delete legacy.urgent;
  const draft=createTask({...legacy,title:'新标题'});
  const merged=mergeTaskEdits(legacy,{...legacy,urgent:true},draft);
  assert.equal(merged.title,'新标题');
  assert.equal(merged.urgent,true);
  assert.equal(mergeTaskEdits(legacy,legacy,{...draft,urgent:true}).urgent,true);
  assert.throws(()=>mergeTaskEdits(legacy,undefined,draft),/不存在/);
});
