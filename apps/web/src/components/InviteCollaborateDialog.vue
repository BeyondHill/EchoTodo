<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import type { Project } from '../domain/model.ts';
import { actionableProjectTasks } from '../domain/projects.ts';
import { updateProject } from '../domain/tasks.ts';
import { localDate } from '../domain/views.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { useTeams } from '../state/useTeams.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from './UiIcon.vue';

const props = defineProps<{ project: Project }>();
const emit = defineEmits<{ close: [] }>();

const router = useRouter();
const account = useAccount();
const store = useWorkspace();
const teams = useTeams();
const { tx } = useWorkspaceI18n();

const targetTeamId = ref('__new__');
const archiveLocal = ref(false);
const error = ref('');
const copied = ref(false);
const result = ref<{ teamId: string; projectId: string; inviteCode: string; teamName: string } | null>(null);

onMounted(() => {
  if (account.user && !teams.teams.length) {
    void teams.refreshAll(localDate());
  }
});

async function startCollaborate() {
  error.value = '';
  const allTasks = store.state.tasks.filter((t) => t.projectId === props.project.id);
  const stageNameById = new Map(allTasks.filter((t) => t.kind === 'stage').map((s) => [s.id, s.title]));
  const actionable = actionableProjectTasks(store.state.tasks, props.project.id).slice(0, 100);
  const initialTasks = actionable.map((t) => ({
    title: t.title,
    stageTitle: t.parentId ? (stageNameById.get(t.parentId) ?? '') : '',
    status: t.status,
    dueOn: t.dueOn ?? null,
  }));

  const created = await teams.launchCollaborativeProject(
    {
      existingTeamId: targetTeamId.value === '__new__' ? null : targetTeamId.value,
      newTeamName: props.project.title,
      title: props.project.title,
      description: props.project.description,
      color: props.project.color ?? 'ocean',
      startOn: props.project.startOn ?? null,
      dueOn: props.project.dueOn ?? null,
      notes: props.project.notes ?? '',
      initialTasks,
    },
    localDate(),
  );
  if (!created) {
    error.value = teams.error || tx('转为协作项目失败', 'Failed to launch squad project', '共同プロジェクトの作成に失敗しました', '협업 프로젝트 전환에 실패했습니다');
    return;
  }
  if (archiveLocal.value && props.project.status !== 'archived') {
    try {
      await store.mutate((s) => updateProject(s, { ...props.project, status: 'archived' }));
    } catch {
      /* keep collaboration result */
    }
  }
  result.value = created;
}

async function copyCode() {
  if (!result.value) return;
  try {
    await navigator.clipboard.writeText(result.value.inviteCode);
    copied.value = true;
    setTimeout(() => {
      copied.value = false;
    }, 2000);
  } catch {
    /* ignore clipboard permission */
  }
}

function goBoard() {
  if (!result.value) return;
  emit('close');
  void router.push({
    path: '/teams',
    query: { team: result.value.teamId, project: result.value.projectId },
  });
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="emit('close')" @keydown.esc="emit('close')">
    <section class="dialog project-note collab-dialog" role="dialog" aria-modal="true" aria-labelledby="collab-title">
      <header class="drawer-heading">
        <h2 id="collab-title">{{ result ? tx('✨ 邀请朋友加入协作', '✨ Invite Friends to Collaborate', '✨ メンバーを招待する', '✨ 협업에 친구 초대하기') : tx('邀请别人一起做这个项目', 'Collaborate on This Project', 'このプロジェクトを仲間と進める', '이 프로젝트를 함께 진행하기') }}</h2>
        <button type="button" class="plain-icon" :aria-label="tx('关闭弹窗', 'Close', '閉じる', '닫기')" :disabled="teams.busy" @click="emit('close')">
          <UiIcon name="close" />
        </button>
      </header>

      <div v-if="!account.user" class="mt-5 space-y-4">
        <p class="muted">{{ tx('邀请别人协作需要先登录云端账号，登录后会生成 6 位邀请码供朋友加入。', 'Sign in to your cloud account first to generate a 6-character invite code for your squad.', '共同作業を始めるにはクラウドアカウントへのログインが必要です。ログイン後に6桁の招待コードを発行できます。', '협업 초대를 위해 먼저 클라우드 계정에 로그인해 주세요. 로그인 후 6자리 초대코드가 생성됩니다.') }}</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" @click="emit('close')">{{ tx('稍后再说', 'Not Now', 'あとで', '나중에') }}</button>
          <RouterLink to="/settings" class="button" @click="emit('close')">{{ tx('前往登录', 'Sign In', 'ログインへ', '로그인하러 가기') }}</RouterLink>
        </div>
      </div>

      <div v-else-if="result" class="mt-5 space-y-4">
        <p class="muted">
          {{ tx(`已将「${project.title}」同步到协作组「${result.teamName}」。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务和推进看板！`, `Synced “${project.title}” to squad “${result.teamName}”. Share the 6-character code below — friends can join under Squads → Join via Code to claim tasks together!`, `「${project.title}」を小隊「${result.teamName}」に同期しました。下の6桁コードを共有すると、「小隊 → 招待コードで参加」から一緒にカンバンを進められます！`, `「${project.title}」을(를) 소대 「${result.teamName}」에 동기화했습니다. 아래 6자리 초대코드를 공유하면 「소대 → 초대코드로 참여」에서 함께 칸반을 진행할 수 있습니다!`) }}
        </p>
        <div class="invite-code-box">
          <span class="invite-code-label">{{ tx('6 位协作邀请码', '6-Character Squad Invite Code', '6桁の招待コード', '6자리 협업 초대코드') }}</span>
          <strong class="invite-code-value">{{ result.inviteCode }}</strong>
          <button type="button" class="button secondary" @click="copyCode">
            {{ copied ? tx('已复制 ✓', 'Copied ✓', 'コピー済み ✓', '복사됨 ✓') : tx('复制邀请码', 'Copy Invite Code', '招待コードをコピー', '초대코드 복사') }}
          </button>
        </div>
        <div class="dialog-actions">
          <button type="button" class="button secondary" @click="emit('close')">{{ tx('留在当前页', 'Stay Here', 'このまま閉じる', '현재 페이지 유지') }}</button>
          <button type="button" class="button" @click="goBoard">{{ tx('进入多人协作看板 →', 'Open Squad Board →', '共同カンバンを開く →', '협업 칸반 열기 →') }}</button>
        </div>
      </div>

      <form v-else class="mt-5 space-y-4" @submit.prevent="startCollaborate">
        <p class="muted text-sm">
          {{ tx(`会把「${project.title}」以及当前所有阶段、任务和完成状态一键同步为多人协作项目，并生成 6 位邀请码。`, `Syncs “${project.title}” along with all stages, tasks, and completion states into a squad project with a 6-character invite code.`, `「${project.title}」と現在のフェーズ・タスク・完了状態を共同プロジェクトとして同期し、6桁の招待コードを発行します。`, `「${project.title}」의 모든 단계, 할 일, 완료 상태를 소대 협업 프로젝트로 동기화하고 6자리 초대코드를 발급합니다.`) }}
        </p>

        <label class="field">
          {{ tx('放到哪个协作组？', 'Target Squad', 'どの小隊に追加しますか？', '어느 소대에 추가할까요?') }}
          <select v-model="targetTeamId" :disabled="teams.busy">
            <option value="__new__">{{ tx(`＋ 自动新建同名协作组「${project.title}」（推荐）`, `+ Create new squad “${project.title}” (Recommended)`, `＋ 同名の小隊「${project.title}」を自動作成（推奨）`, `＋ 같은 이름의 새 소대 「${project.title}」 자동 생성 (추천)`) }}</option>
            <option v-for="t in teams.teams" :key="t.id" :value="t.id">
              {{ tx(`放入已有小队：${t.name}（${t.memberCount}人）`, `Existing squad: ${t.name} (${t.memberCount})`, `既存の小隊：${t.name}（${t.memberCount}人）`, `기존 소대에 추가: ${t.name} (${t.memberCount}명)`) }}
            </option>
          </select>
        </label>

        <label class="flex items-center gap-2 text-sm">
          <input v-model="archiveLocal" type="checkbox" :disabled="teams.busy" />
          <span>{{ tx('转为多人协作后，将当前个人项目归档（避免两边重复）', 'Archive this personal project copy after syncing (avoids duplicates)', '移行後に現在の個人プロジェクトをアーカイブする（重複防止）', '협업 전환 후 현재 개인 프로젝트 보관 처리 (중복 방지)') }}</span>
        </label>

        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" :disabled="teams.busy" @click="emit('close')">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
          <button type="submit" class="button" :disabled="teams.busy">
            {{ teams.busy ? tx('正在创建协作项目…', 'Creating squad project…', '共同プロジェクトを作成中…', '협업 프로젝트 생성 중…') : tx('开启多人协作并生成邀请码', 'Launch Squad Project & Get Code', '共同作業を開始してコードを発行', '협업 시작 및 초대코드 발급') }}
          </button>
        </div>
      </form>
    </section>
  </div>
</template>

<style scoped>
.collab-dialog {
  max-width: 480px;
}
.invite-code-box {
  padding: 16px;
  border-radius: 14px;
  border: 1px dashed var(--accent);
  background: var(--accent-soft);
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 10px;
}
.invite-code-label {
  font-size: 12px;
  color: var(--muted);
}
.invite-code-value {
  font-size: 28px;
  letter-spacing: 0.22em;
  color: var(--accent);
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
}
</style>
