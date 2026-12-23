<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import type { Project } from '../domain/model.ts';
import { actionableProjectTasks } from '../domain/projects.ts';
import { updateProject } from '../domain/tasks.ts';
import { localDate } from '../domain/views.ts';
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
    error.value = teams.error || '转为协作项目失败';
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
        <h2 id="collab-title">{{ result ? '✨ 邀请朋友加入协作' : '邀请别人一起做这个项目' }}</h2>
        <button type="button" class="plain-icon" aria-label="关闭弹窗" :disabled="teams.busy" @click="emit('close')">
          <UiIcon name="close" />
        </button>
      </header>

      <div v-if="!account.user" class="mt-5 space-y-4">
        <p class="muted">邀请别人协作需要先登录云端账号，登录后会生成 6 位邀请码供朋友加入。</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" @click="emit('close')">稍后再说</button>
          <RouterLink to="/settings" class="button" @click="emit('close')">前往登录</RouterLink>
        </div>
      </div>

      <div v-else-if="result" class="mt-5 space-y-4">
        <p class="muted">
          已将「<strong>{{ project.title }}</strong>」同步到协作组「{{ result.teamName }}」。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务和推进看板！
        </p>
        <div class="invite-code-box">
          <span class="invite-code-label">6 位协作邀请码</span>
          <strong class="invite-code-value">{{ result.inviteCode }}</strong>
          <button type="button" class="button secondary" @click="copyCode">
            {{ copied ? '已复制 ✓' : '复制邀请码' }}
          </button>
        </div>
        <div class="dialog-actions">
          <button type="button" class="button secondary" @click="emit('close')">留在当前页</button>
          <button type="button" class="button" @click="goBoard">进入多人协作看板 →</button>
        </div>
      </div>

      <form v-else class="mt-5 space-y-4" @submit.prevent="startCollaborate">
        <p class="muted text-sm">
          会把「<strong>{{ project.title }}</strong>」以及当前所有阶段、任务和完成状态一键同步为多人协作项目，并生成 6 位邀请码。
        </p>

        <label class="field">
          放到哪个协作组？
          <select v-model="targetTeamId" :disabled="teams.busy">
            <option value="__new__">＋ 自动新建同名协作组「{{ project.title }}」（推荐）</option>
            <option v-for="t in teams.teams" :key="t.id" :value="t.id">
              放入已有小队：{{ t.name }}（{{ t.memberCount }}人）
            </option>
          </select>
        </label>

        <label class="flex items-center gap-2 text-sm">
          <input v-model="archiveLocal" type="checkbox" :disabled="teams.busy" />
          <span>转为多人协作后，将当前个人项目归档（避免两边重复）</span>
        </label>

        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" :disabled="teams.busy" @click="emit('close')">取消</button>
          <button type="submit" class="button" :disabled="teams.busy">
            {{ teams.busy ? '正在创建协作项目…' : '开启多人协作并生成邀请码' }}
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
