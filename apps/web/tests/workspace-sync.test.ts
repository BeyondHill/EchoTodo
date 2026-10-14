import assert from 'node:assert/strict';
import { test } from 'node:test';
import { emptyWorkspace } from '../src/domain/tasks.ts';
import { toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { resolveWorkspaceSyncMode } from '../src/domain/workspaceSync.ts';

test('未登录始终使用本地；登录且云端已有版本使用云端',()=>{
  const local=emptyWorkspace();const remote={serverRevision:4,workspace:toServerWorkspace(emptyWorkspace())};
  assert.equal(resolveWorkspaceSyncMode(local,remote,false),'local');
  assert.equal(resolveWorkspaceSyncMode(local,remote,true),'cloud');
});
test('首次登录发现本地项目或任务时进入迁移态，不静默覆盖',()=>{
  const local=emptyWorkspace();local.tasks.push({id:'t',title:'本地任务',description:'',nextStep:'',kind:'task',status:'todo',important:false,urgent:false,category:'work',projectId:null,parentId:null,scheduledOn:null,startOn:null,dueOn:null,reminderAt:null,completedAt:null});
  const remote={serverRevision:0,workspace:toServerWorkspace(emptyWorkspace())};
  assert.equal(resolveWorkspaceSyncMode(local,remote,true),'migration');
});
test('云端为空且本地也为空时直接进入云端，不显示迁移',()=>{
  const local=emptyWorkspace();const remote={serverRevision:0,workspace:toServerWorkspace(emptyWorkspace())};
  assert.equal(resolveWorkspaceSyncMode(local,remote,true),'cloud');
});
test('首次登录只有自定义工作区设置也需确认迁移，不静默丢失偏好',()=>{
  const local=emptyWorkspace();local.settings.dailyEntertainmentMinutes=45;
  const remote={serverRevision:0,workspace:toServerWorkspace(emptyWorkspace())};
  assert.equal(resolveWorkspaceSyncMode(local,remote,true),'migration');
});
