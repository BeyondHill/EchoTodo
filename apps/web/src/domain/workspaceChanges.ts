import type { Habit, Project, Reward, Task, Workspace } from './model.ts';
import { readRecordVersions, toServerWorkspace } from './serverWorkspace.ts';
import type { RecordVersions, ServerWorkspace } from './serverWorkspace.ts';

export interface RecordChange<T> {id:string;expectedVersion:number;value:T|null}
export interface WorkspaceChanges {
  projects:RecordChange<Project>[];
  tasks:RecordChange<Task>[];
  habits?:RecordChange<Habit>[];
  rewards?:RecordChange<Reward>[];
  settings?:{expectedVersion:number;value:ServerWorkspace['settings']};
  expectedServerRevision?:number;
}
function writableVersion(version:number):number {
  if(!Number.isSafeInteger(version) || version<0 || version>=Number.MAX_SAFE_INTEGER)throw new Error('云端记录版本无法保存，请重新读取工作区');
  return version;
}
function differences<T extends {id:string}>(current:T[],candidate:T[],versions:Record<string,number>):RecordChange<T>[] {
  const before=new Map(current.map(value=>[value.id,value]));
  const after=new Map(candidate.map(value=>[value.id,value]));
  const changes:RecordChange<T>[]=[];
  for(const [id,value] of before) {
    const next=after.get(id) ?? null;
    if(next===null || JSON.stringify(value)!==JSON.stringify(next))changes.push({id,expectedVersion:writableVersion(versions[id]!),value:next});
  }
  for(const [id,value] of after) {
    if(!before.has(id))changes.push({id,expectedVersion:writableVersion(Object.hasOwn(versions,id)?versions[id]!:0),value});
  }
  return changes;
}
export function buildWorkspaceChanges(current:Workspace,candidate:Workspace,recordVersions:RecordVersions,expectedServerRevision?:number):WorkspaceChanges {
  if(!recordVersions)throw new Error('云端缺少记录版本，请重新读取工作区后保存');
  // Parsing creates a stable business-field shape, including legacy urgent=false normalization.
  const before=toServerWorkspace(current);const after=toServerWorkspace(candidate);
  const versions=readRecordVersions(recordVersions,before);
  const result:WorkspaceChanges={projects:differences(before.projects,after.projects,versions.projects),tasks:differences(before.tasks,after.tasks,versions.tasks)};
  const habitChanges=differences(before.habits ?? [],after.habits ?? [],versions.habits ?? {});
  if(habitChanges.length)result.habits=habitChanges;
  const rewardChanges=differences(before.rewards ?? [],after.rewards ?? [],versions.rewards ?? {});
  if(rewardChanges.length)result.rewards=rewardChanges;
  if(JSON.stringify(before.settings)!==JSON.stringify(after.settings))result.settings={expectedVersion:writableVersion(versions.settings),value:after.settings};
  if(expectedServerRevision!==undefined)result.expectedServerRevision=writableVersion(expectedServerRevision);
  return result;
}
