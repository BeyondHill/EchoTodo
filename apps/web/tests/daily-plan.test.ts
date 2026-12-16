import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask } from '../src/domain/tasks.ts';
import * as views from '../src/domain/views.ts';

test('每日计划按执行状态分组，重要任务开始或完成后只出现一次', () => {
  const make=(title:string, flags:Partial<ReturnType<typeof createTask>>={})=>createTask({title,scheduledOn:'2026-12-14',...flags});
  const tasks=[
    make('先做',{important:true}),make('在做',{important:true,status:'doing'}),
    make('已交付',{important:true,status:'done'}),make('其余'),
    make('跨天',{important:true,scheduledOn:null,startOn:'2026-12-13',dueOn:'2026-12-16'}),
    make('昨天',{scheduledOn:'2026-12-13'}),make('明天',{scheduledOn:'2026-12-15'}),
  ];
  const selected=views.selectTasks(tasks,'today','2026-12-14');
  const groups=views.groupDailyTasks(selected);
  assert.deepEqual(groups.doing.map(t=>t.title),['在做']);
  assert.deepEqual(groups.priority.map(t=>t.title),['跨天','先做']);
  assert.deepEqual(groups.todo.map(t=>t.title),['其余']);
  assert.deepEqual(groups.done.map(t=>t.title),['已交付']);
});
