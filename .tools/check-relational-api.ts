// 仅用于隔离临时 API / *_test 库，不向开发账号写入数据。
import assert from 'node:assert/strict';
import { createServerClient, ApiError } from '../apps/web/src/api/serverClient.ts';
import type { Session } from '../apps/web/src/api/serverClient.ts';
import { buildWorkspaceChanges } from '../apps/web/src/domain/workspaceChanges.ts';
import { createTask, emptyWorkspace, setTaskCompletion } from '../apps/web/src/domain/tasks.ts';
import { toServerWorkspace } from '../apps/web/src/domain/serverWorkspace.ts';
import type { ServerSnapshot } from '../apps/web/src/domain/serverWorkspace.ts';
import type { Workspace } from '../apps/web/src/domain/model.ts';

const origin='http://127.0.0.1:18083';
const baseURL=origin+'/api/v1';
function client() {
  let current:Session|null=null;
  return createServerClient({baseURL,storage:{read:()=>current,write:value=>{current=value;}}});
}
function state(snapshot:ServerSnapshot):Workspace {return {...snapshot.workspace,revision:snapshot.serverRevision};}
function renamed(snapshot:ServerSnapshot,id:string,title:string):Workspace {
  const candidate=structuredClone(state(snapshot));candidate.tasks.find(task=>task.id===id)!.title=title;return candidate;
}
async function rejected(operation:Promise<unknown>,status:number) {
  await assert.rejects(operation,error=>error instanceof ApiError && error.status===status);
}
const ready=await fetch(origin+'/ready');assert.equal(ready.status,200);
const a=client(),b=client(),other=client();
const username='rel_http_'+Date.now();const password='RelationalCheck9!';
await a.register({username,password,nickname:'隔离分表联调'});
await a.login({username,password});await b.login({username,password});
const initial=await a.getWorkspace();assert.equal(initial.serverRevision,0);assert.equal(initial.recordVersions!.settings,0);
const local=emptyWorkspace();
local.projects=[{id:'http-project',title:'隔离项目',description:'',status:'active',building:'house'}];
local.tasks=[
  createTask({id:'http-alpha',title:'任务甲',projectId:'http-project',scheduledOn:'2026-10-11'}),
  createTask({id:'http-beta',title:'任务乙'}),
  createTask({id:'http-parent',title:'总任务',kind:'stage'}),
  createTask({id:'http-child',title:'子任务',parentId:'http-parent'}),
];
const imported=await a.importWorkspace(toServerWorkspace(local));assert.equal(imported.workspace.tasks.length,4);
await rejected(b.importWorkspace(toServerWorkspace(local)),409);
const baseline=await b.getWorkspace();
const aChange=buildWorkspaceChanges(state(imported),renamed(imported,'http-alpha','设备甲保存'),imported.recordVersions!);
const bChange=buildWorkspaceChanges(state(baseline),renamed(baseline,'http-beta','设备乙保存'),baseline.recordVersions!);
assert.equal(aChange.tasks.length,1);assert.equal(bChange.tasks.length,1);
await a.applyWorkspaceChanges(aChange);const independent=await b.applyWorkspaceChanges(bChange);
assert.equal(independent.workspace.tasks.find(task=>task.id==='http-alpha')!.title,'设备甲保存');
assert.equal(independent.workspace.tasks.find(task=>task.id==='http-beta')!.title,'设备乙保存');
const sameBase=await a.getWorkspace();
const first=buildWorkspaceChanges(state(sameBase),renamed(sameBase,'http-alpha','最新版本'),sameBase.recordVersions!);
const stale=buildWorkspaceChanges(state(sameBase),renamed(sameBase,'http-alpha','过期覆盖'),sameBase.recordVersions!);
stale.tasks.push({id:'http-rollback',expectedVersion:0,value:createTask({id:'http-rollback',title:'不应保存'})});
await a.applyWorkspaceChanges(first);await rejected(b.applyWorkspaceChanges(stale),409);
const notOverwritten=await b.getWorkspace();assert.equal(notOverwritten.workspace.tasks.find(task=>task.id==='http-alpha')!.title,'最新版本');assert.equal(notOverwritten.workspace.tasks.some(task=>task.id==='http-rollback'),false);
const completedCandidate=setTaskCompletion(state(notOverwritten),'http-child',true,'2026-10-11T05:00:00.000Z');
const done=await a.applyWorkspaceChanges(buildWorkspaceChanges(state(notOverwritten),completedCandidate,notOverwritten.recordVersions!));
assert.equal(done.workspace.tasks.find(task=>task.id==='http-parent')!.status,'done');
assert.equal(Date.parse(done.workspace.tasks.find(task=>task.id==='http-parent')!.completedAt!),Date.parse('2026-10-11T05:00:00Z'));
const reopenedCandidate=setTaskCompletion(state(done),'http-child',false,'2026-10-11T05:01:00.000Z');
const reopened=await a.applyWorkspaceChanges(buildWorkspaceChanges(state(done),reopenedCandidate,done.recordVersions!));
assert.equal(reopened.workspace.tasks.find(task=>task.id==='http-parent')!.status,'todo');
const toDelete=structuredClone(state(reopened));toDelete.tasks=toDelete.tasks.filter(task=>task.id!=='http-beta');
const deleted=await a.applyWorkspaceChanges(buildWorkspaceChanges(state(reopened),toDelete,reopened.recordVersions!));
assert.equal(deleted.recordVersions!.tasks['http-beta'],3);assert.equal(deleted.workspace.tasks.some(task=>task.id==='http-beta'),false);
const toRestore=structuredClone(state(deleted));toRestore.tasks.push(reopened.workspace.tasks.find(task=>task.id==='http-beta')!);
const restore=buildWorkspaceChanges(state(deleted),toRestore,deleted.recordVersions!);assert.equal(restore.tasks[0]!.expectedVersion,3);
const restored=await a.applyWorkspaceChanges(restore);assert.equal(restored.recordVersions!.tasks['http-beta'],4);
const otherUsername=username+'_b';await other.register({username:otherUsername,password,nickname:'隔离账号'});await other.login({username:otherUsername,password});
const otherWorkspace=await other.getWorkspace();assert.equal(otherWorkspace.workspace.tasks.length,0);
const foreign=createTask({id:'foreign-task',title:'非法跨账号关联',projectId:'http-project'});
await rejected(other.applyWorkspaceChanges({projects:[],tasks:[{id:foreign.id,expectedVersion:0,value:foreign}]}),422);
assert.equal((await other.getWorkspace()).serverRevision,0);
const legacy=await fetch(baseURL+'/workspace',{method:'PUT',headers:{Authorization:'Bearer '+a.session()!.tokens.accessToken,'Content-Type':'application/json'},body:JSON.stringify({expectedServerRevision:restored.serverRevision,workspace:restored.workspace})});assert.equal(legacy.status,410);
assert.equal((await fetch(baseURL+'/workspace')).status,401);
await a.logout();await b.logout();await other.logout();
console.log('真实 Web 客户端 / MySQL API 联调通过：注册登录、首次导入、只提交单条变化、不同任务分别成功、同任务409整批回滚、父子完成及撤回、软删除恢复、账号隔离、旧接口410。');
