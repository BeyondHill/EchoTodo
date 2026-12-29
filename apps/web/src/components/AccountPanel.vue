<script setup lang="ts">
import { computed, onMounted, ref, shallowRef, watch } from 'vue';
import { Button, Input, RadioGroup } from 'tdesign-vue-next';
import { useAccount } from '../state/useAccount.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { loadCloudBackup, loadWorkspaceBackup } from '../storage/database.ts';
import { parseBackupImport } from '../domain/backupImport.ts';
import type { ParsedBackupImport } from '../domain/backupImport.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const account = useAccount();
const workspace = useWorkspace();
const { tx } = useWorkspaceI18n();
const mode = ref('login');
const username = ref('');
const password = ref('');
const nickname = ref('');
const editNickname = ref(account.user?.nickname ?? '');
const showPasswordForm = ref(false);
const currentPassword = ref('');
const newPassword = ref('');
const confirmPassword = ref('');
const busy = ref(false);
const error = ref('');
const notice = ref('');
const localBackup = ref(false);
const cloudBackup = ref(false);
const importInput = ref<HTMLInputElement | null>(null);
const pendingImport = shallowRef<{
  fileName: string;
  parsed: ParsedBackupImport;
  expectedRevision: number;
  sessionId: string;
} | null>(null);
const disabled = computed(() => busy.value || account.busy || workspace.saving || workspace.loading);
function message(e: unknown) {
  return e instanceof Error ? e.message : tx('操作失败，请重试', 'Action failed, please retry', 'エラーが発生しました', '작업에 실패했습니다. 다시 시도해 주세요');
}
async function refreshBackups() {
  localBackup.value = !!(await loadWorkspaceBackup());
  const id = account.user?.id;
  cloudBackup.value = id ? !!(await loadCloudBackup(id)) : false;
}
onMounted(() => {
  void refreshBackups().catch((e) => {
    error.value = message(e);
  });
});
watch(
  () => account.sessionId,
  () => {
    error.value = '';
    notice.value = '';
    password.value = '';
    currentPassword.value = '';
    newPassword.value = '';
    confirmPassword.value = '';
    showPasswordForm.value = false;
    editNickname.value = account.user?.nickname ?? '';
    pendingImport.value = null;
    void refreshBackups().catch((e) => {
      error.value = message(e);
    });
  },
);
watch(
  () => account.user?.nickname,
  (next) => {
    editNickname.value = next ?? '';
  },
);
async function saveNickname() {
  if (disabled.value) return;
  error.value = '';
  notice.value = '';
  try {
    await account.updateNickname(editNickname.value.trim());
    notice.value = tx('昵称已更新，小队和打卡大厅将同步显示', 'Display name updated across Squads and Habit Hall', '表示名を更新しました', '표시 닉네임이 업데이트되었습니다');
  } catch (e) {
    error.value = message(e);
  }
}
async function submitPasswordChange() {
  if (disabled.value) return;
  error.value = '';
  notice.value = '';
  const newSize = new TextEncoder().encode(newPassword.value).length;
  if (newSize < 8 || newSize > 72) {
    error.value = tx('新密码需为 8–72 个 UTF-8 字节', 'New password must be 8–72 UTF-8 bytes', '新しいパスワードは8〜72バイトで入力してください', '새 비밀번호는 8~72바이트여야 합니다');
    return;
  }
  if (newPassword.value !== confirmPassword.value) {
    error.value = tx('两次输入的新密码不一致', 'New passwords do not match', '新しいパスワードが一致しません', '새 비밀번호가 일치하지 않습니다');
    return;
  }
  try {
    await account.changePassword(currentPassword.value, newPassword.value);
    currentPassword.value = '';
    newPassword.value = '';
    confirmPassword.value = '';
    showPasswordForm.value = false;
    notice.value = tx('密码已修改，下次登录请使用新密码', 'Password changed successfully', 'パスワードを変更しました', '비밀번호가 변경되었습니다');
  } catch (e) {
    error.value = message(e);
  }
}
async function signIn() {
  if (disabled.value) return;
  error.value = '';
  notice.value = '';
  const name = username.value.trim();
  if (!/^[A-Za-z0-9_][A-Za-z0-9_.-]{2,63}$/.test(name)) {
    error.value = tx(
      '用户名需为 3–64 位字母、数字、下划线、点或连字符',
      'Username must be 3–64 letters, numbers, underscores, dots, or hyphens',
      'ユーザー名は3〜64文字の半角英数字・記号（_ . -）で入力してください',
      '아이디는 3~64자의 영문, 숫자, 밑줄(_), 점(.), 하이픈(-)만 사용할 수 있습니다',
    );
    return;
  }
  const size = new TextEncoder().encode(password.value).length;
  if (size < 8 || size > 72) {
    error.value = tx('密码需为 8–72 个字节', 'Password must be 8–72 bytes', 'パスワードは8〜72バイトで入力してください', '비밀번호는 8~72바이트여야 합니다');
    return;
  }
  try {
    const input = { username: name, password: password.value };
    if (mode.value === 'register') await account.register({ ...input, nickname: nickname.value });
    else await account.login(input);
    password.value = '';
  } catch {
    /* Account store retains a visible error. */
  }
}
async function migrate() {
  try {
    await workspace.migrateLocalToCloud();
    await refreshBackups();
  } catch (e) {
    error.value = message(e);
  }
}
async function useCloud() {
  try {
    await workspace.useCloudWorkspace();
    await refreshBackups();
  } catch (e) {
    error.value = message(e);
  }
}
function download(value: unknown, name: string) {
  const blob = new Blob([JSON.stringify(value, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `echotodo-${name}-${new Date().toISOString().replace(/[:.]/g, '-')}.json`;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
async function exportLocal() {
  download(workspace.state, 'workspace-backup');
}
async function exportPreviousLocal() {
  try {
    const backup = await loadWorkspaceBackup();
    if (!backup) throw new Error(tx('还没有本地备份', 'No local backup yet', 'ローカルバックアップがありません', '로컬 백업이 없습니다'));
    download(backup, 'before-cloud');
  } catch (e) {
    error.value = message(e);
  }
}
async function exportPreviousCloud() {
  try {
    const id = account.user?.id;
    if (!id) throw new Error(tx('请先登录', 'Please sign in first', 'ログインしてください', '먼저 로그인해 주세요'));
    const backup = await loadCloudBackup(id);
    if (!backup) throw new Error(tx('还没有云端备份', 'No cloud backup yet', 'クラウドバックアップがありません', '클라우드 백업이 없습니다'));
    download(backup, `cloud-${account.user!.username}-before-upload`);
  } catch (e) {
    error.value = message(e);
  }
}
function pickImportFile() {
  if (disabled.value || !workspace.ready || workspace.mode === 'migration') return;
  error.value = '';
  notice.value = '';
  importInput.value?.click();
}
async function onImportFileSelected(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];
  input.value = '';
  if (!file) return;
  error.value = '';
  notice.value = '';
  try {
    const text = await file.text();
    const parsed = parseBackupImport(text);
    pendingImport.value = { fileName: file.name, parsed, expectedRevision: workspace.state.revision, sessionId: account.sessionId };
  } catch (e) {
    pendingImport.value = null;
    error.value = message(e);
  }
}
function cancelImport() {
  pendingImport.value = null;
  error.value = '';
}
async function confirmImport() {
  const pending = pendingImport.value;
  if (!pending || disabled.value) return;
  if (pending.sessionId !== account.sessionId) {
    pendingImport.value = null;
    error.value = tx('登录账号已变化，请重新选择备份文件', 'Session changed, please re-select backup file', 'ログイン状態が変わりました。再度選択してください', '계정이 변경되었습니다. 파일을 다시 선택해 주세요');
    return;
  }
  busy.value = true;
  error.value = '';
  notice.value = '';
  try {
    await workspace.replaceFromServer(pending.parsed.workspace, pending.expectedRevision);
    pendingImport.value = null;
    await refreshBackups();
    notice.value =
      workspace.mode === 'cloud'
        ? tx('已自动备份云端旧数据并完成导入', 'Backed up previous cloud data and imported successfully', '旧クラウドデータをバックアップし、インポートしました', '기존 클라우드 데이터를 자동 백업한 뒤 가져왔습니다')
        : tx('已自动备份本地旧数据并完成导入', 'Backed up previous local data and imported successfully', '旧ローカルデータをバックアップし、インポートしました', '기존 로컬 데이터를 자동 백업한 뒤 가져왔습니다');
  } catch (e) {
    error.value = message(e);
  } finally {
    busy.value = false;
  }
}
async function logout() {
  if (disabled.value) return;
  try {
    await account.logout();
  } catch {
    /* Keep the account error visible. */
  }
}
</script>

<template>
  <section class="surface settings-panel account-panel" aria-labelledby="account-heading">
    <h2 id="account-heading">{{ tx('账号与云端工作区', 'Account & Cloud Sync', 'アカウントとクラウド同期', '계정 및 클라우드 동기화') }}</h2>
    <p class="muted">
      {{
        tx(
          '未登录时任务保存在本机；登录后工作区以服务端为准，并自动保存到当前账号。',
          'Tasks stay on this device when signed out. Sign in (no phone number needed) to sync across Web and Desktop.',
          '未ログイン時は端末に保存され、ログインするとクラウド経由で複数端末と自動同期されます。',
          '비로그인 시 현재 기기에만 저장되며, 로그인하면 웹과 데스크톱 간 자동 클라우드 동기화됩니다.',
        )
      }}
    </p>
    <form v-if="!account.user" class="account-form" @submit.prevent="signIn">
      <RadioGroup
        v-model="mode"
        theme="button"
        :options="[
          { label: tx('登录', 'Sign In', 'ログイン', '로그인'), value: 'login' },
          { label: tx('注册', 'Register', '新規登録', '회원가입'), value: 'register' },
        ]"
        :disabled="disabled"
        name="account-mode"
      />
      <label class="account-field">
        <span>{{ tx('用户名', 'Username', 'ユーザー名', '아이디') }}</span>
        <Input
          v-model="username"
          name="username"
          autocomplete="username"
          :maxlength="64"
          :disabled="disabled"
          :placeholder="tx('字母、数字、下划线、点或连字符', 'Letters, numbers, _, ., or -', '半角英数字・_・.・-', '영문, 숫자, _, ., - (3~64자)')"
        />
      </label>
      <label v-if="mode === 'register'" class="account-field">
        <span>{{ tx('昵称（可选）', 'Display Name (optional)', '表示名（任意）', '닉네임 (선택)') }}</span>
        <Input v-model="nickname" name="nickname" autocomplete="nickname" :maxlength="64" :disabled="disabled" />
      </label>
      <label class="account-field">
        <span>{{ tx('密码', 'Password', 'パスワード', '비밀번호') }}</span>
        <Input
          v-model="password"
          type="password"
          name="password"
          :autocomplete="mode === 'register' ? 'new-password' : 'current-password'"
          :disabled="disabled"
          :placeholder="tx('至少 8 个字符', 'At least 8 characters', '8文字以上', '8자 이상')"
        />
      </label>
      <Button type="submit" :loading="account.busy" :disabled="disabled">
        {{ mode === 'register' ? tx('注册并登录', 'Create Account & Sign In', '登録してログイン', '가입 및 로그인') : tx('登录账号', 'Sign In', 'ログイン', '로그인') }}
      </Button>
    </form>
    <template v-else>
      <div class="account-summary">
        <strong>{{ account.user.nickname || account.user.username }}</strong>
        <span class="muted">@{{ account.user.username }}</span>
        <Button size="small" variant="outline" :disabled="disabled" @click="logout">
          {{ tx('退出账号', 'Sign Out', 'ログアウト', '로그아웃') }}
        </Button>
      </div>
      <div class="profile-box">
        <form class="profile-row" @submit.prevent="saveNickname">
          <label class="account-field">
            <span>{{ tx('显示昵称', 'Display Name', '表示名', '표시 닉네임') }}</span>
            <Input
              v-model="editNickname"
              :maxlength="64"
              :disabled="disabled"
              :placeholder="tx('在打卡大厅和小队中显示的名字', 'Shown in Habit Hall & Squads', 'ホールや小隊で表示される名前', '습관 홀과 소대에서 표시될 이름')"
            />
          </label>
          <Button type="submit" size="small" :disabled="disabled || editNickname.trim() === (account.user.nickname || '')">
            {{ tx('保存昵称', 'Save Name', '名前を保存', '닉네임 저장') }}
          </Button>
          <Button type="button" size="small" variant="text" :disabled="disabled" @click="showPasswordForm = !showPasswordForm">
            {{ showPasswordForm ? tx('收起改密', 'Hide', '閉じる', '접기') : tx('修改密码', 'Change Password', 'パスワード変更', '비밀번호 변경') }}
          </Button>
        </form>
        <form v-if="showPasswordForm" class="account-form password-form" @submit.prevent="submitPasswordChange">
          <label class="account-field">
            <span>{{ tx('当前密码', 'Current Password', '現在のパスワード', '현재 비밀번호') }}</span>
            <Input v-model="currentPassword" type="password" autocomplete="current-password" :disabled="disabled" />
          </label>
          <label class="account-field">
            <span>{{ tx('新密码', 'New Password', '新しいパスワード', '새 비밀번호') }}</span>
            <Input v-model="newPassword" type="password" autocomplete="new-password" :disabled="disabled" />
          </label>
          <label class="account-field">
            <span>{{ tx('确认新密码', 'Confirm New Password', '新しいパスワード（確認）', '새 비밀번호 확인') }}</span>
            <Input v-model="confirmPassword" type="password" autocomplete="new-password" :disabled="disabled" />
          </label>
          <Button type="submit" size="small" :loading="account.busy" :disabled="disabled || !currentPassword || !newPassword">
            {{ tx('确认修改密码', 'Update Password', '変更を確定', '비밀번호 변경 확인') }}
          </Button>
        </form>
      </div>
      <p class="cloud-summary" role="status">
        {{
          tx(
            `当前模式：${!workspace.ready ? '云端工作区读取失败' : workspace.mode === 'cloud' ? '云端工作区' : '等待迁移确认'} · ${workspace.state.projects.length} 个项目 · ${workspace.state.tasks.length} 件任务`,
            `Mode: ${!workspace.ready ? 'Cloud read failed' : workspace.mode === 'cloud' ? 'Cloud Workspace' : 'Migration Pending'} · ${workspace.state.projects.length} projects · ${workspace.state.tasks.length} tasks`,
            `モード：${!workspace.ready ? 'クラウド読込エラー' : workspace.mode === 'cloud' ? 'クラウド同期中' : '移行確認待ち'} · ${workspace.state.projects.length} プロジェクト · ${workspace.state.tasks.length} タスク`,
            `현재 모드: ${!workspace.ready ? '클라우드 불러오기 실패' : workspace.mode === 'cloud' ? '클라우드 워크스페이스' : '이전 확인 대기'} · 프로젝트 ${workspace.state.projects.length}개 · 할 일 ${workspace.state.tasks.length}개`,
          )
        }}
      </p>
      <section v-if="workspace.migration" class="migration-card" aria-labelledby="migration-heading">
        <h3 id="migration-heading">{{ tx('发现本机记录', 'Local Data Found', 'この端末のデータを検出', '기기 내 기록 발견') }}</h3>
        <p class="muted">
          {{
            tx(
              `当前账号还没有云端工作区。本机有 ${workspace.migration.local.projects.length} 个项目、${workspace.migration.local.tasks.length} 件任务。请选择是否迁移到云端（原本的本机工作区仍会保留）。`,
              `Your new cloud account is empty, while this device has ${workspace.migration.local.projects.length} projects and ${workspace.migration.local.tasks.length} tasks. Upload them to cloud? (Your local guest copy stays intact.)`,
              `クラウドはまだ空です。この端末にある ${workspace.migration.local.projects.length} 件のプロジェクトと ${workspace.migration.local.tasks.length} 件のタスクをクラウドへ移行しますか？`,
              `클라우드 계정이 비어 있습니다. 현재 기기의 프로젝트 ${workspace.migration.local.projects.length}개와 할 일 ${workspace.migration.local.tasks.length}개를 클라우드로 옮길까요?`,
            )
          }}
        </p>
        <div class="account-actions">
          <Button :disabled="disabled" :loading="workspace.saving" @click="migrate">
            {{ tx('备份并迁移到云端', 'Backup & Upload to Cloud', 'バックアップしてクラウドへ移行', '백업 후 클라우드로 이전') }}
          </Button>
          <Button variant="outline" :disabled="disabled" @click="useCloud">
            {{ tx('保留本机并使用空白云端', 'Start Fresh in Cloud', '空のクラウドを開始', '로컬 유지 후 빈 클라우드 사용') }}
          </Button>
        </div>
      </section>
    </template>
    <div class="account-actions backup-actions">
      <input ref="importInput" class="sr-only" type="file" accept=".json,application/json" @change="onImportFileSelected" />
      <Button size="small" variant="text" :disabled="disabled || !workspace.ready" @click="exportLocal">
        {{ tx('导出当前工作区备份 (.json)', 'Export Workspace JSON', 'JSONバックアップを書き出す', '현재 워크스페이스 JSON 내보내기') }}
      </Button>
      <Button size="small" variant="text" :disabled="disabled || !workspace.ready || workspace.mode === 'migration'" @click="pickImportFile">
        {{ tx('导入 JSON 备份…', 'Import JSON Backup…', 'JSONバックアップを読み込む…', 'JSON 백업 가져오기…') }}
      </Button>
      <Button v-if="localBackup" size="small" variant="text" :disabled="disabled" @click="exportPreviousLocal">
        {{ tx('下载切换前的本地备份', 'Download Previous Local Snapshot', '移行前のローカル控えをDL', '이전 로컬 백업 다운로드') }}
      </Button>
      <Button v-if="cloudBackup && account.user" size="small" variant="text" :disabled="disabled" @click="exportPreviousCloud">
        {{ tx('下载云端旧备份', 'Download Previous Cloud Snapshot', '旧クラウド控えをDL', '이전 클라우드 백업 다운로드') }}
      </Button>
    </div>
    <section v-if="pendingImport" class="migration-card import-card" aria-labelledby="import-heading">
      <h3 id="import-heading">{{ tx('确认导入备份', 'Confirm Backup Import', 'バックアップ復元の確認', '백업 가져오기 확인') }}</h3>
      <p class="muted">
        <strong>{{ pendingImport.fileName }}</strong> —
        {{
          tx(
            `包含 ${pendingImport.parsed.projectCount} 个项目、${pendingImport.parsed.taskCount} 件任务（已完成 ${pendingImport.parsed.completedCount} 件）。确认前会自动备份当前数据。`,
            `Contains ${pendingImport.parsed.projectCount} projects and ${pendingImport.parsed.taskCount} tasks (${pendingImport.parsed.completedCount} done). Current data will be backed up automatically before replacing.`,
            `${pendingImport.parsed.projectCount} プロジェクト・${pendingImport.parsed.taskCount} タスクを含みます。現在のデータは自動バックアップされます。`,
            `프로젝트 ${pendingImport.parsed.projectCount}개, 할 일 ${pendingImport.parsed.taskCount}개가 포함되어 있습니다. 현재 데이터는 자동으로 먼저 백업됩니다.`,
          )
        }}
      </p>
      <div class="account-actions">
        <Button :disabled="disabled" :loading="busy || workspace.saving" @click="confirmImport">
          {{ tx('备份旧数据并确认导入', 'Backup Current & Import', 'バックアップして復元', '기존 데이터 백업 후 가져오기') }}
        </Button>
        <Button variant="outline" :disabled="disabled" @click="exportLocal">
          {{ tx('先下载当前数据副本', 'Download Current Copy First', '現在のデータを先にDL', '현재 데이터 사본 먼저 받기') }}
        </Button>
        <Button variant="text" :disabled="disabled" @click="cancelImport">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</Button>
      </div>
    </section>
    <p v-if="error || account.error || workspace.error" class="form-error" role="alert">{{ error || account.error || workspace.error }}</p>
    <p v-if="notice || account.notice || workspace.notice" class="muted" role="status">{{ notice || workspace.notice || account.notice }}</p>
  </section>
</template>

<style scoped>
.account-panel p {
  font-size: 13px;
  line-height: 1.8;
}
.account-form {
  display: grid;
  gap: 15px;
  max-width: 420px;
  margin-top: 22px;
}
.account-field {
  display: grid;
  gap: 7px;
  font-size: 13px;
}
.account-form > .t-button {
  justify-self: start;
}
.account-summary,
.account-actions {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 12px;
  margin-top: 20px;
}
.account-summary .t-button {
  margin-left: auto;
}
.profile-box {
  margin-top: 14px;
  padding: 14px 16px;
  border-radius: 10px;
  background: var(--sidebar);
  border: 1px solid var(--line);
}
.profile-row {
  display: flex;
  align-items: flex-end;
  flex-wrap: wrap;
  gap: 10px;
}
.profile-row .account-field {
  flex: 1;
  min-width: 200px;
}
.password-form {
  margin-top: 14px;
  padding-top: 14px;
  border-top: 1px dashed var(--line);
}
.cloud-summary,
.migration-card {
  background: var(--sidebar);
  padding: 12px 15px;
  border-radius: 8px;
}
.migration-card {
  margin-top: 16px;
  border: 1px solid #e2e4dd;
}
.migration-card h3 {
  margin: 0 0 8px;
}
.backup-actions {
  padding-top: 10px;
  border-top: 1px solid var(--line);
}
.sr-only {
  position: absolute;
  width: 1px;
  height: 1px;
  padding: 0;
  margin: -1px;
  overflow: hidden;
  clip: rect(0, 0, 0, 0);
  white-space: nowrap;
  border: 0;
}
</style>
