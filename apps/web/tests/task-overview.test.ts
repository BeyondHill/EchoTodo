import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask } from '../src/domain/tasks.ts';
import * as overview from '../src/domain/views.ts';

test('全部任务默认显示未完成，保留未安排、此前任务和总任务及子任务',()=>{
  const parent=createTask({id:'parent',title:'总任务',kind:'stage'});
  const tasks=[parent,
    createTask({id:'child',title:'步骤',parentId:'parent',scheduledOn:'2026-10-09'}),
    createTask({id:'old',title:'此前',scheduledOn:'2026-10-08',status:'doing'}),
    createTask({id:'future',title:'未来',scheduledOn:'2026-11-01'}),
    createTask({id:'done',title:'已完成',status:'done'}),
  ];
  const result=overview.selectTaskOverview(tasks,'2026-10-09');
  assert.deepEqual(result.tasks.map(task=>task.id),['old','child','future','parent']);
  assert.equal(result.overdueCount,1);
  assert.equal(result.inboxCount,1);
});

test('三日内包含今天和后两天，跨月且只看安排日期，不按截止日期',()=>{
  const tasks=[
    createTask({id:'today',title:'当天',scheduledOn:'2026-10-31'}),
    createTask({id:'tomorrow',title:'明天',scheduledOn:'2026-11-01'}),
    createTask({id:'end',title:'末日',scheduledOn:'2026-11-02'}),
    createTask({id:'outside',title:'范围外',scheduledOn:'2026-11-03'}),
    createTask({id:'due',title:'仅截止',dueOn:'2026-11-01'}),
    createTask({id:'old',title:'此前',scheduledOn:'2026-10-30'}),
  ];
  const result=overview.selectTaskOverview(tasks,'2026-10-31',{range:'three-days'});
  assert.deepEqual(result.tasks.map(task=>task.id),['today','tomorrow','end']);
  assert.equal(result.overdueCount,1);
  assert.equal(result.inboxCount,1);
});

test('本周是周一至周日，周日查看也包含本周已经过去的日期',()=>{
  const tasks=['2026-10-04','2026-10-05','2026-10-11','2026-10-12'].map(date=>createTask({id:date,title:date,scheduledOn:date}));
  assert.deepEqual(overview.selectTaskOverview(tasks,'2026-10-11',{range:'week'}).tasks.map(task=>task.id),['2026-10-05','2026-10-11']);
  const crossYear=['2026-12-27','2026-12-28','2027-01-03','2027-01-04'].map(date=>createTask({id:date,title:date,scheduledOn:date}));
  assert.deepEqual(overview.selectTaskOverview(crossYear,'2027-01-01',{range:'week'}).tasks.map(task=>task.id),['2026-12-28','2027-01-03']);
});

test('本月按自然月筛选，跨年不会混入其他月份',()=>{
  const tasks=['2026-11-30','2026-12-01','2026-12-31','2027-01-01'].map(date=>createTask({id:date,title:date,scheduledOn:date}));
  assert.deepEqual(overview.selectTaskOverview(tasks,'2026-12-20',{range:'month'}).tasks.map(task=>task.id),['2026-12-01','2026-12-31']);
});

test('状态和项目可叠加筛选，个人待办不混入项目，提醒数量遵循项目范围',()=>{
  const tasks=[
    createTask({id:'p-pending',title:'项目未完',projectId:'p',scheduledOn:'2026-10-08'}),
    createTask({id:'p-done',title:'项目完成',projectId:'p',status:'done',scheduledOn:'2026-10-09'}),
    createTask({id:'q',title:'其他项目',projectId:'q'}),
    createTask({id:'personal',title:'个人待办'}),
  ];
  const before=structuredClone(tasks);
  const project=overview.selectTaskOverview(tasks,'2026-10-09',{projectId:'p',status:'all'});
  assert.deepEqual(project.tasks.map(task=>task.id),['p-pending','p-done']);
  assert.equal(project.overdueCount,1);
  assert.equal(project.inboxCount,0);
  assert.deepEqual(overview.selectTaskOverview(tasks,'2026-10-09',{projectId:'p',status:'done'}).tasks.map(task=>task.id),['p-done']);
  assert.deepEqual(overview.selectTaskOverview(tasks,'2026-10-09',{projectId:null}).tasks.map(task=>task.id),['personal']);
  assert.deepEqual(tasks,before);
});
