import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createTask, emptyWorkspace, setTaskCompletion } from '../src/domain/tasks.ts';
import { emptyFocusState, startSession, completeSession, stopSession, resetSession } from '../src/domain/pomodoro.ts';
import { completionFeedback, focusFeedback, resolvePetState } from '../src/domain/pet.ts';

test('普通完成显示开心，重要完成显示庆祝；新增已完成、重复和撤回不反馈',()=>{
  const task=createTask({title:'第一件事'});
  const before={...emptyWorkspace(),tasks:[task]};
  const after=setTaskCompletion(before,task.id,true,'2026-10-10T01:00:00Z');
  assert.equal(completionFeedback(before,after),'happy');
  assert.equal(completionFeedback({...before,tasks:[{...task,important:true}]},{...after,tasks:[{...after.tasks[0]!,important:true}]}),'celebrate');
  assert.equal(completionFeedback(after,after),null);
  assert.equal(completionFeedback(after,setTaskCompletion(after,task.id,false,'')),null);
  assert.equal(completionFeedback(emptyWorkspace(),after),null);
});
test('完成最后一个子任务只产生一次阶段庆祝，部分完成仍为开心',()=>{
  const stage=createTask({title:'一个阶段',kind:'stage'});
  const first=createTask({title:'第一步',parentId:stage.id});
  const second=createTask({title:'第二步',parentId:stage.id});
  const before={...emptyWorkspace(),tasks:[stage,first,second]};
  const partial=setTaskCompletion(before,first.id,true,'2026-10-10T01:00:00Z');
  const done=setTaskCompletion(partial,second.id,true,'2026-10-10T01:01:00Z');
  assert.equal(completionFeedback(before,partial),'happy');
  assert.equal(completionFeedback(partial,done),'celebrate');
  assert.equal(completionFeedback(done,done),null);
});
test('计时运行专注，暂停和休息放松，完成后的加载默认待机',()=>{
  const active=startSession(emptyFocusState(),'focus',null,1000,'round');
  const session=active.session!;
  assert.equal(resolvePetState(null,null,1000),'idle');
  assert.equal(resolvePetState(session,null,1000),'focus');
  assert.equal(resolvePetState({...session,status:'paused'},null,1000),'tired');
  assert.equal(resolvePetState({...session,mode:'break'},null,1000),'tired');
  assert.equal(resolvePetState({...session,mode:'countup'},null,1000),'focus');
  assert.equal(resolvePetState({...session,status:'completed'},null,1000),'idle');
});
test('任务反馈覆盖运行状态，到期恢复专注；鼓励不打断计时',()=>{
  const session=startSession(emptyFocusState(),'focus',null,0,'round').session!;
  assert.equal(resolvePetState(session,{state:'happy',expiresAt:4000},3999),'happy');
  assert.equal(resolvePetState(session,{state:'celebrate',expiresAt:4000},1000),'celebrate');
  assert.equal(resolvePetState(session,{state:'happy',expiresAt:4000},4000),'focus');
  assert.equal(resolvePetState(session,{state:'encourage',expiresAt:4000},1000),'focus');
  assert.equal(resolvePetState({...session,status:'paused'},{state:'encourage',expiresAt:4000},1000),'tired');
  assert.equal(resolvePetState(null,{state:'encourage',expiresAt:4000},1000),'encourage');
  assert.equal(resolvePetState(null,{state:'encourage',expiresAt:4000},4000),'idle');
});
test('成功结算同一活动计时显示休息，取消、旧记录和换轮不反馈',()=>{
  const active=startSession(emptyFocusState(),'focus',null,0,'round');
  const finished=completeSession(active,25*60000);
  assert.equal(focusFeedback(active,finished),'tired');
  assert.equal(focusFeedback(finished,finished),null);
  assert.equal(focusFeedback(active,resetSession(active)),null);
  const next=startSession(finished,'focus',null,26*60000,'next');
  assert.equal(focusFeedback(active,next),null);
  const countup=startSession(emptyFocusState(),'countup',null,0,'up');
  assert.equal(focusFeedback(countup,stopSession(countup,5000)),'tired');
  const rest=startSession(emptyFocusState(),'break',null,0,'rest');
  assert.equal(focusFeedback(rest,completeSession(rest,5*60000)),null);
});
