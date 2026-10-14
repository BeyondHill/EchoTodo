import { defineStore } from 'pinia';
import { computed, ref, shallowRef } from 'vue';
import { categoryMinutes, completeSession, elapsedTime, emptyFocusState, focusSummary, pauseSession, remainingTime, resetSession, resumeSession, startSession, stopSession, updateFocusSettings } from '../domain/pomodoro.ts';
import type { FocusMode, FocusSettings, FocusState } from '../domain/pomodoro.ts';
import type { TaskCategory } from '../domain/model.ts';
import { localDate } from '../domain/views.ts';
import { loadFocusState, saveFocusState } from '../storage/database.ts';
import { entertainmentBudget, entertainmentNeedsConfirmation } from '../domain/activity.ts';
import { useWorkspace } from './useWorkspace.ts';
import { focusFeedback } from '../domain/pet.ts';
import { usePet } from './usePet.ts';

export const usePomodoro=defineStore('pomodoro',()=>{
  const workspace=useWorkspace();
  const state=shallowRef<FocusState>(emptyFocusState());
  const now=ref(Date.now());
  const ready=ref(false);
  const loading=ref(false);
  const saving=ref(false);
  const error=ref('');
  const notice=ref('');
  const remaining=computed(()=>remainingTime(state.value.session,now.value));
  const elapsed=computed(()=>elapsedTime(state.value.session,now.value));
  const timeLabel=computed(()=>{
    const countup=state.value.session?.mode==='countup';
    const seconds=countup?Math.floor(elapsed.value/1000):Math.ceil(remaining.value/1000);
    if(countup && seconds>=3600)return `${String(Math.floor(seconds/3600)).padStart(2,'0')}:${String(Math.floor(seconds/60)%60).padStart(2,'0')}:${String(seconds%60).padStart(2,'0')}`;
    return `${String(Math.floor(seconds/60)).padStart(2,'0')}:${String(seconds%60).padStart(2,'0')}`;
  });
  const today=computed(()=>localDate(new Date(now.value)));
  const summary=computed(()=>focusSummary(state.value.records,today.value));
  const todayRecords=computed(()=>state.value.records.filter(item=>localDate(new Date(item.completedAt))===today.value).slice().reverse());
  const entertainmentMinutes=computed(()=>categoryMinutes(state.value.records,today.value,'entertainment'));
  const entertainment=computed(()=>entertainmentBudget(state.value,workspace.state.settings.dailyEntertainmentMinutes,now.value));
  const needsEntertainmentConfirmation=computed(()=>entertainmentNeedsConfirmation(state.value,workspace.state.settings.dailyEntertainmentMinutes,now.value));
  const budgetConfirmationRequested=ref(false);
  let chain:Promise<void>=Promise.resolve();
  let channel:BroadcastChannel|undefined;
  let refreshPending=false;
  let suppressSettlementFeedback=false;
  async function reload() {
    if(saving.value){refreshPending=true;return;}
    if(loading.value)return;
    loading.value=true;
    try {state.value=await loadFocusState();ready.value=true;error.value='';notice.value='';now.value=Date.now();}
    catch(e){error.value=e instanceof Error?e.message:'无法读取番茄钟';}
    finally{loading.value=false;}
    suppressSettlementFeedback=true;
    tick();
    suppressSettlementFeedback=false;
  }
  function mutate(change:(current:FocusState)=>FocusState):Promise<void> {
    const silent=suppressSettlementFeedback;
    const operation=chain.then(async()=>{
      if(!ready.value || loading.value)throw new Error('请先读取番茄钟数据');
      saving.value=true;
      error.value='';
      notice.value='';
      try {
        const previous=state.value;
        const candidate=change(completeSession(previous,Date.now()));
        state.value=await saveFocusState(candidate,previous.revision);
        const feedback=focusFeedback(previous,state.value);
        if(feedback && !silent)usePet().show(feedback);
        now.value=Date.now();
        notice.value='已保存在此浏览器';
        channel?.postMessage(state.value.revision);
      }catch(e){error.value=e instanceof Error?e.message:'番茄钟保存失败，修改尚未保存';throw e;}
      finally{saving.value=false;if(refreshPending){refreshPending=false;void reload();}}
    });
    chain=operation.catch(()=>{});
    return operation;
  }
  function tick() {
    now.value=Date.now();
    if(!ready.value || loading.value || saving.value || error.value || state.value.session?.status!=='running' || state.value.session.mode==='countup' || remaining.value>0)return;
    const id=state.value.session.id;
    void mutate(current=>completeSession(current,Date.now())).catch(async()=>{
      // Another tab may have settled the same round. Read its result instead of recording twice.
      try{
        const latest=await loadFocusState();
        if(latest.session?.id===id && latest.session.status==='completed'){
          state.value=latest;error.value='';
        }
      }catch { /* Keep the original visible storage error. */ }
    });
  }
  function start(mode:FocusMode,task:{id:string;title:string;category?:TaskCategory}|null) {return mutate(current=>startSession(current,mode,task,Date.now(),crypto.randomUUID()));}
  function pause() {return mutate(current=>pauseSession(current,Date.now()));}
  function resume() {
    if(needsEntertainmentConfirmation.value){budgetConfirmationRequested.value=true;return Promise.resolve();}
    return mutate(current=>resumeSession(current,Date.now()));
  }
  function acknowledgeEntertainment() {return mutate(current=>{
    if(current.session?.taskCategory!=='entertainment' || current.session.status==='completed')return current;
    return resumeSession({...current,session:{...current.session,entertainmentAcknowledgedOn:localDate(new Date())}},Date.now());
  });}
  function reset() {return mutate(resetSession);}
  function stop() {return mutate(current=>stopSession(current,Date.now()));}
  function configure(settings:FocusSettings) {return mutate(current=>updateFocusSettings(current,settings));}
  function startRuntime() {
    const timer=setInterval(tick,1000);
    const sync=()=>{if(!document.hidden)void reload();};
    if(typeof BroadcastChannel!=='undefined') {
      channel=new BroadcastChannel('taskloom-pomodoro');
      channel.onmessage=()=>void reload();
    }
    document.addEventListener('visibilitychange',sync);
    window.addEventListener('focus',sync);
    void reload();
    return ()=>{clearInterval(timer);channel?.close();channel=undefined;document.removeEventListener('visibilitychange',sync);window.removeEventListener('focus',sync);};
  }
  return {state,now,ready,loading,saving,error,notice,remaining,elapsed,timeLabel,today,summary,todayRecords,entertainmentMinutes,entertainment,needsEntertainmentConfirmation,budgetConfirmationRequested,reload,start,pause,resume,acknowledgeEntertainment,reset,stop,configure,startRuntime};
});
