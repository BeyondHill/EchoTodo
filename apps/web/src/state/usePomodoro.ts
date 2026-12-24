import { defineStore } from 'pinia';
import { computed, ref, shallowRef, watch } from 'vue';
import { categoryMinutes, completeSession, elapsedTime, emptyFocusState, focusSummary, pauseSession, remainingTime, resetSession, resumeSession, startSession, stopSession, updateFocusSettings } from '../domain/pomodoro.ts';
import type { FocusMode, FocusSettings, FocusState } from '../domain/pomodoro.ts';
import type { TaskCategory } from '../domain/model.ts';
import { localDate } from '../domain/views.ts';
import { loadFocusState, saveFocusState } from '../storage/database.ts';
import { entertainmentBudget, entertainmentNeedsConfirmation } from '../domain/activity.ts';
import { fromCloudFocusRecord, mergeFocusRecords, toCloudFocusRecord } from '../domain/journal.ts';
import { useAccount } from './useAccount.ts';
import { useWorkspace } from './useWorkspace.ts';

export const usePomodoro=defineStore('pomodoro',()=>{
  const workspace=useWorkspace();
  const account=useAccount();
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
  let cloudSyncing=false;
  const focusScope=()=>account.user?.id || undefined;

  async function syncRecordsWithCloud(recordsToPush?: FocusState['records']) {
    const sid=account.sessionId;
    const scope=focusScope();
    if(!sid || !scope || cloudSyncing)return;
    cloudSyncing=true;
    try {
      const payload=(recordsToPush ?? state.value.records).slice(-500).map(toCloudFocusRecord);
      const remoteRaw=payload.length
        ? await account.client.mergeFocusSessions(payload,sid)
        : await account.client.listFocusSessions(sid);
      if(account.sessionId!==sid || focusScope()!==scope)return;
      const remote=remoteRaw.map(fromCloudFocusRecord);
      const persist=chain.then(async()=>{
        if(account.sessionId!==sid || focusScope()!==scope || !ready.value)return;
        const previous=state.value;
        const merged=mergeFocusRecords(previous.records,remote);
        if(merged.length!==previous.records.length) {
          saving.value=true;
          try {
            state.value=await saveFocusState({...previous,records:merged},previous.revision,scope);
          } finally {
            saving.value=false;
          }
        }
        error.value='';
        notice.value='专注记录已与云端同步';
      });
      chain=persist.catch(()=>{});
      await persist;
    } catch(e) {
      if(account.sessionId===sid && focusScope()===scope) {
        error.value=e instanceof Error?`云端同步失败（本地已保留）：${e.message}`:'专注记录云端同步失败，本地已保留';
      }
    } finally {
      cloudSyncing=false;
    }
  }

  watch(()=>account.sessionId,()=>{
    if(ready.value) {
      void reload();
    }
  });

  async function reload() {
    if(saving.value){refreshPending=true;return;}
    if(loading.value)return;
    const scope=focusScope();
    const sid=account.sessionId;
    loading.value=true;
    try {
      const loaded=await loadFocusState(scope);
      if(focusScope()!==scope || account.sessionId!==sid)return;
      state.value=loaded;ready.value=true;error.value='';notice.value='';now.value=Date.now();
    }
    catch(e){error.value=e instanceof Error?e.message:'无法读取番茄钟';}
    finally{loading.value=false;}
    tick();
    if(account.sessionId && account.user && ready.value) {
      void syncRecordsWithCloud();
    }
  }
  function mutate(change:(current:FocusState)=>FocusState):Promise<void> {
    const scope=focusScope();
    const sid=account.sessionId;
    const operation=chain.then(async()=>{
      if(!ready.value || loading.value)throw new Error('请先读取番茄钟数据');
      if(focusScope()!==scope || account.sessionId!==sid)return;
      saving.value=true;
      error.value='';
      notice.value='';
      try {
        const previous=state.value;
        const candidate=change(completeSession(previous,Date.now()));
        state.value=await saveFocusState(candidate,previous.revision,scope);
        now.value=Date.now();
        notice.value='已保存在此浏览器';
        channel?.postMessage({scope:scope ?? 'guest',revision:state.value.revision});
        if(state.value.records.length>previous.records.length && account.user) {
          const added=state.value.records.slice(previous.records.length);
          void syncRecordsWithCloud(added);
        }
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
    const scope=focusScope();
    void mutate(current=>completeSession(current,Date.now())).catch(async()=>{
      // Another tab may have settled the same round. Read its result instead of recording twice.
      try{
        const latest=await loadFocusState(scope);
        if(focusScope()===scope && latest.session?.id===id && latest.session.status==='completed'){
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
      channel=new BroadcastChannel('echotodo-pomodoro');
      channel.onmessage=()=>void reload();
    }
    document.addEventListener('visibilitychange',sync);
    window.addEventListener('focus',sync);
    void reload();
    return ()=>{clearInterval(timer);channel?.close();channel=undefined;document.removeEventListener('visibilitychange',sync);window.removeEventListener('focus',sync);};
  }
  return {state,now,ready,loading,saving,error,notice,remaining,elapsed,timeLabel,today,summary,todayRecords,entertainmentMinutes,entertainment,needsEntertainmentConfirmation,budgetConfirmationRequested,reload,start,pause,resume,acknowledgeEntertainment,reset,stop,configure,startRuntime};
});
