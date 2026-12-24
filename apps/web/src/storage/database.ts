import type { Workspace } from '../domain/model.ts';
import { emptyWorkspace } from '../domain/tasks.ts';
import { readFocusSnapshot } from '../domain/pomodoro.ts';
import type { FocusState } from '../domain/pomodoro.ts';
import { readServerSnapshot } from '../domain/serverWorkspace.ts';
import type { ServerSnapshot } from '../domain/serverWorkspace.ts';

function openDatabase(): Promise<IDBDatabase> {
  return new Promise((resolve,reject) => {
    if (!globalThis.indexedDB) { reject(new Error('浏览器不支持本地数据库，请使用普通模式的现代浏览器')); return; }
    const request = indexedDB.open('echotodo',1);
    let blocked = false;
    request.onupgradeneeded = () => request.result.createObjectStore('workspace');
    request.onblocked = () => { blocked = true; reject(new Error('数据库升级受阻，请关闭其他回响标签页后重试')); };
    request.onerror = () => reject(new Error('无法打开本地数据库，请检查浏览器存储权限'));
    request.onsuccess = () => {
      if (blocked) { request.result.close(); return; }
      request.result.onversionchange = () => request.result.close();
      resolve(request.result);
    };
  });
}
function readSnapshot(value: unknown): Workspace {
  if (value === undefined) return emptyWorkspace();
  const state = value as Workspace;
  if (state?.schemaVersion !== 1 || !Number.isSafeInteger(state.revision) || state.revision < 0 || !Array.isArray(state.tasks) || !Array.isArray(state.projects) || typeof state.settings?.reduceMotion !== 'boolean') throw new Error('本地数据格式无法读取；未覆盖原数据，请保留当前浏览器数据');
  const categories = new Set(['work','study','life','entertainment']);
  const budget = state.settings.dailyEntertainmentMinutes;
  return {
    ...state,
    tasks:state.tasks.map(task=>({...task,category:categories.has(task.category)?task.category:'work'})),
    habits:Array.isArray(state.habits)?state.habits:[],
    rewards:Array.isArray(state.rewards)?state.rewards:[],
    settings:{...state.settings,dailyEntertainmentMinutes:Number.isInteger(budget) && budget>=0 && budget<=720 ? budget : 90},
  };
}
export async function loadWorkspace(): Promise<Workspace> {
  const db = await openDatabase();
  return new Promise((resolve,reject) => {
    const transaction = db.transaction('workspace','readonly');
    const request = transaction.objectStore('workspace').get('current');
    transaction.oncomplete = () => {
      db.close();
      try { resolve(readSnapshot(request.result)); } catch(error) { reject(error); }
    };
    transaction.onabort = transaction.onerror = () => { db.close(); reject(new Error('读取本地数据失败，请重试')); };
  });
}
export async function saveWorkspace(next: Workspace, expectedRevision: number, backup=false): Promise<Workspace> {
  const db = await openDatabase();
  return new Promise((resolve,reject) => {
    const transaction = db.transaction('workspace','readwrite');
    const store = transaction.objectStore('workspace');
    const request = store.get('current');
    let reason: unknown;
    let saved: Workspace;
    request.onsuccess = () => {
      try {
        const current = readSnapshot(request.result);
        if (current.revision !== expectedRevision) throw new Error('其他页面已更新，请刷新数据后重试；你的表单草稿仍保留');
        if(backup)store.put(current,'last-workspace-backup');
        saved = {...next,revision:current.revision+1};
        store.put(saved,'current');
      } catch(error) { reason = error; transaction.abort(); }
    };
    transaction.oncomplete = () => { db.close(); resolve(saved); };
    transaction.onabort = transaction.onerror = () => { db.close(); reject(reason ?? new Error('本地保存失败，修改尚未保存；请检查存储空间后重试')); };
  });
}

export async function backupCurrentWorkspace(expectedRevision?:number): Promise<void> {
  const db = await openDatabase();
  return new Promise((resolve,reject)=>{
    const tx=db.transaction('workspace','readwrite');
    const store=tx.objectStore('workspace');const request=store.get('current');
    let reason:unknown;
    request.onsuccess=()=>{
      try {
        const current=readSnapshot(request.result);
        if(expectedRevision!==undefined && current.revision!==expectedRevision)throw new Error('其他页面已更新本机记录，请刷新并重新确认迁移；没有上传旧数据');
        store.put(current,'last-workspace-backup');
      } catch(e) {reason=e;tx.abort();}
    };
    tx.oncomplete=()=>{db.close();resolve();};
    tx.onabort=tx.onerror=()=>{db.close();reject(reason ?? new Error('无法创建本地备份，云端切换已停止；请检查浏览器存储空间'));};
  });
}

// Backup and replacement commit in one transaction, so a failed write keeps both unchanged.
export async function loadWorkspaceBackup():Promise<Workspace|null> {
  const value=await readBackup('last-workspace-backup');return value===undefined?null:readSnapshot(value);
}
function readBackup(key:string):Promise<unknown> {
  return openDatabase().then(db=>new Promise((resolve,reject)=>{
    const tx=db.transaction('workspace','readonly');const request=tx.objectStore('workspace').get(key);
    tx.oncomplete=()=>{db.close();resolve(request.result);};
    tx.onabort=tx.onerror=()=>{db.close();reject(new Error('读取同步备份失败，请重试'));};
  }));
}
export async function saveCloudBackup(userId:string,snapshot:ServerSnapshot):Promise<void> {
  const backup=readServerSnapshot(snapshot);const db=await openDatabase();
  return new Promise((resolve,reject)=>{
    const tx=db.transaction('workspace','readwrite');tx.objectStore('workspace').put(backup,`cloud-backup:${userId}`);
    tx.oncomplete=()=>{db.close();resolve();};
    tx.onabort=tx.onerror=()=>{db.close();reject(new Error('无法保存云端旧数据备份，上传已停止；请检查浏览器存储空间'));};
  });
}
export async function loadCloudBackup(userId:string):Promise<ServerSnapshot|null> {
  const value=await readBackup(`cloud-backup:${userId}`);return value===undefined?null:readServerSnapshot(value);
}

// A separate key keeps timer transitions from conflicting with edits to tasks,
// and scopes logged-in accounts away from guest or other users on the same browser.
function focusStorageKey(scope?:string):string {
  return scope ? `pomodoro:${scope}` : 'pomodoro';
}
export async function loadFocusState(scope?:string):Promise<FocusState> {
  const key=focusStorageKey(scope);
  const db=await openDatabase();
  return new Promise((resolve,reject)=>{
    const transaction=db.transaction('workspace','readonly');
    const request=transaction.objectStore('workspace').get(key);
    transaction.oncomplete=()=>{db.close();try{resolve(readFocusSnapshot(request.result));}catch(error){reject(error);}};
    transaction.onabort=transaction.onerror=()=>{db.close();reject(new Error('读取番茄钟失败，请重试'));};
  });
}
export async function saveFocusState(next:FocusState,expectedRevision:number,scope?:string):Promise<FocusState> {
  const key=focusStorageKey(scope);
  const db=await openDatabase();
  return new Promise((resolve,reject)=>{
    const transaction=db.transaction('workspace','readwrite');
    const store=transaction.objectStore('workspace');
    const request=store.get(key);
    let reason:unknown;
    let saved:FocusState;
    request.onsuccess=()=>{
      try{
        const current=readFocusSnapshot(request.result);
        if(current.revision!==expectedRevision)throw new Error('其他标签页已更新番茄钟，请重新读取后重试');
        saved=readFocusSnapshot({...next,revision:current.revision+1});
        store.put(saved,key);
      }catch(error){reason=error;transaction.abort();}
    };
    transaction.oncomplete=()=>{db.close();resolve(saved);};
    transaction.onabort=transaction.onerror=()=>{db.close();reject(reason??new Error('番茄钟保存失败，修改尚未保存'));};
  });
}
