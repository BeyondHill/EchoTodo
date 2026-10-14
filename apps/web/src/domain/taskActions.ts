import type { Workspace } from './model.ts';
import { upsertTask } from './tasks.ts';
import type { TaskQuadrant } from './views.ts';

export function moveTaskToQuadrant(state:Workspace,id:string,quadrant:TaskQuadrant):Workspace {
  const priorities:Record<TaskQuadrant,{important:boolean;urgent:boolean}>={
    do:{important:true,urgent:true},plan:{important:true,urgent:false},
    handle:{important:false,urgent:true},defer:{important:false,urgent:false},
  };
  if(!Object.hasOwn(priorities,quadrant))throw new Error('目标象限无效');
  const task=state.tasks.find(task=>task.id===id);
  if(!task)throw new Error('任务不存在');
  const flags=priorities[quadrant];
  if(task.important===flags.important && (task.urgent ?? false)===flags.urgent)return state;
  return {...state,tasks:state.tasks.map(task=>task.id===id?{...task,...flags}:task)};
}

function actionableTask(state:Workspace,id:string) {
  const task=state.tasks.find(t=>t.id===id);
  if(!task)throw new Error('任务不存在');
  if(task.status==='done')throw new Error('已完成任务请先撤回完成，再调整安排或开始');
  if(state.tasks.some(t=>t.parentId===id))throw new Error('请通过子任务更新总任务的安排与执行状态');
  return task;
}

export function scheduleTask(state:Workspace,id:string,scheduledOn:string):Workspace {
  return upsertTask(state,{...actionableTask(state,id),scheduledOn});
}

export function setTaskActivity(state:Workspace,id:string,status:'todo'|'doing'):Workspace {
  return upsertTask(state,{...actionableTask(state,id),status});
}
