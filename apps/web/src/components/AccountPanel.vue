<script setup lang="ts">
import { computed, onMounted, ref, shallowRef, watch } from 'vue';
import { Button, Input, RadioGroup } from 'tdesign-vue-next';
import { useAccount } from '../state/useAccount.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { loadCloudBackup, loadWorkspaceBackup } from '../storage/database.ts';
import { parseBackupImport } from '../domain/backupImport.ts';
import type { ParsedBackupImport } from '../domain/backupImport.ts';

const account=useAccount();const workspace=useWorkspace();
const mode=ref('login');const username=ref('');const password=ref('');const nickname=ref('');
const busy=ref(false);const error=ref('');const notice=ref('');
const localBackup=ref(false);const cloudBackup=ref(false);
const importInput=ref<HTMLInputElement|null>(null);
const pendingImport=shallowRef<{fileName:string;parsed:ParsedBackupImport;expectedRevision:number;sessionId:string}|null>(null);
const disabled=computed(()=>busy.value || account.busy || workspace.saving || workspace.loading);
function message(e:unknown) {return e instanceof Error?e.message:'操作失败，请重试';}
async function refreshBackups() {
  localBackup.value=!!await loadWorkspaceBackup();
  const id=account.user?.id;cloudBackup.value=id?!!await loadCloudBackup(id):false;
}
onMounted(()=>{void refreshBackups().catch(e=>{error.value=message(e);});});
watch(()=>account.sessionId,()=>{error.value='';notice.value='';password.value='';pendingImport.value=null;void refreshBackups().catch(e=>{error.value=message(e);});});
async function signIn() {
  if(disabled.value)return;
  error.value='';notice.value='';const name=username.value.trim();
  if(!/^[A-Za-z0-9_][A-Za-z0-9_.-]{2,63}$/.test(name)){error.value='用户名需为 3–64 位字母、数字、下划线、点或连字符';return;}
  const size=new TextEncoder().encode(password.value).length;
  if(size<8 || size>72){error.value='密码需为 8–72 个 UTF-8 字节（中文会占多个字节）';return;}
  try {const input={username:name,password:password.value};if(mode.value==='register')await account.register({...input,nickname:nickname.value});else await account.login(input);password.value='';}
  catch { /* Account store retains a visible error. */ }
}
async function migrate() {try {await workspace.migrateLocalToCloud();await refreshBackups();}catch(e){error.value=message(e);}}
async function useCloud() {try {await workspace.useCloudWorkspace();await refreshBackups();}catch(e){error.value=message(e);}}
function download(value:unknown,name:string) {
  const blob=new Blob([JSON.stringify(value,null,2)],{type:'application/json'});const url=URL.createObjectURL(blob);
  const link=document.createElement('a');link.href=url;link.download=`echotodo-${name}-${new Date().toISOString().replace(/[:.]/g,'-')}.json`;link.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
async function exportLocal() {download(workspace.state,'workspace-backup');}
async function exportPreviousLocal() {try {const backup=await loadWorkspaceBackup();if(!backup)throw new Error('还没有本地备份');download(backup,'before-cloud');}catch(e){error.value=message(e);}}
async function exportPreviousCloud() {try {const id=account.user?.id;if(!id)throw new Error('请先登录');const backup=await loadCloudBackup(id);if(!backup)throw new Error('还没有云端备份');download(backup,`cloud-${account.user!.username}-before-upload`);}catch(e){error.value=message(e);}}
function pickImportFile() {if(disabled.value || !workspace.ready || workspace.mode==='migration')return;error.value='';notice.value='';importInput.value?.click();}
async function onImportFileSelected(event:Event) {
  const input=event.target as HTMLInputElement;
  const file=input.files?.[0];
  input.value='';
  if(!file)return;
  error.value='';notice.value='';
  try {
    const text=await file.text();
    const parsed=parseBackupImport(text);
    pendingImport.value={fileName:file.name,parsed,expectedRevision:workspace.state.revision,sessionId:account.sessionId};
  } catch(e) {
    pendingImport.value=null;error.value=message(e);
  }
}
function cancelImport() {pendingImport.value=null;error.value='';}
async function confirmImport() {
  const pending=pendingImport.value;
  if(!pending || disabled.value)return;
  if(pending.sessionId!==account.sessionId) {pendingImport.value=null;error.value='登录账号已变化，请重新选择备份文件';return;}
  busy.value=true;error.value='';notice.value='';
  try {
    await workspace.replaceFromServer(pending.parsed.workspace,pending.expectedRevision);
    pendingImport.value=null;
    await refreshBackups();
    notice.value=workspace.mode==='cloud'?'已自动备份云端旧数据并完成导入':'已自动备份本地旧数据并完成导入';
  } catch(e) {
    error.value=message(e);
  } finally {busy.value=false;}
}
async function logout() {if(disabled.value)return;try {await account.logout();}catch {/* Keep the account error visible. */}}
</script>

<template>
  <section class="surface settings-panel account-panel" aria-labelledby="account-heading">
    <h2 id="account-heading">账号与云端工作区</h2>
    <p class="muted">未登录时任务保存在本机；登录后工作区以服务端为准，并自动保存到当前账号。</p>
    <form v-if="!account.user" class="account-form" @submit.prevent="signIn">
      <RadioGroup v-model="mode" theme="button" :options="[{label:'登录',value:'login'},{label:'注册',value:'register'}]" :disabled="disabled" name="account-mode"/>
      <label class="account-field"><span>用户名</span><Input v-model="username" name="username" autocomplete="username" :maxlength="64" :disabled="disabled" placeholder="字母、数字、下划线、点或连字符"/></label>
      <label v-if="mode==='register'" class="account-field"><span>昵称（可选）</span><Input v-model="nickname" name="nickname" autocomplete="nickname" :maxlength="64" :disabled="disabled"/></label>
      <label class="account-field"><span>密码</span><Input v-model="password" type="password" name="password" :autocomplete="mode==='register'?'new-password':'current-password'" :disabled="disabled" placeholder="至少 8 个字节"/></label>
      <Button type="submit" :loading="account.busy" :disabled="disabled">{{mode==='register'?'注册并登录':'登录账号'}}</Button>
    </form>
    <template v-else>
      <div class="account-summary"><strong>{{account.user.nickname || account.user.username}}</strong><span class="muted">@{{account.user.username}}</span><Button size="small" variant="outline" :disabled="disabled" @click="logout">退出账号</Button></div>
      <p class="cloud-summary" role="status">当前模式：{{!workspace.ready?'云端工作区读取失败':workspace.mode==='cloud'?'云端工作区':'等待迁移确认'}} · {{workspace.state.projects.length}} 个项目 · {{workspace.state.tasks.length}} 件任务</p>
      <section v-if="workspace.migration" class="migration-card" aria-labelledby="migration-heading">
        <h3 id="migration-heading">发现本机记录</h3>
        <p class="muted">当前账号还没有云端工作区。本机有 {{workspace.migration.local.projects.length}} 个项目、{{workspace.migration.local.tasks.length}} 件任务及工作区设置。请选择是否把它们迁移到云端。原本的本机工作区会保留，退出账号后仍可使用。</p>
        <div class="account-actions"><Button :disabled="disabled" :loading="workspace.saving" @click="migrate">备份并迁移到云端</Button><Button variant="outline" :disabled="disabled" @click="useCloud">保留本机并使用云端</Button></div>
      </section>
      <p v-else-if="workspace.ready" class="muted">任务、项目和工作区设置会自动保存到云端；页面可见时每 30 秒、重新打开或返回页面时同步其他设备的更新。退出账号后回到原本的本机工作区。</p>
      <p v-else class="muted">请重试读取云端工作区，或退出账号使用本机记录。未读取成功前不能修改云端任务。</p>
    </template>
    <div class="account-actions backup-actions">
      <input ref="importInput" class="sr-only" type="file" accept=".json,application/json" @change="onImportFileSelected"/>
      <Button size="small" variant="text" :disabled="disabled || !workspace.ready" @click="exportLocal">导出当前工作区备份</Button>
      <Button size="small" variant="text" :disabled="disabled || !workspace.ready || workspace.mode==='migration'" @click="pickImportFile">导入 JSON 备份…</Button>
      <Button v-if="localBackup" size="small" variant="text" :disabled="disabled" @click="exportPreviousLocal">下载切换前的本地备份</Button>
      <Button v-if="cloudBackup && account.user" size="small" variant="text" :disabled="disabled" @click="exportPreviousCloud">下载云端旧备份</Button>
    </div>
    <section v-if="pendingImport" class="migration-card import-card" aria-labelledby="import-heading">
      <h3 id="import-heading">确认导入备份</h3>
      <p class="muted">文件 <strong>{{pendingImport.fileName}}</strong> 校验通过（{{pendingImport.parsed.sourceKind==='cloud-snapshot'?'云端快照格式':'工作区备份格式'}}）：包含 {{pendingImport.parsed.projectCount}} 个项目、{{pendingImport.parsed.taskCount}} 件任务（已完成 {{pendingImport.parsed.completedCount}} 件）。</p>
      <p class="muted">当前工作区有 {{workspace.state.projects.length}} 个项目、{{workspace.state.tasks.length}} 件任务。确认后会先自动保存当前数据备份，再替换为导入内容。</p>
      <p v-if="pendingImport.parsed.ignoredReviewNotes" class="muted">提示：该备份包含桌面端本地回顾备注（reviewNotes），不会随工作区任务导入。</p>
      <div class="account-actions">
        <Button :disabled="disabled" :loading="busy || workspace.saving" @click="confirmImport">备份旧数据并确认导入</Button>
        <Button variant="outline" :disabled="disabled" @click="exportLocal">先下载当前数据副本</Button>
        <Button variant="text" :disabled="disabled" @click="cancelImport">取消</Button>
      </div>
    </section>
    <p v-if="error || account.error || workspace.error" class="form-error" role="alert">{{error || account.error || workspace.error}}</p>
    <p v-if="notice || account.notice || workspace.notice" class="muted" role="status">{{notice || workspace.notice || account.notice}}</p>
    <p v-if="!account.persistent" class="muted">此浏览器的登录仅在当前页面有效，刷新后需要重新登录。</p>
    <p class="preview-note">云端同步包含项目、任务、每日安排和工作区设置。番茄钟记录保存在本机。</p>
  </section>
</template>

<style scoped>
.account-panel p{font-size:13px;line-height:1.8}.account-form{display:grid;gap:15px;max-width:420px;margin-top:22px}.account-field{display:grid;gap:7px;font-size:13px}.account-form>.t-button{justify-self:start}.account-summary,.account-actions{display:flex;align-items:center;flex-wrap:wrap;gap:12px;margin-top:20px}.account-summary .t-button{margin-left:auto}.cloud-summary,.migration-card{background:var(--sidebar);padding:12px 15px;border-radius:8px}.migration-card{margin-top:16px;border:1px solid #e2e4dd}.migration-card h3{margin:0 0 8px}.backup-actions{padding-top:10px;border-top:1px solid var(--line)}.sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}
</style>
