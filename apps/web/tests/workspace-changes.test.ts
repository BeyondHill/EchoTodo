import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createTask, emptyWorkspace } from '../src/domain/tasks.ts';
import { buildWorkspaceChanges } from '../src/domain/workspaceChanges.ts';
import type { Task, Project } from '../src/domain/model.ts';

test('仅提交修改记录，普通写入不携带聚合版本',()=>{
  const current={...emptyWorkspace(),tasks:[createTask({id:'a',title:'原任务'}),createTask({id:'b',title:'其他任务'})]};
  const candidate=structuredClone(current);candidate.tasks[0]!.title='新标题';
  const result=buildWorkspaceChanges(current,candidate,{projects:{},tasks:{a:2,b:8},settings:1});
  assert.deepEqual(result.projects,[]);assert.equal(result.tasks.length,1);
  assert.equal(result.tasks[0]!.id,'a');assert.equal(result.tasks[0]!.expectedVersion,2);
  assert.equal(result.tasks[0]!.value?.title,'新标题');
  assert.equal('settings' in result,false);assert.equal('expectedServerRevision' in result,false);
});

test('新增、删除、恢复使用各自版本且设置独立保存',()=>{
  const current={...emptyWorkspace(),tasks:[createTask({id:'deleted',title:'删除'})]};
  const candidate={...emptyWorkspace(),tasks:[createTask({id:'new',title:'新增'}),createTask({id:'restored',title:'恢复'})]};
  candidate.settings.reduceMotion=true;
  const changes=buildWorkspaceChanges(current,candidate,{projects:{},tasks:{deleted:2,restored:7},settings:3},9);
  assert.deepEqual(changes.tasks.map(c=>({id:c.id,expectedVersion:c.expectedVersion,deleted:c.value===null})),[
    {id:'deleted',expectedVersion:2,deleted:true},{id:'new',expectedVersion:0,deleted:false},{id:'restored',expectedVersion:7,deleted:false},
  ]);
  assert.deepEqual(changes.settings,{expectedVersion:3,value:{reduceMotion:true,dailyEntertainmentMinutes:90}});
  assert.equal(changes.expectedServerRevision,9);
});

test('重排列表和旧 urgent 缺省不产生保存差异',()=>{
  const current={...emptyWorkspace(),tasks:[createTask({id:'a',title:'A'}),createTask({id:'b',title:'B'})]};
  delete current.tasks[0]!.urgent;
  const candidate=structuredClone(current);candidate.tasks.reverse();candidate.tasks[1]!.urgent=false;
  assert.deepEqual(buildWorkspaceChanges(current,candidate,{projects:{},tasks:{a:1,b:1},settings:1}),{projects:[],tasks:[]});
});

test('版本缺失不猜测已有记录版本，特殊 ID 不读取原型链',()=>{
  const current={...emptyWorkspace(),tasks:[createTask({id:'a',title:'A'})]};
  const candidate=structuredClone(current);candidate.tasks[0]!.title='修改';
  assert.throws(()=>buildWorkspaceChanges(current,candidate,{projects:{},tasks:{},settings:1}),/版本|数据无效/);
  assert.throws(()=>buildWorkspaceChanges(current,candidate,undefined as never),/版本|数据无效/);
  const special={...emptyWorkspace(),tasks:[createTask({id:'__proto__',title:'特殊 ID'})]};
  const changes=buildWorkspaceChanges(emptyWorkspace(),special,{projects:{},tasks:{},settings:0});
  assert.equal(changes.tasks[0]!.expectedVersion,0);
  const edited=structuredClone(special);edited.tasks[0]!.title='修改';
  assert.equal(buildWorkspaceChanges(special,edited,{projects:{},tasks:JSON.parse('{"__proto__":4}'),settings:1}).tasks[0]!.expectedVersion,4);
});

test('各任务业务字段的修改会提交，ID 区分大小写',()=>{
  const project:Project={id:'p',title:'项目',description:'',status:'active',building:'house'};
  const stage=createTask({id:'stage',title:'总任务',kind:'stage',status:'doing'});
  const current={...emptyWorkspace(),projects:[project],tasks:[createTask({id:'a',title:'任务'}),createTask({id:'A',title:'另一任务'}),stage]};
  const edits:Partial<Task>[]=[
    {title:'修改'},{description:'说明'},{nextStep:'下一步'},{kind:'stage'},{status:'doing'},{important:true},{urgent:true},
    {category:'study'},{projectId:'p'},{parentId:'stage',status:'doing'},
    {scheduledOn:'2026-10-11'},{startOn:'2026-10-11'},{dueOn:'2026-10-12'},
    {reminderAt:'2026-10-11T00:00:00Z'},{status:'done',completedAt:'2026-10-11T00:00:00Z'},
  ];
  for(const edit of edits) {
    const candidate=structuredClone(current);Object.assign(candidate.tasks[0]!,edit);
    const changes=buildWorkspaceChanges(current,candidate,{projects:{p:2},tasks:{a:3,A:8,stage:1},settings:1});
    assert.equal(changes.tasks[0]?.id,'a');assert.equal(changes.tasks[0]?.expectedVersion,3);
    assert.equal(changes.tasks.some(change=>change.id==='A'),false);
  }
});

test('项目变更、新增、删除和恢复只提交涉及项目且忽略排序',()=>{
  const p:Project={id:'p',title:'项目',description:'',status:'active',building:'house'};
  const q:Project={...p,id:'q',title:'待删除'};
  const current={...emptyWorkspace(),projects:[p,q]};
  const candidate={...emptyWorkspace(),projects:[{...p,title:'新项目标题'},{...p,id:'new'},{...p,id:'restored'}]};
  const versions={projects:{p:2,q:3,restored:7},tasks:{},settings:1};
  const changes=buildWorkspaceChanges(current,candidate,versions);
  assert.deepEqual(changes.projects.map(c=>({id:c.id,version:c.expectedVersion,deleted:c.value===null})),[
    {id:'p',version:2,deleted:false},{id:'q',version:3,deleted:true},{id:'new',version:0,deleted:false},{id:'restored',version:7,deleted:false},
  ]);
  assert.deepEqual(changes.tasks,[]);
  assert.deepEqual(buildWorkspaceChanges(current,{...current,projects:[q,p]},versions),{projects:[],tasks:[]});
});

test('记录版本或整体恢复版本已达安全整数上限时拒绝递增保存',()=>{
  const current={...emptyWorkspace(),tasks:[createTask({id:'a',title:'任务'})]};
  const candidate=structuredClone(current);candidate.tasks[0]!.title='修改';
  assert.throws(()=>buildWorkspaceChanges(current,candidate,{projects:{},tasks:{a:Number.MAX_SAFE_INTEGER},settings:1}),/版本/);
  assert.throws(()=>buildWorkspaceChanges(current,candidate,{projects:{},tasks:{a:1},settings:1},Number.MAX_SAFE_INTEGER),/版本/);
});
