import assert from 'node:assert/strict';
import test from 'node:test';
import { emptyWorkspace, createTask, upsertTask, setTaskCompletion } from '../src/domain/tasks.ts';
import { buildIslandScene, islandSummary, isoPoint } from '../src/island/scene.ts';

test('建筑依真实阶段生长，普通任务不会冒充阶段竣工，撤回会恢复施工', () => {
  let state=emptyWorkspace();
  state.projects.push({id:'house',title:'作品集',description:'',status:'active',building:'house'});
  const task=createTask({title:'临时待办',projectId:'house',status:'done'});
  state=upsertTask(state,task);
  assert.equal(buildIslandScene(state).buildings[0]!.construction,0);
  assert.equal(buildIslandScene(state).buildings[0]!.hasStages,false);
  const stage=createTask({title:'初稿',kind:'stage',projectId:'house'});
  state=upsertTask(state,stage);
  const children=Array.from({length:4},(_,i)=>createTask({title:`步骤${i}`,parentId:stage.id,projectId:'house'}));
  for(const child of children) state=upsertTask(state,child);
  for(let i=0;i<3;i++) state=setTaskCompletion(state,children[i]!.id,true,'2026-10-08T10:00:00Z');
  assert.equal(buildIslandScene(state).buildings[0]!.construction,2);
  assert.equal(buildIslandScene(state).buildings[0]!.progress,.75);
  state=setTaskCompletion(state,children[3]!.id,true,'2026-10-08T10:00:00Z');
  assert.equal(buildIslandScene(state).buildings[0]!.construction,3);
  assert.equal(buildIslandScene(state).buildings[0]!.status,'active');
  state=setTaskCompletion(state,children[3]!.id,false,'2026-10-08T10:00:00Z');
  assert.equal(buildIslandScene(state).buildings[0]!.construction,2);
});

test('暂歇不衰退，归档不占场景，项目分页不会丢失入口', () => {
  const state=emptyWorkspace();
  for(let i=0;i<8;i++) state.projects.push({id:`p${i}`,title:`项目${i}`,description:'',status:i===7?'archived':'paused',building:'garden'});
  const scene=buildIslandScene(state,2);
  assert.equal(scene.pageCount,3);
  assert.deepEqual(scene.buildings.map(b=>b.projectId),['p6']);
  assert.equal(scene.buildings[0]!.status,'paused');
  assert.deepEqual(buildIslandScene(state,999).buildings.map(b=>b.projectId),['p6']);
});

test('等距位置有稳定的前后深度和左右方向', () => {
  assert.deepEqual(isoPoint(0,0),{x:380,y:160});
  assert.deepEqual(isoPoint(1,0),{x:398,y:169});
  assert.deepEqual(isoPoint(0,1),{x:362,y:169});
});

test('任务页的小岛摘要统计全部分片且不计归档项目或普通任务', () => {
  const state=emptyWorkspace();
  assert.deepEqual(islandSummary(state),{projects:0,completedStages:0,totalStages:0});
  for(let i=0;i<5;i++) {
    state.projects.push({id:`summary${i}`,title:`项目${i}`,description:'',status:i===4?'archived':'active',building:'house'});
    state.tasks.push(createTask({title:'阶段',kind:'stage',projectId:`summary${i}`,status:'done'}));
  }
  state.tasks.push(createTask({title:'独立任务',status:'done'}));
  assert.deepEqual(islandSummary(state),{projects:4,completedStages:4,totalStages:4});
});
