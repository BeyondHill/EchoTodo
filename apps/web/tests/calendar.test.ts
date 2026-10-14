import assert from 'node:assert/strict';
import test from 'node:test';
import { scheduledTaskCounts, scheduledTasksByDate } from '../src/domain/views.ts';
import { shiftCalendarMonth } from '../src/domain/dates.ts';
import { createTask } from '../src/domain/tasks.ts';

test('月历按安排日统计过去和未来的待办及完成记录，不重复计算有子任务的总任务',()=>{
  const parent=createTask({title:'总任务',kind:'stage',scheduledOn:'2026-10-05'});
  const tasks=[parent,
    createTask({title:'步骤',parentId:parent.id,scheduledOn:'2026-10-05'}),
    createTask({title:'完成记录',scheduledOn:'2026-10-05',status:'done'}),
    createTask({title:'正在做',scheduledOn:'2026-10-05',status:'doing'}),
    createTask({title:'下个月',scheduledOn:'2026-11-01'}),
    createTask({title:'独立总任务',kind:'stage',scheduledOn:'2026-10-31'}),
    createTask({title:'只有截止日',dueOn:'2026-10-06'}),
  ];
  assert.deepEqual(scheduledTaskCounts(tasks),{
    '2026-10-05':{pending:2,done:1},
    '2026-11-01':{pending:1,done:0},
    '2026-10-31':{pending:1,done:0},
  });
  assert.deepEqual(scheduledTaskCounts([]),{});
});

test('切换月份按日历跨年，并将月底日期限制在目标月的最后一天',()=>{
  assert.equal(shiftCalendarMonth('2026-12-31',1),'2027-01-31');
  assert.equal(shiftCalendarMonth('2027-01-31',1),'2027-02-28');
  assert.equal(shiftCalendarMonth('2028-01-31',1),'2028-02-29');
  assert.equal(shiftCalendarMonth('2026-01-15',-1),'2025-12-15');
});

test('月历任务按日期分组，未完成优先，保留标题和状态且不重复展示父任务',()=>{
  const parent=createTask({title:'总任务',kind:'stage',scheduledOn:'2026-10-09'});
  const tasks=[parent,
    createTask({title:'已完成事项',scheduledOn:'2026-10-09',status:'done'}),
    createTask({title:'子任务',parentId:parent.id,scheduledOn:'2026-10-09'}),
    createTask({title:'重要事项',scheduledOn:'2026-10-09',important:true}),
    createTask({title:'下一天',scheduledOn:'2026-10-10'}),
    createTask({title:'未安排'}),
  ];
  const grouped=scheduledTasksByDate(tasks);
  assert.deepEqual(Object.keys(grouped).sort(),['2026-10-09','2026-10-10']);
  assert.deepEqual(grouped['2026-10-09']?.map(task=>[task.title,task.status]),[
    ['重要事项','todo'],['子任务','todo'],['已完成事项','done'],
  ]);
  assert.equal(grouped['2026-10-10']?.[0]?.title,'下一天');
  assert.deepEqual(scheduledTasksByDate([]),{});
});
