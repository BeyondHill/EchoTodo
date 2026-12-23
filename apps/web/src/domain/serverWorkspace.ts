import type { Workspace, Task, Project, Habit, Reward } from './model.ts';
export type ServerWorkspace = Omit<Workspace,'revision'>;
export interface RecordVersions {projects:Record<string,number>;tasks:Record<string,number>;habits?:Record<string,number>;rewards?:Record<string,number>;settings:number}
// Older exported backups have no record versions and remain readable, but cannot authorize writes.
export interface ServerSnapshot { serverRevision:number; workspace:ServerWorkspace;recordVersions?:RecordVersions }

function invalid(field:string):never {throw new Error(`工作区数据无效：${field}；没有替换现有数据`);}
function object(value:unknown,fields:string[],path:string):Record<string,unknown> {
  if(!value || typeof value!=='object' || Array.isArray(value))invalid(path);
  const result=value as Record<string,unknown>;
  if(Object.keys(result).some(key=>!fields.includes(key)))invalid(path);
  return result;
}
function text(value:unknown,max:number,path:string,required=false):string {
  if(typeof value!=='string' || [...value].length>max || (required && !value.trim()))invalid(path);
  return value;
}
function choice(value:unknown,allowed:string[],path:string):string {
  if(typeof value!=='string' || !allowed.includes(value))invalid(path);
  return value;
}
function flag(value:unknown,path:string):boolean {if(typeof value!=='boolean')invalid(path);return value;}
function nullable(value:unknown,path:string):string|null {return value===null || value===undefined?null:text(value,128,path,true);}
function validDay(value:string):boolean {
  return /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value) && !value.startsWith('0000') && Number.isFinite(Date.parse(value)) && new Date(value).toISOString().slice(0,10)===value;
}
function day(value:unknown,path:string):string|null {
  const result=nullable(value,path);if(result!==null && !validDay(result))invalid(path);return result;
}
function instant(value:unknown,path:string):string|null {
  const result=nullable(value,path);
  if(result!==null && (!validDay(result.slice(0,10)) || !/^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d+)?(Z|[+-]([01]\d|2[0-3]):[0-5]\d)$/.test(result) || !Number.isFinite(Date.parse(result))))invalid(path);
  return result;
}
export function readServerWorkspace(value:unknown):ServerWorkspace {
  const raw=object(value,['schemaVersion','projects','tasks','habits','rewards','settings'],'workspace');
  if(raw.schemaVersion!==1)invalid('schemaVersion');
  if(!Array.isArray(raw.projects) || raw.projects.length>1000)invalid('projects');
  if(!Array.isArray(raw.tasks) || raw.tasks.length>5000)invalid('tasks');
  if(raw.habits!==undefined && (!Array.isArray(raw.habits) || raw.habits.length>200))invalid('habits');
  if(raw.rewards!==undefined && (!Array.isArray(raw.rewards) || raw.rewards.length>200))invalid('rewards');
  const settings=object(raw.settings,['reduceMotion','dailyEntertainmentMinutes'],'settings');
  if(!Number.isInteger(settings.dailyEntertainmentMinutes) || Number(settings.dailyEntertainmentMinutes)<0 || Number(settings.dailyEntertainmentMinutes)>720)invalid('settings.dailyEntertainmentMinutes');
  const projects=raw.projects.map((value,index):Project=>{
    const path=`projects[${index}]`;
    const p=object(value,['id','title','description','status','building','color','startOn','dueOn','notes'],path);
    const color=(p.color===undefined || p.color===null || p.color==='')?'ocean':choice(p.color,['ocean','amber','terracotta','sage','lavender'],`${path}.color`) as Project['color'];
    const startOn=day(p.startOn,`${path}.startOn`);
    const dueOn=day(p.dueOn,`${path}.dueOn`);
    if(startOn && dueOn && startOn>dueOn)invalid(`${path}.dueOn`);
    const notes=(p.notes===undefined || p.notes===null)?'':text(p.notes,10000,`${path}.notes`);
    return {id:text(p.id,128,`${path}.id`,true),title:text(p.title,200,`${path}.title`,true),description:text(p.description,10000,`${path}.description`),status:choice(p.status,['active','paused','completed','archived'],`${path}.status`) as Project['status'],building:choice(p.building,['house','lighthouse','garden'],`${path}.building`) as Project['building'],color,startOn,dueOn,notes};
  });
  const tasks=raw.tasks.map((value,index):Task=>{
    const path=`tasks[${index}]`;
    const t=object(value,['id','title','description','nextStep','kind','status','important','urgent','category','projectId','parentId','scheduledOn','startOn','dueOn','reminderAt','completedAt'],path);
    return {id:text(t.id,128,`${path}.id`,true),title:text(t.title,200,`${path}.title`,true),description:text(t.description,10000,`${path}.description`),nextStep:text(t.nextStep,1000,`${path}.nextStep`),kind:choice(t.kind,['task','stage'],`${path}.kind`) as Task['kind'],status:choice(t.status,['todo','doing','done'],`${path}.status`) as Task['status'],important:flag(t.important,`${path}.important`),urgent:flag(t.urgent,`${path}.urgent`),category:choice(t.category,['work','study','life','entertainment'],`${path}.category`) as Task['category'],projectId:nullable(t.projectId,`${path}.projectId`),parentId:nullable(t.parentId,`${path}.parentId`),scheduledOn:day(t.scheduledOn,`${path}.scheduledOn`),startOn:day(t.startOn,`${path}.startOn`),dueOn:day(t.dueOn,`${path}.dueOn`),reminderAt:instant(t.reminderAt,`${path}.reminderAt`),completedAt:instant(t.completedAt,`${path}.completedAt`)};
  });
  const habits=(raw.habits ?? []).map((value,index):Habit=>{
    const path=`habits[${index}]`;
    const h=object(value,['id','title','note','color','frequency','weeklyTarget','status','checkins'],path);
    if(!Number.isInteger(h.weeklyTarget) || Number(h.weeklyTarget)<1 || Number(h.weeklyTarget)>7)invalid(`${path}.weeklyTarget`);
    if(!Array.isArray(h.checkins) || h.checkins.length>4000)invalid(`${path}.checkins`);
    const seen=new Set<string>();
    const checkins=h.checkins.map((entry,cIdx)=>{
      if(typeof entry!=='string' || !validDay(entry) || seen.has(entry))invalid(`${path}.checkins[${cIdx}]`);
      seen.add(entry);
      return entry;
    }).sort();
    return {
      id:text(h.id,128,`${path}.id`,true),
      title:text(h.title,100,`${path}.title`,true),
      note:text(h.note,500,`${path}.note`),
      color:choice(h.color,['ocean','amber','terracotta','sage','lavender'],`${path}.color`) as Habit['color'],
      frequency:choice(h.frequency,['daily','weekdays','weekly'],`${path}.frequency`) as Habit['frequency'],
      weeklyTarget:h.weeklyTarget as number,
      status:choice(h.status,['active','paused','archived'],`${path}.status`) as Habit['status'],
      checkins,
    };
  });
  const rewards=(raw.rewards ?? []).map((value,index):Reward=>{
    const path=`rewards[${index}]`;
    const r=object(value,['id','title','note','targetKind','targetId','targetTitle','targetDays','status','redeemedOn'],path);
    const targetKind=choice(r.targetKind,['habit','project'],`${path}.targetKind`) as Reward['targetKind'];
    const status=choice(r.status,['active','redeemed'],`${path}.status`) as Reward['status'];
    const targetId=nullable(r.targetId,`${path}.targetId`);
    const redeemedOn=day(r.redeemedOn,`${path}.redeemedOn`);
    let targetDays:number|null=null;
    if(r.targetDays!==null && r.targetDays!==undefined) {
      if(!Number.isInteger(r.targetDays) || Number(r.targetDays)<1 || Number(r.targetDays)>3650)invalid(`${path}.targetDays`);
      targetDays=r.targetDays as number;
    }
    if(targetKind==='habit' && targetDays===null)invalid(`${path}.targetDays`);
    if(targetKind==='project' && targetDays!==null)invalid(`${path}.targetDays`);
    if(status==='active' && (targetId===null || redeemedOn!==null))invalid(`${path}.status`);
    if(status==='redeemed' && redeemedOn===null)invalid(`${path}.redeemedOn`);
    return {
      id:text(r.id,128,`${path}.id`,true),
      title:text(r.title,100,`${path}.title`,true),
      note:text(r.note,500,`${path}.note`),
      targetKind,
      targetId,
      targetTitle:text(r.targetTitle,200,`${path}.targetTitle`),
      targetDays,
      status,
      redeemedOn,
    };
  });
  const projectMap=new Map(projects.map(p=>[p.id,p]));const taskMap=new Map(tasks.map(t=>[t.id,t]));const habitMap=new Map(habits.map(h=>[h.id,h]));const rewardMap=new Map(rewards.map(r=>[r.id,r]));
  if(projectMap.size!==projects.length || taskMap.size!==tasks.length || habitMap.size!==habits.length || rewardMap.size!==rewards.length)invalid('重复 ID');
  for(const reward of rewards) {
    if(reward.status==='active') {
      if(reward.targetKind==='habit' && (!reward.targetId || !habitMap.has(reward.targetId)))invalid(`${reward.id}.targetId`);
      if(reward.targetKind==='project' && (!reward.targetId || !projectMap.has(reward.targetId)))invalid(`${reward.id}.targetId`);
    }
  }
  const children=new Map<string,Task[]>();
  for(const task of tasks) {
    if(task.startOn && task.dueOn && task.startOn>task.dueOn)invalid(`${task.id}.dueOn`);
    if((task.status==='done')!==(task.completedAt!==null))invalid(`${task.id}.completedAt`);
    if(task.projectId!==null) {
      const project=projectMap.get(task.projectId);
      if(!project || (project.status==='completed' && task.status!=='done'))invalid(`${task.id}.projectId`);
    }
    if(task.parentId!==null) {
      const parent=taskMap.get(task.parentId);
      if(!parent || parent.id===task.id || parent.kind!=='stage' || parent.parentId!==null || task.kind!=='task' || parent.projectId!==task.projectId)invalid(`${task.id}.parentId`);
      children.set(parent.id,[...(children.get(parent.id) ?? []),task]);
    }
  }
  for(const [id,items] of children) {
    const expected=items.every(t=>t.status==='done')?'done':items.some(t=>t.status!=='todo')?'doing':'todo';
    if(taskMap.get(id)!.status!==expected)invalid(`${id}.status`);
  }
  return {schemaVersion:1,projects,tasks,habits,rewards,settings:{reduceMotion:flag(settings.reduceMotion,'settings.reduceMotion'),dailyEntertainmentMinutes:settings.dailyEntertainmentMinutes as number}};
}
export function toServerWorkspace(state:Workspace):ServerWorkspace {
  return readServerWorkspace({schemaVersion:state.schemaVersion,projects:state.projects.map(project=>({...project,color:project.color ?? 'ocean',startOn:project.startOn ?? null,dueOn:project.dueOn ?? null,notes:project.notes ?? ''})),tasks:state.tasks.map(task=>({...task,urgent:task.urgent ?? false})),habits:state.habits ?? [],rewards:state.rewards ?? [],settings:state.settings});
}
export function readServerSnapshot(value:unknown):ServerSnapshot {
  const raw=object(value,['serverRevision','workspace','recordVersions'],'snapshot');
  if(!Number.isSafeInteger(raw.serverRevision) || Number(raw.serverRevision)<0)invalid('serverRevision');
  const serverRevision=raw.serverRevision as number;
  const workspace=readServerWorkspace(raw.workspace);
  return {serverRevision,workspace,...(Object.hasOwn(raw,'recordVersions')?{recordVersions:readRecordVersions(raw.recordVersions,workspace,serverRevision)}:{})};
}
export function readRecordVersions(value:unknown,workspace:ServerWorkspace,serverRevision?:number):RecordVersions {
  const raw=object(value,['projects','tasks','habits','rewards','settings'],'recordVersions');
  function versions(value:unknown,records:{id:string}[],path:string):Record<string,number> {
    if(!value || typeof value!=='object' || Array.isArray(value))invalid(path);
    const entries=Object.entries(value);
    for(const [id,version] of entries) {
      text(id,128,`${path}.id`,true);
      if(!Number.isSafeInteger(version) || Number(version)<=0)invalid(`${path}.${id}`);
    }
    const result=Object.fromEntries(entries) as Record<string,number>;
    if(records.some(record=>!Object.hasOwn(result,record.id)))invalid(`${path} 缺少记录版本`);
    return result;
  }
  const projects=versions(raw.projects,workspace.projects,'recordVersions.projects');
  const tasks=versions(raw.tasks,workspace.tasks,'recordVersions.tasks');
  const workspaceHabits=workspace.habits ?? [];
  const habits=raw.habits!==undefined ? versions(raw.habits,workspaceHabits,'recordVersions.habits') : (workspaceHabits.length ? invalid('recordVersions.habits 缺少记录版本') : {});
  const workspaceRewards=workspace.rewards ?? [];
  const rewards=raw.rewards!==undefined ? versions(raw.rewards,workspaceRewards,'recordVersions.rewards') : (workspaceRewards.length ? invalid('recordVersions.rewards 缺少记录版本') : {});
  if(!Number.isSafeInteger(raw.settings) || Number(raw.settings)<0)invalid('recordVersions.settings');
  if(serverRevision===0 && (workspace.projects.length || workspace.tasks.length || workspaceHabits.length || workspaceRewards.length || Object.keys(projects).length || Object.keys(tasks).length || Object.keys(habits).length || Object.keys(rewards).length || raw.settings!==0))invalid('recordVersions 未初始化版本');
  if(serverRevision!==undefined && serverRevision>0 && raw.settings===0)invalid('recordVersions.settings');
  return {projects,tasks,...(raw.habits!==undefined?{habits}:{}),...(raw.rewards!==undefined?{rewards}:{}),settings:raw.settings as number};
}
