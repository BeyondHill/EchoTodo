import { defineStore } from 'pinia';
import { ref, shallowRef, watch } from 'vue';
import type { Workspace } from '../domain/model.ts';
import { emptyWorkspace } from '../domain/tasks.ts';
import { loadWorkspace, saveWorkspace, backupCurrentWorkspace, saveCloudBackup } from '../storage/database.ts';
import { completionFeedback } from '../domain/pet.ts';
import { usePet } from './usePet.ts';
import { toServerWorkspace, readServerWorkspace, readServerSnapshot } from '../domain/serverWorkspace.ts';
import type { ServerSnapshot, ServerWorkspace } from '../domain/serverWorkspace.ts';
import { buildWorkspaceChanges } from '../domain/workspaceChanges.ts';
import { useAccount } from './useAccount.ts';
import { resolveWorkspaceSyncMode } from '../domain/workspaceSync.ts';
import type { WorkspaceSyncMode } from '../domain/workspaceSync.ts';

export const useWorkspace = defineStore('workspace',() => {
  const account=useAccount();
  const state=shallowRef<Workspace>(emptyWorkspace());
  const loading=ref(true);
  const saving=ref(false);
  const ready=ref(false);
  const error=ref('');
  const notice=ref('');
  const mode=ref<WorkspaceSyncMode>('local');
  const migration=shallowRef<{local:Workspace;remote:ServerSnapshot}|null>(null);
  let chain:Promise<void>=Promise.resolve();
  let loadedSessionId:string|null=null;
  let loadGeneration=0;
  let conflict=false;
  let cloudSnapshot:{sessionId:string;state:Workspace;snapshot:ServerSnapshot}|null=null;
  const fromRemote=(snapshot:ServerSnapshot):Workspace=>({...readServerWorkspace(snapshot.workspace),revision:snapshot.serverRevision});
  const message=(e:unknown,fallback:string)=>e instanceof Error?e.message:fallback;
  function assertSession(sessionId:string) {
    if(account.sessionId!==sessionId)throw new Error('登录账号已变化，请重新读取工作区；没有向新账号保存数据');
  }
  function serial(work:()=>Promise<void>):Promise<void> {
    const operation=chain.then(work);
    chain=operation.catch(()=>{});
    return operation;
  }
  function selectCloud(snapshot:ServerSnapshot) {
    const remote=readServerSnapshot(snapshot);
    state.value=fromRemote(remote);
    cloudSnapshot={sessionId:account.sessionId,state:state.value,snapshot:remote};
    mode.value='cloud';migration.value=null;conflict=false;
  }
  function reload():Promise<void> {
    const sessionId=account.sessionId;
    const generation=++loadGeneration;
    const current=()=>account.sessionId===sessionId && loadGeneration===generation;
    if(loadedSessionId!==sessionId) {
      ready.value=false;migration.value=null;state.value=emptyWorkspace();cloudSnapshot=null;
    }
    loading.value=true;
    return serial(async()=>{
      if(!current())return;
      try {
        if(sessionId && account.user) {
          const remote=await account.client.getWorkspace(sessionId);
          if(!current())return;
          // Cloud reads and writes do not depend on IndexedDB. Only first-login migration reads it.
          let local:Workspace|null=null;
          let localError='';
          if(remote.serverRevision===0) {
            try {local=await loadWorkspace();}
            catch(e) {localError=message(e,'本机记录无法读取');}
            if(!current())return;
          }
          if(local && resolveWorkspaceSyncMode(local,remote,true)==='migration') {
            state.value=local;mode.value='migration';migration.value={local,remote};cloudSnapshot=null;
            notice.value='检测到本机记录，请先选择迁移到云端';
          } else {
            selectCloud(remote);
            notice.value=localError?`已读取云端；${localError}，本机记录未迁移`:'已从云端读取工作区';
          }
        } else {
          const local=await loadWorkspace();
          if(!current())return;
          state.value=local;mode.value='local';migration.value=null;notice.value='';cloudSnapshot=null;
        }
        loadedSessionId=sessionId;ready.value=true;error.value='';conflict=false;
      } catch(e) {
        if(current())error.value=message(e,'读取失败');
      } finally {
        if(current())loading.value=false;
      }
    });
  }
  function migrateLocalToCloud():Promise<void> {
    const pending=migration.value;
    const sessionId=account.sessionId;
    return serial(async()=>{
      assertSession(sessionId);
      if(!pending || pending!==migration.value || !account.user || loading.value)throw new Error('没有待迁移的本地工作区，请重新读取');
      saving.value=true;error.value='';notice.value='';
      try {
        await backupCurrentWorkspace(pending.local.revision);
        assertSession(sessionId);
        const snapshot=await account.client.importWorkspace(toServerWorkspace(pending.local),pending.remote.serverRevision,sessionId);
        assertSession(sessionId);
        selectCloud(snapshot);notice.value='本地记录已迁移到云端，本机副本仍保留';
      } catch(e) {
        if(account.sessionId===sessionId) {
          error.value=message(e,'迁移失败');notice.value='迁移未完成，本地记录仍保留';
        }
        throw e;
      } finally {saving.value=false;}
    });
  }
  function useCloudWorkspace():Promise<void> {
    const pending=migration.value;
    const sessionId=account.sessionId;
    return serial(async()=>{
      assertSession(sessionId);
      if(!pending || pending!==migration.value || !account.user || loading.value)throw new Error('没有待处理的迁移，请重新读取');
      saving.value=true;error.value='';
      try {
        await backupCurrentWorkspace(pending.local.revision);
        assertSession(sessionId);
        let remote=await account.client.getWorkspace(sessionId);
        assertSession(sessionId);
        if(remote.serverRevision===0) {
          remote=await account.client.importWorkspace(remote.workspace,0,sessionId);
          assertSession(sessionId);
        }
        selectCloud(remote);notice.value='已切换到云端，本机记录与备份仍保留';
      } catch(e) {
        if(account.sessionId===sessionId)error.value=message(e,'切换云端失败');
        throw e;
      } finally {saving.value=false;}
    });
  }
  function mutate(change:(current:Workspace)=>Workspace,options:{backup?:boolean;feedback?:boolean}={}):Promise<void> {
    const sessionId=account.sessionId;
    return serial(async()=>{
      try {
        assertSession(sessionId);
        if(!ready.value || loading.value || loadedSessionId!==sessionId)throw new Error('数据尚未加载，请先重试读取');
        if(mode.value==='migration')throw new Error('请先在设置与账号中完成本地记录迁移');
        if(conflict)throw new Error('云端已有更新，请先刷新数据并核对草稿');
        saving.value=true;error.value='';notice.value='';
        const current=state.value;
        const candidate=change(structuredClone(current));
        if(mode.value==='cloud') {
          const metadata=cloudSnapshot;
          if(!metadata || metadata.sessionId!==sessionId || metadata.state!==current || !metadata.snapshot.recordVersions)throw new Error('云端缺少当前记录版本，请重新读取工作区后保存');
          const changes=buildWorkspaceChanges(current,candidate,metadata.snapshot.recordVersions,options.backup?current.revision:undefined);
          if(options.backup) {
            await saveCloudBackup(account.user!.id,metadata.snapshot);
            assertSession(sessionId);
          }
          if(changes.projects.length || changes.tasks.length || changes.settings || options.backup) {
            const snapshot=await account.client.applyWorkspaceChanges(changes,sessionId);
            assertSession(sessionId);
            selectCloud(snapshot);
          }
          notice.value='已保存到云端';
        } else {
          const saved=await saveWorkspace(candidate,current.revision,options.backup);
          assertSession(sessionId);
          state.value=saved;notice.value='已保存在此浏览器';
        }
        const feedback=completionFeedback(current,state.value);
        if(feedback && options.feedback!==false)usePet().show(feedback);
      } catch(e) {
        if(account.sessionId===sessionId) {
          if(e && typeof e==='object' && 'status' in e && e.status===409)conflict=true;
          notice.value='修改尚未保存';error.value=message(e,'保存失败');
        }
        throw e;
      } finally {saving.value=false;}
    });
  }
  function replaceFromServer(snapshot:ServerWorkspace,expectedRevision:number):Promise<void> {
    const candidate=readServerWorkspace(snapshot);
    return mutate(current=>{
      if(current.revision!==expectedRevision)throw new Error('工作区已有更新，请重新确认；没有覆盖数据');
      return {...candidate,revision:current.revision};
    },{backup:true,feedback:false});
  }
  async function checkRevision() {
    if(!ready.value || saving.value || loading.value || mode.value==='migration' || conflict)return;
    const sessionId=account.sessionId;
    const current=state.value;
    const generation=loadGeneration;
    const applicable=()=>account.sessionId===sessionId && loadedSessionId===sessionId && loadGeneration===generation && state.value===current && ready.value && !saving.value && !loading.value && !conflict;
    try {
      if(mode.value==='cloud') {
        const latest=await account.client.getWorkspace(sessionId);
        if(applicable()) {
          if(latest.serverRevision!==current.revision) {
            selectCloud(latest);notice.value='已同步其他设备的更新';error.value='';
          } else {
            cloudSnapshot={sessionId,state:current,snapshot:readServerSnapshot(latest)};
          }
        }
      } else {
        const latest=await loadWorkspace();
        if(applicable() && latest.revision!==current.revision)error.value='其他标签页已有更新，请刷新数据；未覆盖当前记录';
      }
    } catch(e) {
      if(applicable())error.value=message(e,'检查数据更新失败');
    }
  }
  function startRuntime() {
    const stop=watch(()=>account.sessionId,()=>{void reload();},{flush:'sync'});
    const sync=()=>{if(!document.hidden)void checkRevision();};
    window.addEventListener('focus',sync);document.addEventListener('visibilitychange',sync);
    const timer=setInterval(sync,30000);
    return ()=>{stop();clearInterval(timer);window.removeEventListener('focus',sync);document.removeEventListener('visibilitychange',sync);};
  }
  return {state,mode,migration,loading,saving,ready,error,notice,reload,mutate,checkRevision,startRuntime,migrateLocalToCloud,useCloudWorkspace,replaceFromServer};
});
