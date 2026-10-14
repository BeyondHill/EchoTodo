import assert from 'node:assert/strict';
import test from 'node:test';
import { createTask, emptyWorkspace, taskProjectIssue, updateProject, upsertTask } from '../src/domain/tasks.ts';
import type { Project } from '../src/domain/model.ts';

const project: Project = {id:'finished',title:'完成的项目',description:'',status:'completed',building:'house'};

test('新增未完成任务前提示已完成项目限制，已完成任务仍可编辑', () => {
  assert.match(taskProjectIssue(project,'todo'), /恢复/);
  assert.match(taskProjectIssue(project,'doing'), /恢复/);
  assert.equal(taskProjectIssue(project,'done'), '');
  assert.equal(taskProjectIssue(undefined,'todo'), '');
  assert.equal(taskProjectIssue({...project,status:'active'},'todo'), '');
  const state = {...emptyWorkspace(),projects:[project]};
  assert.throws(() => upsertTask(state,createTask({title:'新任务',projectId:project.id})), /恢复/);
  const done = createTask({title:'完成的任务',projectId:project.id,status:'done'});
  const edited = upsertTask(upsertTask(state,done),{...done,description:'补充说明'});
  assert.equal(edited.tasks[0]?.description, '补充说明');
});

test('明确恢复项目后可保存原任务草稿，不改变其他项目', () => {
  const other: Project = {...project,id:'other'};
  const state = {...emptyWorkspace(),projects:[project,other]};
  const draft = createTask({title:'保留的草稿',description:'已填写内容',projectId:project.id});
  const restored = updateProject(state,{...project,status:'active'});
  assert.equal(taskProjectIssue(restored.projects[0],'todo'), '');
  assert.equal(upsertTask(restored,draft).tasks[0]?.description, '已填写内容');
  assert.equal(restored.projects[1]?.status, 'completed');
  assert.equal(state.projects[0]?.status, 'completed');
});
