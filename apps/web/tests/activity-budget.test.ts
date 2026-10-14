import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace } from '../src/domain/tasks.ts';
import { categoryMinutes, startSession, emptyFocusState, stopSession, pauseSession, resumeSession, completeSession, readFocusSnapshot } from '../src/domain/pomodoro.ts';
import * as activity from '../src/domain/activity.ts';

test('任务默认归入工作，可选择娱乐类型并保留到任务数据',()=>{
  assert.equal(createTask({title:'写报告'}).category,'work');
  assert.equal(createTask({title:'晚间游戏',category:'entertainment'}).category,'entertainment');
  assert.equal(emptyWorkspace().settings.dailyEntertainmentMinutes,90);
});

test('正计时关联娱乐任务后，结束记录带活动类型并可汇总当天娱乐时长',()=>{
  let focus=emptyFocusState();
  focus=startSession(focus,'countup',{id:'game',title:'玩游戏',category:'entertainment'},0,'session-1');
  focus=stopSession(focus,25*60*1000);
  assert.equal(focus.records[0]?.taskCategory,'entertainment');
  assert.equal(categoryMinutes(focus.records,'1970-01-01','entertainment'),25);
  assert.equal(categoryMinutes(focus.records,'1970-01-01','work'),0);
});

test('旧专注记录没有活动类型时仍可读取，且不会误计入娱乐预算',()=>{
  assert.equal(categoryMinutes([{id:'old',taskId:'x',taskTitle:'旧记录',durationMs:60_000,completedAt:0}], '1970-01-01','entertainment'),0);
});

test('娱乐预算实时包含运行计时，暂停冻结、结束后不重复计入',()=>{
  const now=new Date(2026,9,9,10).getTime();
  let state=startSession(emptyFocusState(),'countup',{id:'game',title:'游戏',category:'entertainment'},now,'live');
  assert.equal(activity.entertainmentBudget(state,90,now+10*60000).usedMs,10*60000);
  state=pauseSession(state,now+10*60000);
  assert.equal(activity.entertainmentBudget(state,90,now+30*60000).usedMs,10*60000);
  state=resumeSession(state,now+30*60000);
  state=stopSession(state,now+35*60000);
  assert.equal(activity.entertainmentBudget(state,90,now+35*60000).usedMs,15*60000);
  assert.equal(readFocusSnapshot(JSON.parse(JSON.stringify(state))).records[0]?.durationMs,15*60000);
});

test('娱乐倒计时中途结束也保留实际时长，不把未玩满的一轮全额计入',()=>{
  const now=new Date(2026,9,9,10).getTime();
  const started=startSession(emptyFocusState(),'focus',{id:'game',title:'游戏',category:'entertainment'},now,'partial');
  const stopped=stopSession(started,now+5*60000);
  assert.equal(stopped.records[0]?.durationMs,5*60000);
  assert.equal(stopped.session?.status,'completed');
  assert.equal(stopSession(stopped,now+6*60000).records.length,1);
});

test('娱乐时间跨午夜按本地日期拆分，恢复与完成不会给今日计入昨日时长',()=>{
  const start=new Date(2026,9,9,23,50).getTime();
  let state=startSession(emptyFocusState(),'countup',{id:'game',title:'游戏',category:'entertainment'},start,'overnight');
  const end=new Date(2026,9,10,0,10).getTime();
  assert.equal(activity.entertainmentBudget(state,90,end).usedMs,10*60000);
  state=readFocusSnapshot(JSON.parse(JSON.stringify(stopSession(state,end))));
  assert.equal(activity.entertainmentBudget(state,90,end).usedMs,10*60000);
  assert.equal(categoryMinutes(state.records,'2026-10-09','entertainment'),10);
});

test('娱乐预算在80%和达到预算时分级提示，0预算仍可计时并提示达到',()=>{
  const now=new Date(2026,9,9,10).getTime();
  const state=startSession(emptyFocusState(),'countup',{id:'game',title:'游戏',category:'entertainment'},now,'limit');
  assert.equal(activity.entertainmentBudget(state,10,now+7*60000).level,'normal');
  assert.equal(activity.entertainmentBudget(state,10,now+8*60000).level,'near');
  assert.equal(activity.entertainmentBudget(state,10,now+10*60000).level,'reached');
  assert.equal(activity.entertainmentBudget(emptyFocusState(),0,now).level,'reached');
  const finished=completeSession(state,now+20*60000);
  assert.equal(finished,state);
});

test('预算及活动类型拒绝非法输入',()=>{
  assert.throws(()=>createTask({title:'错误类型',category:'invalid' as never}),/活动/);
  assert.throws(()=>activity.updateEntertainmentBudget(emptyWorkspace(),NaN),/预算/);
  assert.throws(()=>activity.updateEntertainmentBudget(emptyWorkspace(),2.5),/预算/);
  assert.equal(activity.updateEntertainmentBudget(emptyWorkspace(),60).settings.dailyEntertainmentMinutes,60);
});

test('达到预算的娱乐轮需确认，同日确认可继续，次日重新达到时需要再确认',()=>{
  const now=new Date(2026,9,9,10).getTime();
  const state=startSession(emptyFocusState(),'countup',{id:'game',title:'游戏',category:'entertainment'},now,'confirm');
  assert.equal(activity.entertainmentNeedsConfirmation(state,10,now+10*60000),true);
  state.session!.entertainmentAcknowledgedOn='2026-10-09';
  assert.equal(activity.entertainmentNeedsConfirmation(state,10,now+10*60000),false);
  assert.equal(activity.entertainmentNeedsConfirmation(state,10,new Date(2026,9,10,1).getTime()),true);
});

test('娱乐倒计时开始后立即结束可保存，损坏的每日统计拒绝读取',()=>{
  const state=startSession(emptyFocusState(),'focus',{id:'game',title:'游戏',category:'entertainment'},1000,'zero-game');
  const finished=readFocusSnapshot(JSON.parse(JSON.stringify(stopSession(state,1000))));
  assert.equal(finished.records.length,0);
  assert.throws(()=>readFocusSnapshot({...state,session:{...state.session,activityByDate:{'2026-10-09':'bad'}}}),/格式/);
});
