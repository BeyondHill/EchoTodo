<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import type { HabitColor, Project } from '../domain/model.ts';
import { updateProject, upsertTask } from '../domain/tasks.ts';
import {
  instantiateProjectTemplate,
  PROJECT_COLORS,
  PROJECT_TEMPLATES,
  templateInitialTeamTasks,
} from '../domain/projects.ts';
import { localDate } from '../domain/views.ts';
import { mergeEdits } from '../domain/edits.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { useTeams } from '../state/useTeams.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import SelectField from './SelectField.vue';
import UiIcon from './UiIcon.vue';

const props = defineProps<{ project?: Project }>();
const emit = defineEmits<{ close: []; saved: [id: string] }>();
const router = useRouter();
const account = useAccount();
const teams = useTeams();
const store = useWorkspace();
const { tx, projectStatusMap, projectColorLabelsMap, projectTemplatesMap } = useWorkspaceI18n();
const dialog = useDialogFocus();

function close() {
  if (!store.saving && !teams.busy) emit('close');
}

const form = reactive<Project>(
  props.project
    ? {
        ...props.project,
        color: props.project.color ?? 'ocean',
        startOn: props.project.startOn ?? null,
        dueOn: props.project.dueOn ?? null,
        notes: props.project.notes ?? '',
      }
    : {
        id: crypto.randomUUID(),
        title: '',
        description: '',
        status: 'active',
        building: 'house',
        color: 'ocean',
        startOn: null,
        dueOn: null,
        notes: '',
      },
);

const mode = ref<'personal' | 'team'>('personal');
const targetTeamId = ref('__new__');
const selectedTemplate = ref('blank');
const error = ref('');
const copied = ref(false);
const teamCreated = ref<{ teamId: string; projectId: string; inviteCode: string; teamName: string } | null>(null);

onMounted(() => {
  if (!props.project && account.user && !teams.teams.length) {
    void teams.refreshAll(localDate());
  }
});

function chooseTemplate(id: string) {
  selectedTemplate.value = id;
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === id);
  if (tpl && !props.project) {
    form.color = tpl.defaultColor;
  }
}

function chooseColor(color: HabitColor) {
  form.color = color;
}

async function copyInviteCode() {
  if (!teamCreated.value) return;
  try {
    await navigator.clipboard.writeText(teamCreated.value.inviteCode);
    copied.value = true;
    setTimeout(() => {
      copied.value = false;
    }, 2000);
  } catch {
    /* ignore clipboard permission */
  }
}

function openTeamBoard() {
  if (!teamCreated.value) return;
  emit('close');
  void router.push({
    path: '/teams',
    query: { team: teamCreated.value.teamId, project: teamCreated.value.projectId },
  });
}

async function save() {
  error.value = '';
  if (!props.project && mode.value === 'team') {
    if (!account.user) {
      error.value = tx('创建多人协作项目需要先登录云端账号', 'Sign in to your cloud account first to create a squad project', '共同プロジェクトの作成にはクラウドアカウントへのログインが必要です', '다자 협업 프로젝트를 만들려면 먼저 클라우드 계정에 로그인해야 합니다');
      return;
    }
    const created = await teams.launchCollaborativeProject(
      {
        existingTeamId: targetTeamId.value === '__new__' ? null : targetTeamId.value,
        newTeamName: form.title,
        title: form.title,
        description: form.description,
        color: form.color ?? 'ocean',
        startOn: form.startOn || null,
        dueOn: form.dueOn || null,
        notes: form.notes ?? '',
        initialTasks: templateInitialTeamTasks(selectedTemplate.value),
      },
      localDate(),
    );
    if (!created) {
      error.value = teams.error || tx('创建协作项目失败', 'Failed to create squad project', '共同プロジェクトの作成に失敗しました', '협업 프로젝트 생성에 실패했습니다');
      return;
    }
    teamCreated.value = created;
    return;
  }

  const payload: Project = {
    ...form,
    startOn: form.startOn || null,
    dueOn: form.dueOn || null,
    notes: form.notes ?? '',
  };
  try {
    await store.mutate((s) => {
      let next = updateProject(
        s,
        props.project
          ? mergeEdits(props.project, s.projects.find((p) => p.id === props.project!.id), payload)
          : payload,
      );
      if (!props.project && selectedTemplate.value !== 'blank') {
        const starterTasks = instantiateProjectTemplate(payload.id, selectedTemplate.value);
        for (const t of starterTasks) {
          next = upsertTask(next, t);
        }
      }
      return next;
    });
    emit('saved', form.id);
  } catch (e) {
    error.value = e instanceof Error ? e.message : tx('保存失败', 'Failed to save', '保存に失敗しました', '저장에 실패했습니다');
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close" @keydown.esc="close">
    <section
      ref="dialog"
      class="dialog project-note project-panel-wide"
      role="dialog"
      aria-modal="true"
      aria-labelledby="project-form-title"
    >
      <header class="drawer-heading">
        <h2 id="project-form-title">
          {{ teamCreated ? tx('✨ 多人协作项目已创建', '✨ Squad Project Created', '✨ 共同プロジェクトを作成しました', '✨ 다자 협업 프로젝트 생성 완료') : project ? tx('编辑项目', 'Edit Project', 'プロジェクトを編集', '프로젝트 편집') : tx('新建项目', 'New Project', '新規プロジェクト', '새 프로젝트') }}
        </h2>
        <button
          type="button"
          class="plain-icon"
          :aria-label="tx('关闭项目表单', 'Close project form', '閉じる', '프로젝트 폼 닫기')"
          :disabled="store.saving || teams.busy"
          @click="close"
        >
          <UiIcon name="close" />
        </button>
      </header>

      <div v-if="teamCreated" class="mt-5 space-y-4">
        <p class="muted">
          {{ tx(`已在协作组「${teamCreated.teamName}」中创建项目。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务、推进看板！`, `Created in squad “${teamCreated.teamName}”. Share the 6-character code below — friends can join under Squads → Join via Code to claim tasks together!`, `小隊「${teamCreated.teamName}」にプロジェクトを作成しました。下の6桁コードを共有すると、「小隊 → 招待コードで参加」から一緒に進められます！`, `소대 「${teamCreated.teamName}」에 프로젝트를 생성했습니다. 아래 6자리 초대코드를 공유하면 「소대 → 초대코드로 참여」에서 함께 진행할 수 있습니다!`) }}
        </p>
        <div class="invite-code-box">
          <span class="invite-code-label">{{ tx('6 位协作邀请码', '6-Character Squad Invite Code', '6桁の招待コード', '6자리 협업 초대코드') }}</span>
          <strong class="invite-code-value">{{ teamCreated.inviteCode }}</strong>
          <button type="button" class="button secondary" @click="copyInviteCode">
            {{ copied ? tx('已复制 ✓', 'Copied ✓', 'コピー済み ✓', '복사됨 ✓') : tx('复制邀请码', 'Copy Invite Code', '招待コードをコピー', '초대코드 복사') }}
          </button>
        </div>
        <div class="dialog-actions">
          <button type="button" class="button secondary" @click="close">{{ tx('完成', 'Done', '完了', '완료') }}</button>
          <button type="button" class="button" @click="openTeamBoard">{{ tx('进入协作看板 →', 'Open Squad Board →', '共同カンバンを開く →', '협업 칸반 열기 →') }}</button>
        </div>
      </div>

      <form v-else class="mt-5 space-y-4" @submit.prevent="save">
        <div v-if="!project" class="field">
          <span>{{ tx('协作方式', 'Collaboration Mode', '作業スタイル', '진행 방식') }}</span>
          <div class="switch-row mode-switch" role="group" :aria-label="tx('项目类型', 'Project type', 'プロジェクトの種類', '프로젝트 유형')">
            <button type="button" :aria-pressed="mode === 'personal'" @click="mode = 'personal'">
              {{ tx('个人项目', 'Personal Project', '個人プロジェクト', '개인 프로젝트') }}
            </button>
            <button type="button" :aria-pressed="mode === 'team'" @click="mode = 'team'">
              {{ tx('👥 多人协作（可拉别人加入）', '👥 Squad Project (Invite Friends)', '👥 共同プロジェクト（メンバー招待）', '👥 소대 협업 (친구 초대 가능)') }}
            </button>
          </div>
        </div>

        <div v-if="!project && mode === 'team'" class="field">
          <template v-if="!account.user">
            <p class="muted text-sm">
              {{ tx('多人协作项目需要登录云端账号。', 'Squad projects require signing in to your cloud account.', '共同プロジェクトにはクラウドアカウントへのログインが必要です。', '다자 협업 프로젝트는 클라우드 계정 로그인이 필요합니다.') }}
              <RouterLink to="/settings" class="text-button" @click="close">{{ tx('前往登录', 'Sign In', 'ログインへ', '로그인하기') }}</RouterLink>
            </p>
          </template>
          <label v-else class="field">
            {{ tx('协作组归属', 'Target Squad', '所属する小隊', '소속 소대') }}
            <select v-model="targetTeamId" :disabled="teams.busy">
              <option value="__new__">{{ tx('＋ 自动新建同名协作组并生成 6 位邀请码（推荐）', '+ Create new matching squad with 6-character code (Recommended)', '＋ 同名の小隊を自動作成して6桁コードを発行（推奨）', '＋ 같은 이름의 소대를 자동 생성하고 6자리 초대코드 발급 (추천)') }}</option>
              <option v-for="t in teams.teams" :key="t.id" :value="t.id">
                {{ tx(`放入已有小队：${t.name}（${t.memberCount}人）`, `Existing squad: ${t.name} (${t.memberCount})`, `既存の小隊：${t.name}（${t.memberCount}人）`, `기존 소대에 추가: ${t.name} (${t.memberCount}명)`) }}
              </option>
            </select>
          </label>
        </div>

        <div v-if="!project" class="field">
          <span>{{ tx('选择手帐模板', 'Choose a Template', 'テンプレートを選択', '템플릿 선택') }}</span>
          <div class="template-grid">
            <button
              v-for="tpl in PROJECT_TEMPLATES"
              :key="tpl.id"
              type="button"
              class="template-card"
              :class="{ selected: selectedTemplate === tpl.id }"
              :disabled="store.saving || teams.busy"
              @click="chooseTemplate(tpl.id)"
            >
              <strong>{{ projectTemplatesMap[tpl.id]?.name ?? tpl.name }}</strong>
              <small>{{ projectTemplatesMap[tpl.id]?.summary ?? tpl.summary }}</small>
            </button>
          </div>
        </div>

        <label class="field">
          {{ tx('项目名称', 'Project Title', 'プロジェクト名', '프로젝트 이름') }}
          <input v-model="form.title" required maxlength="120" :placeholder="tx('例如：个人作品集、秋季旅行', 'e.g., Personal Portfolio, Autumn Trip', '例：個人ポートフォリオ、秋の旅行', '예: 개인 포트폴리오, 가을 여행')" />
        </label>

        <label class="field">
          {{ tx('说明', 'Description', '説明', '설명') }}
          <textarea v-model="form.description" rows="2" maxlength="3000" :placeholder="tx('写下这个项目的初衷或目标', 'Write down the goal or intention behind this project…', 'このプロジェクトの目的やゴールを書き留めましょう', '이 프로젝트의 목표나 취지를 적어 보세요')"></textarea>
        </label>

        <div class="field">
          <span>{{ tx('主题色标', 'Accent Color', 'テーマカラー', '테마 색상') }}</span>
          <div class="color-swatch-row">
            <button
              v-for="c in PROJECT_COLORS"
              :key="c.id"
              type="button"
              class="color-swatch"
              :class="{ selected: form.color === c.id }"
              :style="{ '--swatch': c.hex }"
              :disabled="store.saving || teams.busy"
              @click="chooseColor(c.id)"
            >
              <i></i><span>{{ projectColorLabelsMap[c.id] ?? c.label }}</span>
            </button>
          </div>
        </div>

        <div class="date-pair">
          <label class="field">
            {{ tx('开始日期（可选）', 'Start Date (optional)', '開始日（任意）', '시작일 (선택)') }}
            <input v-model="form.startOn" type="date" :disabled="store.saving || teams.busy" />
          </label>
          <label class="field">
            {{ tx('目标截止（可选）', 'Target Due Date (optional)', '目標期限（任意）', '목표 마감일 (선택)') }}
            <input v-model="form.dueOn" type="date" :disabled="store.saving || teams.busy" />
          </label>
        </div>

        <SelectField
          v-if="project || mode === 'personal'"
          v-model="form.status"
          :label="tx('项目状态', 'Project Status', 'プロジェクトの状態', '프로젝트 상태')"
          :options="[
            { value: 'active', label: projectStatusMap.active },
            { value: 'paused', label: projectStatusMap.paused },
            { value: 'completed', label: projectStatusMap.completed },
            { value: 'archived', label: projectStatusMap.archived },
          ]"
          :disabled="store.saving"
        />

        <label class="field">
          {{ tx('项目备忘 / 结项复盘（可选）', 'Project Notes / Retrospective (optional)', 'プロジェクトメモ・振り返り（任意）', '프로젝트 메모 / 회고 (선택)') }}
          <textarea
            v-model="form.notes"
            rows="3"
            maxlength="10000"
            :placeholder="tx('随时记录里程碑、参考资料或结项心得', 'Jot down milestones, links, or retrospective takeaways…', 'マイルストーンや参考資料、完了後の振り返りを記録…', '마일스톤, 참고 자료 또는 마무리 소감을 기록하세요…')"
          ></textarea>
        </label>

        <p class="muted text-sm">
          {{ mode === 'team' && !project ? tx('创建后会生成 6 位邀请码，朋友加入后即可共同认领任务与看板协作。', 'Generates a 6-character invite code after creation so teammates can join and claim tasks together.', '作成後に6桁の招待コードが発行され、仲間が参加してタスクを分担できます。', '생성 후 6자리 초대코드가 발급되어 친구들이 합류해 함께 할 일을 맡을 수 있습니다.') : tx('归档不会删除任务。结束前需要先处理所有未完成事项。', 'Archiving keeps all tasks intact. Finish or clear pending tasks before marking completed.', 'アーカイブしてもタスクは削除されません。完了にする前に未完了タスクを整理してください。', '보관해도 할 일은 삭제되지 않습니다. 완료로 표시하기 전에 미완료 항목을 먼저 정리해 주세요.') }}
        </p>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" :disabled="store.saving || teams.busy" @click="close">
            {{ tx('取消', 'Cancel', 'キャンセル', '취소') }}
          </button>
          <button class="button" :disabled="store.saving || teams.busy || (!project && mode === 'team' && !account.user)">
            {{ store.saving || teams.busy ? tx('保存中…', 'Saving…', '保存中…', '저장 중…') : !project && mode === 'team' ? tx('创建并生成邀请码', 'Create & Generate Code', '作成してコードを発行', '생성 및 초대코드 발급') : tx('保存项目', 'Save Project', 'プロジェクトを保存', '프로젝트 저장') }}
          </button>
        </div>
      </form>
      <button
        v-if="error && store.error && mode === 'personal'"
        type="button"
        class="text-button mt-3"
        :disabled="store.loading || store.saving"
        @click="store.reload"
      >
        {{ tx('刷新数据，保留草稿', 'Reload data (keep draft)', '下書きを残して再読み込み', '초안을 유지하고 데이터 새로고침') }}
      </button>
    </section>
  </div>
</template>

<style scoped>
.project-panel-wide {
  max-width: 540px;
  max-height: 88vh;
  overflow-y: auto;
}
.mode-switch {
  margin-top: 6px;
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
.template-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 8px;
  margin-top: 6px;
}
.template-card {
  display: grid;
  gap: 3px;
  text-align: left;
  padding: 9px 11px;
  border-radius: 11px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  cursor: pointer;
}
.template-card strong {
  font-size: 13px;
}
.template-card small {
  font-size: 11.5px;
  color: var(--muted);
  line-height: 1.35;
}
.template-card.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.color-swatch-row {
  display: flex;
  flex-wrap: wrap;
  gap: 7px;
  margin-top: 6px;
}
.color-swatch {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 10px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.color-swatch i {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--swatch);
}
.color-swatch.selected {
  border-color: var(--swatch);
  background: color-mix(in srgb, var(--swatch) 14%, var(--surface));
  font-weight: 600;
}
.date-pair {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
}
</style>
