import { readServerSnapshot, readServerWorkspace } from '../domain/serverWorkspace.ts';
import type { ServerSnapshot, ServerWorkspace } from '../domain/serverWorkspace.ts';
import type { WorkspaceChanges } from '../domain/workspaceChanges.ts';
import type { MyTeamProjectItem, MyTeamTaskItem, TeamDetail, TeamProjectStatus, TeamSummary, TeamTaskStatus } from '../domain/teams.ts';
import type { PublicHabitCategory, PublicHabitDetail, PublicHabitSummary, PublicHabitVisibility } from '../domain/hall.ts';
import type { CloudFocusRecord, EchoInbox } from '../domain/journal.ts';
export interface User {id:string;username:string;nickname:string}
export interface Tokens {accessToken:string;refreshToken:string;accessExpiresAt:string;refreshExpiresAt:string;tokenType:string}
export interface Session {id:string;user:User;tokens:Tokens}
export interface SessionStorage {read():Session|null;write(session:Session|null):void}
export interface ClientOptions {baseURL:string;fetcher?:typeof fetch;storage:SessionStorage;lock?:<T>(work:()=>Promise<T>)=>Promise<T>;onSession?:(session:Session|null)=>void}
export class ApiError extends Error {status:number;constructor(status:number,message:string){super(message);this.status=status;}}
function readTokens(value:unknown):Tokens {
  const t=value as Tokens;
  if(!t || typeof t.accessToken!=='string' || !t.accessToken || typeof t.refreshToken!=='string' || !t.refreshToken || t.tokenType!=='Bearer' || !Number.isFinite(Date.parse(t.accessExpiresAt)) || !Number.isFinite(Date.parse(t.refreshExpiresAt)))throw new Error('登录响应格式无效，请重新登录');
  return {accessToken:t.accessToken,refreshToken:t.refreshToken,tokenType:t.tokenType,accessExpiresAt:t.accessExpiresAt,refreshExpiresAt:t.refreshExpiresAt};
}
function readUser(value:unknown):User {
  const u=value as User;
  if(!u || typeof u.id!=='string' || !/^[1-9]\d*$/.test(u.id) || typeof u.username!=='string' || typeof u.nickname!=='string')throw new Error('账号资料格式无效，请重新登录');
  return {id:u.id,username:u.username,nickname:u.nickname};
}
export function readSession(value:unknown):Session|null {
  if(value===null)return null;
  const s=value as Session;
  if(!s || typeof s.id!=='string' || !s.id)throw new Error('登录缓存无法读取；本地任务未受影响');
  return {id:s.id,user:readUser(s.user),tokens:readTokens(s.tokens)};
}
export function createServerClient(options:ClientOptions) {
  const fetcher=options.fetcher ?? globalThis.fetch.bind(globalThis);
  const base=options.baseURL.replace(/\/$/,'');
  let chain:Promise<void>=Promise.resolve();
  const invalidSessions=new Set<string>();
  function serial<T>(work:()=>Promise<T>):Promise<T> {
    const operation=chain.then(()=>options.lock?options.lock(work):work());
    chain=operation.then(()=>{},()=>{});return operation;
  }
  function session():Session|null {
    const current=options.storage.read();
    return current && !invalidSessions.has(current.id)?current:null;
  }
  function persist(current:Session|null) {options.storage.write(current);options.onSession?.(current);}
  function currentIs(current:Session):boolean {return options.storage.read()?.id===current.id;}
  function accountChanged():ApiError {return new ApiError(401,'登录账号已发生变化，请重新操作；没有覆盖新会话');}
  function invalidate(current:Session):boolean {
    if(!currentIs(current))return false;
    invalidSessions.add(current.id);persist(null);return true;
  }
  async function raw<T>(path:string,method='GET',body?:unknown,accessToken?:string):Promise<T> {
    const controller=new AbortController();const timeout=setTimeout(()=>controller.abort(),12000);
    let response:Response;
    try {
      response=await fetcher(base+path,{method,signal:controller.signal,credentials:'omit',cache:'no-store',headers:{...(body!==undefined?{'Content-Type':'application/json'}:{}),...(accessToken?{Authorization:`Bearer ${accessToken}`}:{})},...(body!==undefined?{body:JSON.stringify(body)}:{})});
    } catch {throw new ApiError(0,'无法连接服务端或请求超时，请检查网络后重试；本地数据未改变');}
    finally {clearTimeout(timeout);}
    if(response.status===204)return undefined as T;
    let envelope:{code?:number;message?:string;data?:T;details?:{field:string}[]};
    try {envelope=await response.json();} catch {throw new ApiError(response.status,'服务端响应无法读取，请稍后重试');}
    if(!response.ok || envelope?.code!==0) {
      const serverMsg=envelope?.message || '';
      const conflictMessage=path==='/auth/register'?'用户名已被使用，请换一个用户名，或切换到登录':(path.startsWith('/teams') || path.startsWith('/habit-hall')) && serverMsg?serverMsg:'云端已有更新，请重新查看云端版本并核对后操作；没有自动覆盖';
      const message=response.status===409?conflictMessage:response.status===401?(path==='/users/me/password' && serverMsg?serverMsg:'登录已失效，请重新登录'):response.status===429?'操作过于频繁，请稍后再试':serverMsg || '服务端操作失败';
      const fields=Array.isArray(envelope?.details)?envelope.details.map(d=>d.field).join('、'):'';
      throw new ApiError(response.status,message+(fields?`（${fields}）`:''));
    }
    return envelope.data as T;
  }
  async function renew(current:Session):Promise<Session> {
    if(!currentIs(current))throw accountChanged();
    try {
      if(Date.parse(current.tokens.refreshExpiresAt)<=Date.now())throw new Error('会话已过期');
      const tokens=readTokens(await raw('/auth/refresh','POST',{refreshToken:current.tokens.refreshToken}));
      if(!currentIs(current))throw accountChanged();
      const updated={...current,tokens};persist(updated);return updated;
    } catch(error) {
      // A lost refresh response may already have rotated the token. Never replay it.
      if(error instanceof ApiError && error.status===401 && !currentIs(current))throw error;
      invalidate(current);throw new ApiError(401,'会话续期未完成，请重新登录；本地数据未改变');
    }
  }
  function authenticated<T>(work:(current:Session)=>Promise<T>,expectedSessionId?:string):Promise<T> {
    const expected=expectedSessionId ?? session()?.id;
    return serial(async()=>{
      const current=session();
      if(!current)throw new ApiError(401,'请先登录账号');
      if(current.id!==expected) {options.onSession?.(current);throw new ApiError(401,'登录账号已发生变化，请重新操作');}
      options.onSession?.(current);return work(current);
    });
  }
  async function send<T>(current:Session,path:string,method='GET',body?:unknown):Promise<T> {
    let refreshed=false;
    if(Date.parse(current.tokens.accessExpiresAt)<=Date.now()+30000) {current=await renew(current);refreshed=true;}
    try {
      const result=await raw<T>(path,method,body,current.tokens.accessToken);
      if(!currentIs(current))throw accountChanged();
      return result;
    }
    catch(error) {
      if(!(error instanceof ApiError) || error.status!==401)throw error;
      if(!refreshed) {
        current=await renew(current);
        try {
          const result=await raw<T>(path,method,body,current.tokens.accessToken);
          if(!currentIs(current))throw accountChanged();
          return result;
        }
        catch(retryError) {if(retryError instanceof ApiError && retryError.status===401)invalidate(current);throw retryError;}
      }
      invalidate(current);throw error;
    }
  }
  const importWorkspace=(workspace:ServerWorkspace,revision=0,expectedSessionId?:string):Promise<ServerSnapshot>=>authenticated(async s=>{
    if(revision!==0)throw new Error('整体导入仅用于首次初始化，云端版本必须为 0');
    const candidate=readServerWorkspace(workspace);
    return readServerSnapshot(await send(s,'/workspace/import','POST',{expectedServerRevision:0,workspace:candidate}));
  },expectedSessionId);
  return {
    session,
    register:async (input:{username:string;password:string;nickname:string}):Promise<void>=>{await raw('/auth/register','POST',input);},
    login:(input:{username:string;password:string}):Promise<void>=>serial(async()=>{
      const tokens=readTokens(await raw('/auth/login','POST',input));
      const user=readUser(await raw('/users/me','GET',undefined,tokens.accessToken));
      persist({id:crypto.randomUUID(),user,tokens});
    }),
    restore:async ():Promise<void>=>{
      const current=session();options.onSession?.(current);if(!current)return;
      await authenticated(async s=>{
        const user=readUser(await send(s,'/users/me'));
        const latest=session();
        if(!latest || latest.id!==s.id)throw accountChanged();
        persist({...latest,user});
      },current.id);
    },
    logout:(expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,'/auth/logout','POST');invalidate(s);},expectedSessionId),
    updateProfile:(nickname:string,expectedSessionId?:string):Promise<User>=>authenticated(async s=>{
      const user=readUser(await send(s,'/users/me','PATCH',{nickname}));
      const latest=session();
      if(!latest || latest.id!==s.id)throw accountChanged();
      persist({...latest,user});
      return user;
    },expectedSessionId),
    changePassword:(currentPassword:string,newPassword:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{
      await send(s,'/users/me/password','POST',{currentPassword,newPassword});
    },expectedSessionId),
    getWorkspace:(expectedSessionId?:string):Promise<ServerSnapshot>=>authenticated(async s=>readServerSnapshot(await send(s,'/workspace')),expectedSessionId),
    importWorkspace,
    saveWorkspace:importWorkspace,
    applyWorkspaceChanges:(changes:WorkspaceChanges,expectedSessionId?:string):Promise<ServerSnapshot>=>authenticated(async s=>readServerSnapshot(await send(s,'/workspace/changes','POST',changes)),expectedSessionId),
    listTeams:(day:string,expectedSessionId?:string):Promise<TeamSummary[]>=>authenticated(async s=>(await send<{teams:TeamSummary[]}>(s,`/teams?day=${encodeURIComponent(day)}`)).teams ?? [],expectedSessionId),
    listMyTeamTasks:(day:string,expectedSessionId?:string):Promise<MyTeamTaskItem[]>=>authenticated(async s=>(await send<{items:MyTeamTaskItem[]}>(s,`/teams/my-tasks?day=${encodeURIComponent(day)}`)).items ?? [],expectedSessionId),
    listMyTeamProjects:(day:string,expectedSessionId?:string):Promise<MyTeamProjectItem[]>=>authenticated(async s=>(await send<{items:MyTeamProjectItem[]}>(s,`/teams/my-projects?day=${encodeURIComponent(day)}`)).items ?? [],expectedSessionId),
    getTeamDetail:(teamId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}?day=${encodeURIComponent(day)}`),expectedSessionId),
    createTeam:(input:{name:string;motto?:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,'/teams','POST',input),expectedSessionId),
    joinTeam:(input:{inviteCode:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,'/teams/join','POST',input),expectedSessionId),
    updateTeam:(teamId:string,input:{name:string;motto:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}`,'PATCH',input),expectedSessionId),
    rotateTeamInviteCode:(teamId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/invite-code`,'POST',{day}),expectedSessionId),
    leaveTeam:(teamId:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,`/teams/${encodeURIComponent(teamId)}/leave`,'POST');},expectedSessionId),
    deleteTeam:(teamId:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,`/teams/${encodeURIComponent(teamId)}`,'DELETE');},expectedSessionId),
    removeTeamMember:(teamId:string,userId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/members/${encodeURIComponent(userId)}?day=${encodeURIComponent(day)}`,'DELETE'),expectedSessionId),
    createTeamHabit:(teamId:string,input:{title:string;note?:string;color?:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/habits`,'POST',input),expectedSessionId),
    deleteTeamHabit:(teamId:string,habitId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/habits/${encodeURIComponent(habitId)}?day=${encodeURIComponent(day)}`,'DELETE'),expectedSessionId),
    checkInTeamHabit:(teamId:string,habitId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/habits/${encodeURIComponent(habitId)}/checkin`,'POST',{day}),expectedSessionId),
    echoTeamHabitCheckin:(teamId:string,habitId:string,input:{targetUserId:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/habits/${encodeURIComponent(habitId)}/echo`,'POST',input),expectedSessionId),
    createTeamProject:(teamId:string,input:{title:string;description?:string;color?:string;startOn?:string|null;dueOn?:string|null;notes?:string;initialTasks?:{title:string;stageTitle?:string;status?:'todo'|'doing'|'done';dueOn?:string|null}[];day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/projects`,'POST',input),expectedSessionId),
    updateTeamProject:(teamId:string,projectId:string,input:{title?:string;description?:string;color?:string;status?:TeamProjectStatus;startOn?:string|null;clearStartOn?:boolean;dueOn?:string|null;clearDueOn?:boolean;notes?:string;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/projects/${encodeURIComponent(projectId)}`,'PATCH',input),expectedSessionId),
    deleteTeamProject:(teamId:string,projectId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/projects/${encodeURIComponent(projectId)}?day=${encodeURIComponent(day)}`,'DELETE'),expectedSessionId),
    createTeamTask:(teamId:string,input:{projectId?:string|null;title:string;note?:string;stageTitle?:string;scheduledOn?:string|null;dueOn?:string|null;assignToMe?:boolean;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/tasks`,'POST',input),expectedSessionId),
    updateTeamTask:(teamId:string,taskId:string,input:{projectId?:string|null;clearProjectId?:boolean;title?:string;note?:string;stageTitle?:string;scheduledOn?:string|null;clearScheduledOn?:boolean;dueOn?:string|null;clearDueOn?:boolean;claim?:boolean;unclaim?:boolean;status?:TeamTaskStatus;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/tasks/${encodeURIComponent(taskId)}`,'PATCH',input),expectedSessionId),
    deleteTeamTask:(teamId:string,taskId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/tasks/${encodeURIComponent(taskId)}?day=${encodeURIComponent(day)}`,'DELETE'),expectedSessionId),
    createTeamReward:(teamId:string,input:{title:string;note?:string;targetKind:'habit_checkins'|'tasks_done';habitId?:string|null;targetCount:number;day:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/rewards`,'POST',input),expectedSessionId),
    redeemTeamReward:(teamId:string,rewardId:string,input:{day:string;note?:string},expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/rewards/${encodeURIComponent(rewardId)}/redeem`,'POST',input),expectedSessionId),
    deleteTeamReward:(teamId:string,rewardId:string,day:string,expectedSessionId?:string):Promise<TeamDetail>=>authenticated(async s=>send<TeamDetail>(s,`/teams/${encodeURIComponent(teamId)}/rewards/${encodeURIComponent(rewardId)}?day=${encodeURIComponent(day)}`,'DELETE'),expectedSessionId),
    listHabitHall:async (input:{day:string;category?:string;q?:string;sort?:'active'|'members'|'newest';joined?:boolean}):Promise<PublicHabitSummary[]>=>{
      const qs=new URLSearchParams({day:input.day});
      if(input.category)qs.set('category',input.category);
      if(input.q?.trim())qs.set('q',input.q.trim());
      if(input.sort)qs.set('sort',input.sort);
      if(input.joined)qs.set('joined','true');
      const path=`/habit-hall?${qs.toString()}`;
      const current=session();
      if(current) {
        try { return (await authenticated(async s=>send<{items:PublicHabitSummary[]}>(s,path),current.id)).items ?? []; }
        catch(err) { if(!(err instanceof ApiError) || err.status!==401) throw err; }
      }
      return (await raw<{items:PublicHabitSummary[]}>(path,'GET')).items ?? [];
    },
    getHabitHallDetail:async (habitId:string,day:string):Promise<PublicHabitDetail>=>{
      const path=`/habit-hall/${encodeURIComponent(habitId)}?day=${encodeURIComponent(day)}`;
      const current=session();
      if(current) {
        try { return await authenticated(async s=>send<PublicHabitDetail>(s,path),current.id); }
        catch(err) { if(!(err instanceof ApiError) || err.status!==401) throw err; }
      }
      return raw<PublicHabitDetail>(path,'GET');
    },
    listMyHallHabits:(day:string,expectedSessionId?:string):Promise<PublicHabitSummary[]>=>authenticated(async s=>(await send<{items:PublicHabitSummary[]}>(s,`/habit-hall/mine?day=${encodeURIComponent(day)}`)).items ?? [],expectedSessionId),
    createHallHabit:(input:{title:string;note?:string;category?:PublicHabitCategory;color?:string;visibility?:PublicHabitVisibility;maxMembers?:number;day:string},expectedSessionId?:string):Promise<PublicHabitDetail>=>authenticated(async s=>send<PublicHabitDetail>(s,'/habit-hall','POST',input),expectedSessionId),
    updateHallHabit:(habitId:string,input:{title?:string;note?:string;category?:PublicHabitCategory;color?:string;visibility?:PublicHabitVisibility;maxMembers?:number;day:string},expectedSessionId?:string):Promise<PublicHabitDetail>=>authenticated(async s=>send<PublicHabitDetail>(s,`/habit-hall/${encodeURIComponent(habitId)}`,'PATCH',input),expectedSessionId),
    deleteHallHabit:(habitId:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,`/habit-hall/${encodeURIComponent(habitId)}`,'DELETE');},expectedSessionId),
    joinHallHabit:(habitId:string,day:string,expectedSessionId?:string):Promise<PublicHabitDetail>=>authenticated(async s=>send<PublicHabitDetail>(s,`/habit-hall/${encodeURIComponent(habitId)}/join`,'POST',{day}),expectedSessionId),
    leaveHallHabit:(habitId:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,`/habit-hall/${encodeURIComponent(habitId)}/leave`,'POST');},expectedSessionId),
    checkInHallHabit:(habitId:string,day:string,expectedSessionId?:string):Promise<PublicHabitDetail>=>authenticated(async s=>send<PublicHabitDetail>(s,`/habit-hall/${encodeURIComponent(habitId)}/checkin`,'POST',{day}),expectedSessionId),
    echoHallHabitCheckin:(habitId:string,input:{targetUserId:number;day:string},expectedSessionId?:string):Promise<PublicHabitDetail>=>authenticated(async s=>send<PublicHabitDetail>(s,`/habit-hall/${encodeURIComponent(habitId)}/echo`,'POST',input),expectedSessionId),
    listFocusSessions:(expectedSessionId?:string):Promise<CloudFocusRecord[]>=>authenticated(async s=>(await send<{records:CloudFocusRecord[]}>(s,'/focus-sessions')).records ?? [],expectedSessionId),
    mergeFocusSessions:(records:CloudFocusRecord[],expectedSessionId?:string):Promise<CloudFocusRecord[]>=>authenticated(async s=>(await send<{records:CloudFocusRecord[]}>(s,'/focus-sessions','PUT',{records})).records ?? [],expectedSessionId),
    listReviewNotes:(expectedSessionId?:string):Promise<Record<string,string>>=>authenticated(async s=>(await send<{notes:Record<string,string>}>(s,'/review-notes')).notes ?? {},expectedSessionId),
    saveReviewNote:(day:string,note:string,expectedSessionId?:string):Promise<void>=>authenticated(async s=>{await send(s,`/review-notes/${encodeURIComponent(day)}`,'PUT',{note});},expectedSessionId),
    getEchoInbox:(day:string,expectedSessionId?:string):Promise<EchoInbox>=>authenticated(async s=>send<EchoInbox>(s,`/echo-inbox?day=${encodeURIComponent(day)}`),expectedSessionId),
  };
}
