import assert from 'node:assert/strict';
import test from 'node:test';
import { emptyFocusState, startSession, remainingTime, elapsedTime, pauseSession, resumeSession, completeSession, stopSession, resetSession, updateFocusSettings, focusSummary, readFocusSnapshot, activeFocusSelection } from '../src/domain/pomodoro.ts';

test('截止时间决定剩余时间，暂停后不随时钟变化，继续排除暂停时长',()=>{
  const started=startSession(emptyFocusState(),'focus',{id:'task-1',title:'写方案'},1000,'round-1');
  assert.equal(remainingTime(started.session,61000),1440000);
  const paused=pauseSession(started,61000);
  assert.equal(remainingTime(paused.session,9000000),1440000);
  const resumed=resumeSession(paused,9000000);
  assert.equal(resumed.session?.endsAt,10440000);
  assert.equal(remainingTime(resumed.session,9060000),1380000);
  assert.equal(started.session?.status,'running');
  assert.throws(()=>startSession(resumed,'break',null,9060000,'round-2'),/结束/);
});

test('自然到时只记录一次专注，休息与中途结束不计入轮数',()=>{
  const started=startSession(emptyFocusState(),'focus',null,1000,'round-1');
  assert.equal(completeSession(started,10000),started);
  const completed=completeSession(started,1501000);
  assert.equal(completed.session?.status,'completed');
  assert.equal(completed.records.length,1);
  assert.equal(completed.records[0]?.durationMs,1500000);
  assert.equal(completed.records[0]?.completedAt,1501000);
  assert.equal(completeSession(completed,9999999),completed);
  assert.equal(resetSession(started).records.length,0);
  const rest=startSession(completed,'break',null,2000000,'round-2');
  assert.equal(completeSession(rest,2300000).records.length,1);
});

test('刷新恢复可结算已到时周期，统计按完成日期且保持任务关联快照',()=>{
  const started=startSession(emptyFocusState(),'focus',{id:'task-2',title:'读书'},new Date(2026,9,9,10).getTime(),'round-1');
  const restored=readFocusSnapshot(JSON.parse(JSON.stringify(started)));
  const finished=completeSession(restored,new Date(2026,9,10,10).getTime());
  assert.equal(finished.records[0]?.taskTitle,'读书');
  assert.deepEqual(focusSummary(finished.records,'2026-10-09'),{rounds:1,minutes:25});
  assert.deepEqual(focusSummary(finished.records,'2026-10-10'),{rounds:0,minutes:0});
});

test('时长设置校验并固定当前轮时长，无记录正常初始化，损坏数据不覆盖',()=>{
  assert.equal(readFocusSnapshot(undefined).revision,0);
  const configured=updateFocusSettings(emptyFocusState(),{focusMinutes:30,breakMinutes:10});
  assert.equal(startSession(configured,'focus',null,1000,'a').session?.durationMs,1800000);
  assert.throws(()=>updateFocusSettings(configured,{focusMinutes:0,breakMinutes:5}),/时长/);
  assert.throws(()=>updateFocusSettings(configured,{focusMinutes:2.5,breakMinutes:5}),/时长/);
  const active=startSession(configured,'focus',null,1000,'b');
  assert.throws(()=>updateFocusSettings(active,{focusMinutes:35,breakMinutes:5}),/结束/);
  assert.throws(()=>readFocusSnapshot({...active,session:{...active.session,endsAt:null}}),/格式/);
  assert.throws(()=>readFocusSnapshot({schemaVersion:1,revision:0}),/格式/);
});

test('恢复已结束轮次不能覆盖下一轮的任务或模式选择，活动轮才回填',()=>{
  const started=startSession(emptyFocusState(),'focus',{id:'task-a',title:'任务A'},1000,'a');
  const completed=completeSession(started,1501000);
  assert.equal(activeFocusSelection(readFocusSnapshot(JSON.parse(JSON.stringify(completed))).session),null);
  assert.deepEqual(activeFocusSelection(started.session),{mode:'focus',taskId:'task-a'});
  assert.deepEqual(activeFocusSelection(pauseSession(started,2000).session),{mode:'focus',taskId:'task-a'});
});

test('正计时从零向上累计，暂停冻结，结束时记录实际专注时长',()=>{
  const started=startSession(emptyFocusState(),'countup',{id:'task-c',title:'自由专注'},1000,'countup-1');
  assert.equal(elapsedTime(started.session,1000),0);
  assert.equal(elapsedTime(started.session,31000),30000);
  const paused=pauseSession(started,31000);
  assert.equal(elapsedTime(paused.session,900000),30000);
  const resumed=resumeSession(paused,900000);
  assert.equal(elapsedTime(resumed.session,930000),60000);
  const stopped=stopSession(resumed,930000);
  assert.equal(stopped.session?.status,'completed');
  assert.equal(stopped.records.length,1);
  assert.equal(stopped.records[0]?.durationMs,60000);
  assert.equal(stopped.records[0]?.taskTitle,'自由专注');
  assert.equal(completeSession(resumed,9999999),resumed);
});

test('正计时运行与暂停记录可保存恢复，支持超过三小时，重复结束不重复记录',()=>{
  const started=startSession(emptyFocusState(),'countup',null,1000,'long');
  assert.equal(elapsedTime(readFocusSnapshot(JSON.parse(JSON.stringify(started))).session,10861000),10860000);
  const paused=readFocusSnapshot(JSON.parse(JSON.stringify(pauseSession(started,10861000))));
  const resumed=readFocusSnapshot(JSON.parse(JSON.stringify(resumeSession(paused,20000000))));
  assert.equal(elapsedTime(resumed.session,20060000),10920000);
  const finished=readFocusSnapshot(JSON.parse(JSON.stringify(stopSession(resumed,20060000))));
  assert.equal(finished.records[0]?.durationMs,10920000);
  assert.equal(stopSession(finished,30000000),finished);
  assert.equal(stopSession(startSession(emptyFocusState(),'countup',null,1000,'zero'),1000).records.length,0);
});
