import type { Workspace } from './model.ts';
import type { ServerSnapshot } from './serverWorkspace.ts';
export type WorkspaceSyncMode='local'|'cloud'|'migration';
export function resolveWorkspaceSyncMode(local:Workspace,remote:ServerSnapshot|null,loggedIn:boolean):WorkspaceSyncMode {
  if(!loggedIn || !remote)return 'local';
  const hasLocalData=local.projects.length>0 || local.tasks.length>0 || (local.habits?.length ?? 0)>0 || (local.rewards?.length ?? 0)>0 || local.settings.reduceMotion || local.settings.dailyEntertainmentMinutes!==90;
  if(remote.serverRevision===0 && hasLocalData)return 'migration';
  return 'cloud';
}
