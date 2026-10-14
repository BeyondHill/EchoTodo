import assert from 'node:assert/strict';
import { test } from 'node:test';
import { emptyWorkspace, createTask } from '../src/domain/tasks.ts';
import { toServerWorkspace, readServerSnapshot } from '../src/domain/serverWorkspace.ts';

test('上传去掉本地版本并补齐旧 urgency，保持本地原对象不变',()=>{
  const local=emptyWorkspace();local.revision=42;
  local.tasks=[createTask({title:'记录一件事'})];delete local.tasks[0]!.urgent;
  const remote=toServerWorkspace(local);
  assert.equal('revision' in remote,false);
  assert.equal(remote.tasks[0]!.urgent,false);
  assert.equal(local.tasks[0]!.urgent,undefined);
  assert.equal(local.revision,42);
});
test('远端版本独立于本地版本，缺省 nullable 字段转为 null',()=>{
  const workspace=toServerWorkspace(emptyWorkspace());
  const task=createTask({title:'云端记录'});delete (task as Partial<typeof task>).parentId;
  workspace.tasks=[task];
  const result=readServerSnapshot({serverRevision:7,workspace});
  assert.equal(result.serverRevision,7);assert.equal(result.workspace.tasks[0]!.parentId,null);
  assert.equal('revision' in result.workspace,false);
});
test('替换前拒绝错误类型、伪日期、未知字段及孤立关系',()=>{
  const make=()=>({serverRevision:1,workspace:{...emptyWorkspace(),revision:undefined,tasks:[createTask({title:'任务'})]}});
  // An explicit local revision, even undefined, is outside the remote contract.
  assert.throws(()=>readServerSnapshot(make()));
  const valid=()=>({serverRevision:1,workspace:toServerWorkspace({...emptyWorkspace(),tasks:[createTask({title:'任务'})]})});
  for(const change of [
    (v:ReturnType<typeof valid>)=>{v.workspace.tasks[0]!.scheduledOn='2026-02-30';},
    (v:ReturnType<typeof valid>)=>{v.workspace.tasks[0]!.projectId='missing';},
    (v:ReturnType<typeof valid>)=>{v.workspace.tasks[0]!.parentId=v.workspace.tasks[0]!.id;},
    (v:ReturnType<typeof valid>)=>{v.workspace.tasks[0]!.status='done';},
    (v:ReturnType<typeof valid>)=>{v.workspace.settings.dailyEntertainmentMinutes=721;},
    (v:ReturnType<typeof valid>)=>{v.serverRevision=-1;},
    (v:ReturnType<typeof valid>)=>{v.workspace.tasks.push({...v.workspace.tasks[0]!});},
  ]) {const value=valid();change(value);assert.throws(()=>readServerSnapshot(value));}
});
test('父子任务和已完成项目状态不一致时拒绝导入，不静默修正',()=>{
  const parent=createTask({id:'stage',title:'总任务',kind:'stage'});
  const child=createTask({id:'child',title:'子任务',parentId:'stage',status:'done',completedAt:'2026-10-11T00:00:00Z'});
  assert.throws(()=>toServerWorkspace({...emptyWorkspace(),tasks:[parent,child]}));
  parent.status='done';parent.completedAt=child.completedAt;
  assert.doesNotThrow(()=>toServerWorkspace({...emptyWorkspace(),tasks:[parent,child]}));
});

test('读取记录版本包括已删除 ID，特殊 ID 保持为普通数据',()=>{
  const workspace=toServerWorkspace({...emptyWorkspace(),tasks:[createTask({id:'__proto__',title:'特殊 ID'})]});
  const recordVersions={projects:{deleted:3},tasks:JSON.parse('{"__proto__":2,"removed":4}'),settings:1};
  const result=readServerSnapshot({serverRevision:5,workspace,recordVersions});
  assert.equal(result.recordVersions?.tasks['__proto__'],2);
  assert.equal(result.recordVersions?.tasks.removed,4);
  assert.deepEqual(result.recordVersions?.projects,{deleted:3});
});

test('记录版本拒绝漏项、无效数字、未知字段与非空未初始化工作区',()=>{
  const make=()=>({serverRevision:5,workspace:toServerWorkspace({...emptyWorkspace(),tasks:[createTask({id:'one',title:'任务'})]}),recordVersions:{projects:{},tasks:{one:2} as Record<string,number>,settings:1}});
  assert.doesNotThrow(()=>readServerSnapshot(make()));
  for(const alter of [
    (v:ReturnType<typeof make>)=>{delete v.recordVersions.tasks.one;},
    (v:ReturnType<typeof make>)=>{v.recordVersions.tasks.one=0;},
    (v:ReturnType<typeof make>)=>{v.recordVersions.tasks.one=-1;},
    (v:ReturnType<typeof make>)=>{v.recordVersions.tasks.one=1.5;},
    (v:ReturnType<typeof make>)=>{v.recordVersions.tasks.one=Number.MAX_SAFE_INTEGER+1;},
    (v:ReturnType<typeof make>)=>{v.recordVersions.settings=0;},
    (v:ReturnType<typeof make>)=>{v.serverRevision=0;},
  ]) {const value=make();alter(value);assert.throws(()=>readServerSnapshot(value));}
  assert.throws(()=>readServerSnapshot({...make(),recordVersions:{...make().recordVersions,unknown:1}}));
  const maximum=make();maximum.recordVersions.tasks.one=Number.MAX_SAFE_INTEGER;
  assert.doesNotThrow(()=>readServerSnapshot(maximum));
  assert.doesNotThrow(()=>readServerSnapshot({serverRevision:0,workspace:toServerWorkspace(emptyWorkspace()),recordVersions:{projects:{},tasks:{},settings:0}}));
});
