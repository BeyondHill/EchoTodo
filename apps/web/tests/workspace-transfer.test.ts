import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createWorkspaceTransfer } from '../src/domain/workspaceTransfer.ts';
import { emptyWorkspace } from '../src/domain/tasks.ts';
import { toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import type { ServerSnapshot } from '../src/domain/serverWorkspace.ts';
import type { Session } from '../src/api/serverClient.ts';
function fixture() {
  let local=emptyWorkspace();let remote:ServerSnapshot={serverRevision:5,workspace:toServerWorkspace(emptyWorkspace())};
  let session:Session|null={id:'session-a',user:{id:'1',username:'alice',nickname:''},tokens:{} as Session['tokens']};
  const actions:string[]=[];
  const options={session:()=>session,local:()=>local,getRemote:async()=>{actions.push('GET');return remote;},saveRemote:async(_workspace:unknown,revision:number)=>{assert.equal(revision,5);actions.push('PUT');return {...remote,serverRevision:6};},backupRemote:async()=>{actions.push('backup');},replaceLocal:async(_workspace:unknown,revision:number)=>{assert.equal(revision,0);actions.push('replace');}};
  return {options,actions,setLocalRevision:()=>{local={...local,revision:1};},setSession:()=>{session={...session!,id:'session-b',user:{id:'2',username:'bob',nickname:''}};}};
}
test('预览只读远端，确认上传前备份，使用展示给用户的远端版本',async()=>{
  const f=fixture();const transfer=createWorkspaceTransfer(f.options);
  const ticket=await transfer.prepare('upload');assert.deepEqual(f.actions,['GET']);
  assert.equal(ticket.username,'alice');await transfer.confirm(ticket);
  assert.deepEqual(f.actions,['GET','backup','PUT']);
});
test('下载确认才替换本地；下载快照不携带远端版本作为本地版本',async()=>{
  const f=fixture();const transfer=createWorkspaceTransfer(f.options);
  const ticket=await transfer.prepare('download');assert.deepEqual(f.actions,['GET']);
  await transfer.confirm(ticket);assert.deepEqual(f.actions,['GET','replace']);
});
test('确认前本地更新或账号切换都停止同步',async()=>{
  for(const change of ['local','session']) {
    const f=fixture();const transfer=createWorkspaceTransfer(f.options);const ticket=await transfer.prepare('upload');
    if(change==='local')f.setLocalRevision();else f.setSession();
    await assert.rejects(transfer.confirm(ticket));assert.deepEqual(f.actions,['GET']);
  }
});
test('备份失败不上传，409 不重试或替换本地',async()=>{
  const f=fixture();f.options.backupRemote=async()=>{throw new Error('存储已满');};
  const transfer=createWorkspaceTransfer(f.options);const ticket=await transfer.prepare('upload');
  await assert.rejects(transfer.confirm(ticket),/存储已满/);assert.deepEqual(f.actions,['GET']);
  const g=fixture();g.options.saveRemote=async()=>{g.actions.push('PUT');throw new Error('409');};
  const conflict=createWorkspaceTransfer(g.options);const pending=await conflict.prepare('upload');
  await assert.rejects(conflict.confirm(pending),/409/);assert.deepEqual(g.actions,['GET','backup','PUT']);
});
test('备份等待期间切换账号，绝不向新账号上传旧票据',async()=>{
  const f=fixture();f.options.backupRemote=async()=>{f.actions.push('backup');f.setSession();};
  const transfer=createWorkspaceTransfer(f.options);const ticket=await transfer.prepare('upload');
  await assert.rejects(transfer.confirm(ticket));assert.deepEqual(f.actions,['GET','backup']);
});
