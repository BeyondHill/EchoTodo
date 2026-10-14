import assert from 'node:assert/strict';
import { mock, test } from 'node:test';
import { createPinia, setActivePinia } from 'pinia';
import { reactive } from 'vue';
import { createTask, emptyWorkspace } from '../../src/domain/tasks.ts';
import { toServerWorkspace } from '../../src/domain/serverWorkspace.ts';
import type { ServerSnapshot, ServerWorkspace } from '../../src/domain/serverWorkspace.ts';
import type { Workspace } from '../../src/domain/model.ts';
import type { WorkspaceChanges } from '../../src/domain/workspaceChanges.ts';

function deferred<T>() {
  let resolve!:(value:T)=>void;
  const promise=new Promise<T>(done=>{resolve=done;});
  return {promise,resolve};
}
const local=()=>({...emptyWorkspace(),tasks:[createTask({id:'guest',title:'游客任务'})]});
const withVersions=(workspace:ServerWorkspace,serverRevision:number):ServerSnapshot=>({serverRevision,workspace,recordVersions:{projects:Object.fromEntries(workspace.projects.map(p=>[p.id,serverRevision])),tasks:Object.fromEntries(workspace.tasks.map(t=>[t.id,serverRevision])),settings:serverRevision}});
const snapshot=(title:string,serverRevision=1):ServerSnapshot=>withVersions(toServerWorkspace({...emptyWorkspace(),tasks:[createTask({id:title,title})]}),serverRevision);
const emptyCloud=()=>withVersions(toServerWorkspace(emptyWorkspace()),0);
let disk:Workspace=local();
let diskError=false;
let backup:(revision?:number)=>Promise<void>=async()=>{};
let readRemote:()=>Promise<ServerSnapshot>=async()=>snapshot('云端任务');
let writeRemote:(value:ServerWorkspace,revision:number)=>Promise<ServerSnapshot>=async(value,revision)=>withVersions(value,revision+1);
let applyRemote:(changes:WorkspaceChanges)=>Promise<ServerSnapshot>;
let cloudBackup:(userId:string,value:ServerSnapshot)=>Promise<void>=async()=>{};
const account=reactive({user:{id:'1',username:'a',nickname:''} as {id:string;username:string;nickname:string}|null,sessionId:'a',client:{getWorkspace:()=>readRemote(),importWorkspace:(value:ServerWorkspace,revision:number)=>writeRemote(value,revision),applyWorkspaceChanges:(changes:WorkspaceChanges)=>applyRemote(changes)}});
mock.module('../../src/state/useAccount.ts',{exports:{useAccount:()=>account}});
mock.module('../../src/storage/database.ts',{exports:{
  loadWorkspace:async()=>{if(diskError)throw new Error('本地数据库不可用');return structuredClone(disk);},
  saveWorkspace:async(value:Workspace,revision:number)=>{assert.equal(revision,disk.revision);disk={...value,revision:revision+1};return disk;},
  backupCurrentWorkspace:(revision?:number)=>backup(revision),
  saveCloudBackup:(userId:string,value:ServerSnapshot)=>cloudBackup(userId,value),
}});
const {useWorkspace}=await import('../../src/state/useWorkspace.ts');
const windowEvents=new EventTarget();
const documentEvents=Object.assign(new EventTarget(),{hidden:false});
Object.defineProperty(globalThis,'window',{value:windowEvents,configurable:true});
Object.defineProperty(globalThis,'document',{value:documentEvents,configurable:true});
const settle=async()=>{for(let i=0;i<20;i++)await new Promise<void>(done=>setImmediate(done));};
function setup() {
  disk=local();diskError=false;backup=async()=>{};readRemote=async()=>snapshot('云端任务');
  writeRemote=async(workspace,revision)=>withVersions(workspace,revision+1);cloudBackup=async()=>{};
  let cloud=snapshot('云端任务');
  applyRemote=async changes=>{
    const workspace=structuredClone(cloud.workspace);
    const projects=new Map(workspace.projects.map(p=>[p.id,p]));
    const tasks=new Map(workspace.tasks.map(t=>[t.id,t]));
    for(const c of changes.projects)c.value===null?projects.delete(c.id):projects.set(c.id,c.value);
    for(const c of changes.tasks)c.value===null?tasks.delete(c.id):tasks.set(c.id,c.value);
    workspace.projects=[...projects.values()];workspace.tasks=[...tasks.values()];
    if(changes.settings)workspace.settings=changes.settings.value;
    cloud=withVersions(workspace,cloud.serverRevision+1);return cloud;
  };
  account.user={id:'1',username:'a',nickname:''};account.sessionId='a';
  setActivePinia(createPinia());return useWorkspace();
}

test('云端已有工作区时，本地数据库不可用也能读取并保存云端任务',async()=>{
  const store=setup();diskError=true;
  await store.reload();
  assert.equal(store.mode,'cloud');assert.equal(store.ready,true);assert.equal(store.state.tasks[0]?.title,'云端任务');
  await store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'新云端任务'})]}),{feedback:false});
  assert.equal(store.state.tasks.length,2);assert.equal(store.state.revision,2);
});
test('云端保存不替换游客工作区，退出登录仍读取原本的本地任务',async()=>{
  const store=setup();await store.reload();
  await store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'已保存云端'})]}),{feedback:false});
  await settle();account.user=null;account.sessionId='';await store.reload();
  assert.equal(store.mode,'local');assert.deepEqual(store.state.tasks.map(task=>task.title),['游客任务']);
});
test('云端保存期间切换账号，迟到结果不能代替新账号工作区',async()=>{
  const store=setup();const stop=store.startRuntime();
  try {
    await store.reload();const response=deferred<ServerSnapshot>();const started=deferred<void>();
    applyRemote=async()=>{started.resolve();return response.promise;};
    const save=store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'账号 A 新任务'})]}),{feedback:false}).catch(()=>{});await started.promise;
    readRemote=async()=>snapshot('账号 B 的任务',7);account.user={id:'2',username:'b',nickname:''};account.sessionId='b';
    response.resolve(snapshot('账号 A 的迟到任务',2));await save;await settle();
    assert.equal(store.state.tasks[0]?.title,'账号 B 的任务');assert.equal(store.state.revision,7);
  } finally {stop();store.$dispose();}
});
test('同步读取期间完成保存，旧 GET 响应不能回退已提交的版本',async()=>{
  const store=setup();await store.reload();const oldRead=deferred<ServerSnapshot>();const started=deferred<void>();
  readRemote=async()=>{started.resolve();return oldRead.promise;};
  const check=store.checkRevision();await started.promise;
  const save=store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'新保存任务'})]}),{feedback:false});
  oldRead.resolve(snapshot('旧 GET 任务',1));await Promise.all([check,save]);
  assert.equal(store.state.revision,2);assert.ok(store.state.tasks.some(task=>task.title==='新保存任务'));
});
test('迁移备份等待期间切换账号，不把游客数据传给新账号',async()=>{
  const store=setup();const stop=store.startRuntime();
  try {
    readRemote=async()=>emptyCloud();await store.reload();assert.equal(store.mode,'migration');
    const saved=deferred<void>();const started=deferred<void>();backup=async()=>{started.resolve();await saved.promise;};
    const migration=store.migrateLocalToCloud().catch(()=>{});await started.promise;
    let uploaded=false;writeRemote=async(workspace,revision)=>{uploaded=true;return withVersions(workspace,revision+1);};
    readRemote=async()=>snapshot('账号 B 的任务',7);account.user={id:'2',username:'b',nickname:''};account.sessionId='b';
    saved.resolve();await migration;await settle();assert.equal(uploaded,false);assert.equal(store.state.tasks[0]?.title,'账号 B 的任务');
  } finally {stop();store.$dispose();}
});
test('切换账号后云端读取失败，禁止把旧工作区保存到新账号',async()=>{
  const store=setup();const stop=store.startRuntime();
  try {
    await store.reload();readRemote=async()=>{throw new Error('网络错误');};
    account.user={id:'2',username:'b',nickname:''};account.sessionId='b';await settle();
    await assert.rejects(store.mutate(current=>current),/读取|加载/);assert.equal(store.ready,false);
  } finally {stop();store.$dispose();}
});
test('未登录创建任务只保存本机，云端 API 不可用不影响本地使用',async()=>{
  const store=setup();account.user=null;account.sessionId='';
  readRemote=async()=>{throw new Error('不应请求云端');};
  writeRemote=async()=>{throw new Error('不应写入云端');};
  await store.reload();
  await store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'离线任务'})]}));
  assert.equal(store.mode,'local');assert.equal(disk.revision,1);assert.equal(disk.tasks[1]?.title,'离线任务');
});
test('确认迁移时先备份准确本地版本，成功后只切换云端，原本机数据保留',async()=>{
  const store=setup();disk.revision=5;
  readRemote=async()=>emptyCloud();
  await store.reload();assert.equal(store.mode,'migration');
  let backedUp=false;
  backup=async revision=>{assert.equal(revision,5);backedUp=true;};
  writeRemote=async(workspace,revision)=>{assert.equal(backedUp,true);assert.equal(revision,0);return withVersions(workspace,1);};
  await store.migrateLocalToCloud();assert.equal(store.mode,'cloud');assert.equal(store.state.revision,1);
  assert.equal(store.state.tasks[0]?.title,'游客任务');assert.equal(disk.revision,5);
});
test('迁移前其他标签页更新本机记录，备份校验失败时不上传旧记录',async()=>{
  const store=setup();readRemote=async()=>emptyCloud();
  await store.reload();disk.revision++;
  backup=async revision=>{if(revision!==disk.revision)throw new Error('本机版本冲突');};
  writeRemote=async()=>{throw new Error('不应上传');};
  await assert.rejects(store.migrateLocalToCloud(),/本机版本冲突/);assert.equal(store.mode,'migration');assert.equal(store.state.tasks[0]?.title,'游客任务');
});
test('云端 409 保留当前记录和错误，不被定时同步掩盖或自动重试覆盖',async()=>{
  const store=setup();await store.reload();let writes=0;
  applyRemote=async()=>{writes++;throw Object.assign(new Error('云端版本冲突'),{status:409});};
  await assert.rejects(store.mutate(current=>({...current,tasks:[...current.tasks,createTask({title:'未保存草稿'})]})),/冲突/);
  readRemote=async()=>snapshot('其他设备任务',4);await store.checkRevision();
  assert.equal(store.state.tasks[0]?.title,'云端任务');assert.match(store.error,/冲突/);
  await assert.rejects(store.mutate(current=>current),/刷新/);assert.equal(writes,1);
  await store.reload();assert.equal(store.state.tasks[0]?.title,'其他设备任务');
});
test('未保存表单所在页面切回前台时读取其他设备已提交版本',async()=>{
  const store=setup();const stop=store.startRuntime();
  try {
    await store.reload();readRemote=async()=>snapshot('其他设备任务',4);
    windowEvents.dispatchEvent(new Event('focus'));await settle();
    assert.equal(store.state.tasks[0]?.title,'其他设备任务');assert.equal(store.state.revision,4);
  } finally {stop();store.$dispose();}
});
test('选择保留本机并使用空云端后，刷新继续云端模式，不重复要求迁移',async()=>{
  const store=setup();let cloud:ServerSnapshot=emptyCloud();
  readRemote=async()=>cloud;
  writeRemote=async(workspace,revision)=>{assert.equal(revision,0);cloud=withVersions(workspace,1);return cloud;};
  await store.reload();await store.useCloudWorkspace();await store.reload();
  assert.equal(store.mode,'cloud');assert.equal(store.state.tasks.length,0);assert.equal(store.state.revision,1);
  assert.equal(disk.tasks[0]?.title,'游客任务');
});

test('普通保存仅上传变化记录和记录版本，成功响应更新后续保存的版本',async()=>{
  const store=setup();await store.reload();let saves=0;
  applyRemote=async changes=>{
    saves++;assert.equal('expectedServerRevision' in changes,false);assert.deepEqual(changes.projects,[]);
    assert.equal(changes.tasks.length,1);assert.equal(changes.tasks[0]?.id,'云端任务');
    assert.equal(changes.tasks[0]?.expectedVersion,saves===1?1:6);
    return withVersions({...toServerWorkspace(store.state),tasks:[changes.tasks[0]!.value!]},6);
  };
  const rename=(title:string)=>store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title}))}),{feedback:false});
  await rename('修改一次');await rename('修改两次');assert.equal(store.state.tasks[0]?.title,'修改两次');
});

test('云端保存失败保持已读取记录，页面不显示未保存候选值',async()=>{
  const store=setup();await store.reload();
  applyRemote=async()=>{throw new Error('保存网络失败');};
  await assert.rejects(store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title:'失败候选'}))}),{feedback:false}),/失败/);
  assert.equal(store.state.tasks[0]?.title,'云端任务');assert.equal(store.state.revision,1);assert.match(store.notice,/尚未保存/);
});

test('旧备份格式可读但无可靠记录版本时阻止云端写入',async()=>{
  const store=setup();readRemote=async()=>({serverRevision:1,workspace:snapshot('云端任务').workspace});
  applyRemote=async()=>{throw new Error('不应发送');};await store.reload();
  await assert.rejects(store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title:'修改'}))})),/版本/);
  assert.equal(store.state.tasks[0]?.title,'云端任务');
});

test('前台同步同时更新版本映射，后续写入使用新记录版本',async()=>{
  const store=setup();await store.reload();readRemote=async()=>snapshot('云端任务',9);await store.checkRevision();
  applyRemote=async changes=>{
    assert.equal(changes.tasks[0]?.expectedVersion,9);
    return withVersions({...toServerWorkspace(store.state),tasks:[changes.tasks[0]!.value!]},10);
  };
  await store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title:'同步后修改'}))}),{feedback:false});
  assert.equal(store.state.revision,10);
});

test('确认恢复先备份当前云端快照，再携带聚合版本和删除版本提交差异',async()=>{
  const store=setup();const remote=snapshot('云端任务',8);remote.recordVersions!.tasks.removed=5;
  readRemote=async()=>remote;await store.reload();let backedUp=false;
  cloudBackup=async(userId,value)=>{assert.equal(userId,'1');assert.equal(value.serverRevision,8);assert.equal(value.recordVersions?.tasks.removed,5);backedUp=true;};
  applyRemote=async changes=>{
    assert.equal(backedUp,true);assert.equal(changes.expectedServerRevision,8);
    assert.deepEqual(changes.tasks.map(c=>({id:c.id,version:c.expectedVersion,deleted:c.value===null})),[{id:'云端任务',version:8,deleted:true},{id:'removed',version:5,deleted:false}]);
    return withVersions(toServerWorkspace({...emptyWorkspace(),tasks:[createTask({id:'removed',title:'备份任务'})]}),9);
  };
  await store.replaceFromServer(toServerWorkspace({...emptyWorkspace(),tasks:[createTask({id:'removed',title:'备份任务'})]}),8);
  assert.equal(store.state.tasks[0]?.title,'备份任务');
});

test('未改变业务记录时不发起云端保存，保留服务端列表顺序',async()=>{
  const store=setup();const remote=snapshot('第一项');remote.workspace.tasks.push(createTask({id:'second',title:'第二项'}));remote.recordVersions!.tasks.second=4;
  readRemote=async()=>remote;await store.reload();
  applyRemote=async()=>{throw new Error('不应请求');};
  await store.mutate(current=>({...current,tasks:[...current.tasks].reverse()}),{feedback:false});
  assert.deepEqual(store.state.tasks.map(t=>t.title),['第一项','第二项']);assert.equal(store.state.revision,1);
});

test('切换账号后同 ID 任务使用新会话的版本，不继承旧账号版本',async()=>{
  const store=setup();await store.reload();
  account.user={id:'2',username:'b',nickname:''};account.sessionId='b';
  readRemote=async()=>snapshot('云端任务',14);await store.reload();
  applyRemote=async changes=>{
    assert.equal(changes.tasks[0]?.expectedVersion,14);
    return withVersions({...toServerWorkspace(store.state),tasks:[changes.tasks[0]!.value!]},15);
  };
  await store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title:'账号 B 修改'}))}),{feedback:false});
  assert.equal(store.state.revision,15);
});

test('云端恢复备份保存失败时不发送变化请求并保留当前状态',async()=>{
  const store=setup();await store.reload();cloudBackup=async()=>{throw new Error('备份失败');};
  applyRemote=async()=>{throw new Error('不应发送');};
  await assert.rejects(store.replaceFromServer(toServerWorkspace(emptyWorkspace()),1),/备份失败/);
  assert.equal(store.state.tasks[0]?.title,'云端任务');assert.equal(store.state.revision,1);
});

test('同步版本不变但已补齐记录版本时允许保存，初始化迁移不依赖缺省猜测',async()=>{
  const store=setup();readRemote=async()=>({serverRevision:1,workspace:snapshot('云端任务').workspace});await store.reload();
  const displayed=store.state;
  readRemote=async()=>snapshot('云端任务');await store.checkRevision();
  assert.equal(store.state,displayed);
  applyRemote=async changes=>{
    assert.equal(changes.tasks[0]?.expectedVersion,1);
    return withVersions({...toServerWorkspace(store.state),tasks:[changes.tasks[0]!.value!]},2);
  };
  await store.mutate(current=>({...current,tasks:current.tasks.map(t=>({...t,title:'补齐后修改'}))}),{feedback:false});
  assert.equal(store.state.revision,2);
});
