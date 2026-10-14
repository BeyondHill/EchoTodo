import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace, upsertTask, setTaskCompletion } from '../src/domain/tasks.ts';
import { selectTasks, selectTaskOverview, scheduledTasksByDate, scheduledTaskCounts } from '../src/domain/views.ts';
import { taskDateFields } from '../src/domain/taskSchedule.ts';

const range=()=>createTask({id:'range',title:'完成方案',startOn:'2026-10-12',dueOn:'2026-10-18'});

test('范围表单要求两个日期且清除单日安排，单日可保留旧截止信息',()=>{
  assert.deepEqual(taskDateFields('range',{scheduledOn:'2026-10-15',startOn:'2026-10-12',dueOn:'2026-10-18'}),{scheduledOn:null,startOn:'2026-10-12',dueOn:'2026-10-18'});
  assert.throws(()=>taskDateFields('range',{scheduledOn:'',startOn:'',dueOn:'2026-10-18'}),/开始日期/);
  assert.throws(()=>taskDateFields('range',{scheduledOn:'',startOn:'2026-10-12',dueOn:''}),/截止日期/);
  assert.throws(()=>taskDateFields('range',{scheduledOn:'',startOn:'2026-10-18',dueOn:'2026-10-12'}),/不能早于/);
  assert.deepEqual(taskDateFields('single',{scheduledOn:'2026-10-15',startOn:'2026-10-12',dueOn:'2026-10-18'}),{scheduledOn:'2026-10-15',startOn:'2026-10-12',dueOn:'2026-10-18'});
});

test('切换安排模式不会丢掉已经填写的开始和截止日期',()=>{
  const dates={scheduledOn:'2026-10-15',startOn:'2026-10-15',dueOn:'2026-10-18'};
  const rangeFields=taskDateFields('range',dates);
  assert.deepEqual(rangeFields,{scheduledOn:null,startOn:'2026-10-15',dueOn:'2026-10-18'});
  assert.deepEqual(taskDateFields('single',{...dates,scheduledOn:'2026-10-15',startOn:rangeFields.startOn,dueOn:rangeFields.dueOn}),{
    scheduledOn:'2026-10-15',startOn:'2026-10-15',dueOn:'2026-10-18',
  });
});

test('日期范围包含首尾，每天展示同一个任务，截止后才逾期且不进入待安排',()=>{
  const task=range();
  for(const day of ['2026-10-12','2026-10-15','2026-10-18'])assert.deepEqual(selectTasks([task],'today',day),[task]);
  for(const day of ['2026-10-11','2026-10-19'])assert.deepEqual(selectTasks([task],'today',day),[]);
  assert.deepEqual(selectTasks([task],'inbox','2026-10-15'),[]);
  assert.deepEqual(selectTasks([task],'overdue','2026-10-18'),[]);
  assert.deepEqual(selectTasks([task],'overdue','2026-10-19'),[task]);
  assert.deepEqual(selectTasks([task],'future','2026-10-15'),[task]);
});

test('日期范围只完成一次，所有日期与月历同步完成，撤回仍保留原范围',()=>{
  const task=range();
  const state=upsertTask(emptyWorkspace(),task);
  const done=setTaskCompletion(state,task.id,true,'2026-10-15T10:00:00Z');
  assert.equal(done.tasks.length,1);
  for(const day of ['2026-10-12','2026-10-15','2026-10-18'])assert.equal(selectTasks(done.tasks,'today',day)[0]?.status,'done');
  assert.deepEqual(scheduledTaskCounts(done.tasks)['2026-10-15'],{pending:0,done:1});
  assert.deepEqual(selectTasks(done.tasks,'overdue','2026-10-19'),[]);
  const restored=setTaskCompletion(done,task.id,false,'2026-10-16T10:00:00Z');
  assert.deepEqual(restored.tasks,[task]);
});

test('月历按范围逐日展示，可限制可见月份，跨年跨月不丢任务',()=>{
  const task=createTask({id:'cross',title:'跨年方案',startOn:'2026-12-30',dueOn:'2027-01-02'});
  assert.deepEqual(Object.keys(scheduledTasksByDate([task])),['2026-12-30','2026-12-31','2027-01-01','2027-01-02']);
  const grouped=scheduledTasksByDate([task],{from:'2027-01-01',through:'2027-01-31'});
  assert.deepEqual(Object.keys(grouped),['2027-01-01','2027-01-02']);
  assert.equal(grouped['2027-01-02']?.[0],task);
  assert.deepEqual(scheduledTaskCounts([task],{from:'2027-01-01',through:'2027-01-31'}),{
    '2027-01-01':{pending:1,done:0},'2027-01-02':{pending:1,done:0},
  });
});

test('三日、本周、本月按范围相交筛选，一件任务只出现一次',()=>{
  const tasks=[range(),createTask({id:'spanning',title:'跨整月',startOn:'2026-09-01',dueOn:'2026-11-01'}),
    createTask({id:'outside',title:'范围外',startOn:'2026-11-02',dueOn:'2026-11-08'}),
    createTask({id:'only-due',title:'只有截止',dueOn:'2026-10-15'})];
  for(const filter of ['three-days','week','month'] as const){
    const result=selectTaskOverview(tasks,'2026-10-15',{range:filter});
    assert.deepEqual(new Set(result.tasks.map(t=>t.id)),new Set(['range','spanning']));
    assert.equal(result.tasks.length,2);
    assert.equal(result.overdueCount,0);
    assert.equal(result.inboxCount,1);
  }
});

test('旧单日安排优先于开始截止元数据，只有截止日的任务仍是待安排',()=>{
  const single=createTask({title:'旧单日',scheduledOn:'2026-10-15',startOn:'2026-10-12',dueOn:'2026-10-18'});
  assert.deepEqual(selectTasks([single],'today','2026-10-12'),[]);
  assert.deepEqual(Object.keys(scheduledTasksByDate([single])),['2026-10-15']);
  assert.deepEqual(selectTasks([single],'overdue','2026-10-16'),[single]);
  const due=createTask({title:'只有截止',dueOn:'2026-10-15'});
  assert.deepEqual(selectTasks([due],'inbox','2026-10-15'),[due]);
});
