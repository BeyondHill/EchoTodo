import { defineStore } from 'pinia';
import { ref, shallowRef } from 'vue';
import { createServerClient, readSession } from '../api/serverClient.ts';
import type { Session, User, SessionStorage } from '../api/serverClient.ts';

export const useAccount=defineStore('account',()=>{
  const user=shallowRef<User|null>(null);
  const sessionId=ref('');const busy=ref(false);const error=ref('');const notice=ref('');
  const baseURL=import.meta.env.VITE_API_BASE_URL || '/api/v1';
  const storageKey=`echotodo-session-v1:${baseURL}`;
  // Persistent refresh tokens require cross-tab serialization. Older browsers use memory only.
  const persistent=typeof navigator!=='undefined' && !!navigator.locks;
  let memory:Session|null=null;
  const storage:SessionStorage={
    read() {
      if(!persistent)return memory;
      try {const raw=localStorage.getItem(storageKey);return raw?readSession(JSON.parse(raw)):null;}
      catch {throw new Error('登录缓存无法读取，请重新登录；本地任务未受影响');}
    },
    write(session) {
      if(!persistent){memory=session;return;}
      try {if(session)localStorage.setItem(storageKey,JSON.stringify(session));else localStorage.removeItem(storageKey);}
      catch {throw new Error('无法保存登录状态，请检查浏览器存储权限；本地任务未改变');}
    },
  };
  function synchronize(session:Session|null) {user.value=session?.user ?? null;sessionId.value=session?.id ?? '';}
  async function lock<T>(work:()=>Promise<T>):Promise<T> {return await navigator.locks.request(storageKey,work);}
  const client=createServerClient({baseURL,storage,onSession:synchronize,...(persistent?{lock}:{})});
  async function perform(work:()=>Promise<void>) {
    if(busy.value)throw new Error('账号操作正在进行，请稍候');
    busy.value=true;error.value='';notice.value='';
    try {await work();}
    catch(e) {error.value=e instanceof Error?e.message:'账号操作失败';throw e;}
    finally {busy.value=false;}
  }
  function login(input:{username:string;password:string}) {return perform(async()=>{await client.login(input);notice.value='已登录，正在读取云端工作区';});}
  function register(input:{username:string;password:string;nickname:string}) {return perform(async()=>{
    await client.register(input);
    try {await client.login(input);notice.value='账号已创建并登录，正在读取云端工作区';}
    catch(e) {throw new Error(`账号已创建，但登录未完成：${e instanceof Error?e.message:'请切换到登录重试'}`);}
  });}
  function logout() {const expectedSessionId=sessionId.value;return perform(async()=>{await client.logout(expectedSessionId);notice.value='已退出账号，本地记录仍保留';});}
  function updateNickname(nickname:string) {const expectedSessionId=sessionId.value;return perform(async()=>{await client.updateProfile(nickname,expectedSessionId);notice.value='昵称已更新';});}
  function changePassword(currentPassword:string,newPassword:string) {const expectedSessionId=sessionId.value;return perform(async()=>{await client.changePassword(currentPassword,newPassword,expectedSessionId);notice.value='密码已修改，下次登录请使用新密码';});}
  function startRuntime() {
    const changed=(event:StorageEvent)=>{
      if(event.key===storageKey || event.key===null) {
        try {synchronize(client.session());notice.value='其他标签页已更新登录状态，请核对当前账号';}
        catch(e) {synchronize(null);error.value=e instanceof Error?e.message:'无法读取登录状态';}
      }
    };
    window.addEventListener('storage',changed);
    void perform(()=>client.restore()).catch(()=>{});
    return ()=>window.removeEventListener('storage',changed);
  }
  return {user,sessionId,busy,error,notice,persistent,client,login,register,logout,updateNickname,changePassword,startRuntime};
});
