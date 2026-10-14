import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createServerClient, ApiError } from '../src/api/serverClient.ts';
import type { Session, ClientOptions } from '../src/api/serverClient.ts';
import { toServerWorkspace } from '../src/domain/serverWorkspace.ts';
import { emptyWorkspace } from '../src/domain/tasks.ts';

function session():Session {return {id:'session-a',user:{id:'1',username:'alice',nickname:'Alice'},tokens:{accessToken:'old-access',refreshToken:'old-refresh',tokenType:'Bearer',accessExpiresAt:'2020-01-01T00:00:00Z',refreshExpiresAt:'2099-01-01T00:00:00Z'}};}
function memory(initial:Session|null=session()) {let value=initial;return {read:()=>value,write:(next:Session|null)=>{value=next;}};}
const ok=(data:unknown)=>new Response(JSON.stringify({code:0,data,message:'success'}),{status:200});
const snapshot=()=>({serverRevision:0,workspace:toServerWorkspace(emptyWorkspace())});

test('登录先验证用户再保存会话，注册不改本地工作区',async()=>{
  const storage=memory(null);const paths:string[]=[];
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async (input)=>{
    const path=String(input);paths.push(path);
    if(path.endsWith('/register'))return ok({id:'1'});
    if(path.endsWith('/login'))return ok(session().tokens);
    return ok(session().user);
  }});
  await client.register({username:'alice',password:'password123',nickname:'Alice'});
  assert.equal(storage.read(),null);
  await client.login({username:'alice',password:'password123'});
  assert.equal(storage.read()?.user.id,'1');
  assert.deepEqual(paths,['/api/v1/auth/register','/api/v1/auth/login','/api/v1/users/me']);
});
test('注册重复用户名明确提示更换用户名，不误报云端工作区冲突',async()=>{
  const storage=memory(null);
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async()=>new Response(JSON.stringify({code:20002,message:'username already exists'}),{status:409})});
  await assert.rejects(client.register({username:'alice',password:'password123',nickname:''}),(error:unknown)=>error instanceof ApiError && error.status===409 && /用户名.*(已|占用)/.test(error.message) && !/云端/.test(error.message));
  assert.equal(storage.read(),null);
});
test('并发请求串行刷新，同一旧 refresh 只发送一次',async()=>{
  const storage=memory();let refreshes=0;const auth:string[]=[];
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async (input,init)=>{
    if(String(input).endsWith('/refresh')) {refreshes++;await new Promise(r=>setTimeout(r,5));return ok({...session().tokens,accessToken:'new-access',refreshToken:'new-refresh',accessExpiresAt:'2099-01-01T00:00:00Z'});}
    auth.push(new Headers(init?.headers).get('Authorization')!);return ok(snapshot());
  }});
  await Promise.all([client.getWorkspace(),client.getWorkspace()]);
  assert.equal(refreshes,1);assert.deepEqual(auth,['Bearer new-access','Bearer new-access']);
});
test('两个标签页共享锁与会话，刷新后第二页读取已轮换的 token',async()=>{
  const storage=memory();let chain=Promise.resolve();let refreshes=0;
  const lock:NonNullable<ClientOptions['lock']>=work=>{const operation=chain.then(work);chain=operation.then(()=>{},()=>{});return operation;};
  const fetcher:typeof fetch=async input=>{
    if(String(input).endsWith('/refresh')) {refreshes++;return ok({...session().tokens,accessExpiresAt:'2099-01-01T00:00:00Z',refreshToken:'rotated'});}
    return ok(snapshot());
  };
  const a=createServerClient({baseURL:'/api/v1',storage,fetcher,lock});
  const b=createServerClient({baseURL:'/api/v1',storage,fetcher,lock});
  await Promise.all([a.getWorkspace(),b.getWorkspace()]);assert.equal(refreshes,1);
});
test('409 不重新读取版本或重试 changes，保留登录与本地快照',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2099-01-01T00:00:00Z';
  const storage=memory(initial);const requests:string[]=[];
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async (input,init)=>{
    requests.push(`${init?.method}:${input}`);
    assert.deepEqual(JSON.parse(String(init?.body)),{projects:[],tasks:[{id:'one',expectedVersion:3,value:null}]});
    return new Response(JSON.stringify({code:30001,message:'工作区已更新'}),{status:409});
  }});
  await assert.rejects(client.applyWorkspaceChanges({projects:[],tasks:[{id:'one',expectedVersion:3,value:null}]}),(error:unknown)=>error instanceof ApiError && error.status===409);
  assert.deepEqual(requests,['POST:/api/v1/workspace/changes']);assert.equal(storage.read()?.id,initial.id);
});

test('首次迁移使用 import 且拒绝非零旧整体保存版本',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2099-01-01T00:00:00Z';
  const requests:string[]=[];
  const client=createServerClient({baseURL:'/api/v1',storage:memory(initial),fetcher:async(input,init)=>{
    requests.push(`${init?.method}:${input}`);
    assert.deepEqual(JSON.parse(String(init?.body)),{expectedServerRevision:0,workspace:snapshot().workspace});
    return ok(snapshot());
  }});
  await client.importWorkspace(snapshot().workspace,0);
  await client.saveWorkspace(snapshot().workspace,0);
  await assert.rejects(client.saveWorkspace(snapshot().workspace,3),/版本|首次/);
  assert.deepEqual(requests,['POST:/api/v1/workspace/import','POST:/api/v1/workspace/import']);
});
test('刷新网络结果不确定时停止重试并清除会话，避免旧 token 重放',async()=>{
  const storage=memory();let count=0;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async ()=>{count++;throw new TypeError('network');}});
  await assert.rejects(client.getWorkspace(),/重新登录/);
  assert.equal(storage.read(),null);await assert.rejects(client.getWorkspace());assert.equal(count,1);
});
test('排队中账号切换，旧请求不得以新账号发出',async()=>{
  const storage=memory();let requests=0;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async()=>{requests++;return ok(snapshot());}});
  const pending=client.getWorkspace();storage.write({...session(),id:'session-b',user:{id:'2',username:'bob',nickname:''}});
  await assert.rejects(pending,/账号.*变化/);assert.equal(requests,0);
});
test('退出请求失败保留会话并明确报错，成功才清除',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2099-01-01T00:00:00Z';
  const storage=memory(initial);let fail=true;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async()=>{if(fail)throw new TypeError('network');return new Response(null,{status:204});}});
  await assert.rejects(client.logout());assert.equal(storage.read()?.id,initial.id);
  fail=false;await client.logout();assert.equal(storage.read(),null);
});
test('迟到的 refresh 结果不能覆盖已切换的新账号，也不能清空新会话',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2020-01-01T00:00:00Z';
  const storage=memory(initial);let release!:()=>void;const wait=new Promise<void>(resolve=>{release=resolve;});
  const newer={...session(),id:'session-b',user:{id:'2',username:'bob',nickname:''}};
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async input=>{
    if(String(input).endsWith('/refresh')){await wait;return ok({...initial.tokens,accessToken:'late-old',refreshToken:'late-refresh',accessExpiresAt:'2099-01-01T00:00:00Z'});}
    return ok(snapshot());
  }});
  const pending=client.getWorkspace();storage.write(newer);release();await assert.rejects(pending,/账号已发生变化/);assert.equal(storage.read()?.id,'session-b');assert.equal(storage.read()?.tokens.accessToken,newer.tokens.accessToken);
});
test('恢复资料期间退出或切换账号，不把旧响应写入新会话',async()=>{
  const storage=memory();let release!:()=>void;const wait=new Promise<void>(resolve=>{release=resolve;});
  const newer={...session(),id:'session-b',user:{id:'2',username:'bob',nickname:''}};
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async input=>{
    if(String(input).endsWith('/users/me')){await wait;return ok({id:'1',username:'alice',nickname:'旧资料'});}
    return ok(snapshot());
  }});
  const pending=client.restore();storage.write(newer);release();await assert.rejects(pending,/账号已发生变化/);assert.equal(storage.read()?.id,'session-b');assert.equal(storage.read()?.user.nickname,'');
});
test('刷新页面恢复会话时保留刚轮换的 token，不复写已失效的 refresh',async()=>{
  const storage=memory();let refreshes=0;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async(input,init)=>{
    if(String(input).endsWith('/refresh')) {
      refreshes++;
      return ok({...session().tokens,accessToken:'rotated-access',refreshToken:'rotated-refresh',accessExpiresAt:'2099-01-01T00:00:00Z'});
    }
    assert.equal(new Headers(init?.headers).get('Authorization'),'Bearer rotated-access');
    return ok(String(input).endsWith('/users/me')?session().user:snapshot());
  }});
  await client.restore();await client.getWorkspace();
  assert.equal(refreshes,1);assert.equal(storage.read()?.tokens.refreshToken,'rotated-refresh');
});
test('跨标签页已切换账号但当前页面未收到事件，旧工作区请求仍绑定展示中的会话',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2099-01-01T00:00:00Z';
  const storage=memory(initial);let requests=0;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async()=>{requests++;return ok(snapshot());}});
  storage.write({...initial,id:'session-b',user:{id:'2',username:'bob',nickname:''}});
  await assert.rejects(client.saveWorkspace(snapshot().workspace,0,'session-a'),/账号.*变化/);
  await assert.rejects(client.applyWorkspaceChanges({projects:[],tasks:[]},'session-a'),/账号.*变化/);
  await assert.rejects(client.getWorkspace('session-a'),/账号.*变化/);
  assert.equal(requests,0);assert.equal(storage.read()?.id,'session-b');
});
test('退出账号请求也绑定展示中的会话，不撤销其他标签页刚登录的账号',async()=>{
  const initial=session();initial.tokens.accessExpiresAt='2099-01-01T00:00:00Z';
  const storage=memory(initial);let requests=0;
  const client=createServerClient({baseURL:'/api/v1',storage,fetcher:async()=>{requests++;return new Response(null,{status:204});}});
  storage.write({...initial,id:'session-b',user:{id:'2',username:'bob',nickname:''}});
  await assert.rejects(client.logout('session-a'),/账号.*变化/);
  assert.equal(requests,0);assert.equal(storage.read()?.id,'session-b');
});
