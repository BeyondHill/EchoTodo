<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import type { HabitColor } from '../domain/model.ts';
import type { TeamDetail, TeamProject, TeamProjectStatus, TeamTask, TeamTaskStatus } from '../domain/teams.ts';
import {
  PROJECT_COLORS,
  PROJECT_TEMPLATES,
  projectColorHex,
  templateInitialTeamTasks,
} from '../domain/projects.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useTeams } from '../state/useTeams.ts';
import UiIcon from './UiIcon.vue';

const props = defineProps<{
  detail: TeamDetail;
  today: string;
  myUserId: string;
  initialProjectId?: string;
}>();

const teams = useTeams();
const { tx, projectStatusMap, projectColorLabelsMap, projectTemplatesMap } = useWorkspaceI18n();

const statusLabels = computed(() => projectStatusMap.value);

const selectedProjectId = ref<string | null>(props.initialProjectId ?? null);
const stageFilter = ref<string>('all');

watch(
  () => [props.detail.team.id, props.initialProjectId] as const,
  ([, initId]) => {
    if (initId && props.detail.projects.some((p) => p.id === initId)) {
      selectedProjectId.value = initId;
      stageFilter.value = 'all';
    } else if (selectedProjectId.value && !props.detail.projects.some((p) => p.id === selectedProjectId.value)) {
      selectedProjectId.value = null;
      stageFilter.value = 'all';
    }
  },
  { immediate: true },
);

const activeProject = computed<TeamProject | null>(
  () => props.detail.projects.find((p) => p.id === selectedProjectId.value) ?? null,
);

const projectTasks = computed(() => {
  if (!activeProject.value) return [];
  return props.detail.tasks.filter((t) => t.projectId === activeProject.value!.id);
});

const stageOptions = computed(() => {
  const set = new Set<string>();
  for (const t of projectTasks.value) {
    if (t.stageTitle.trim()) set.add(t.stageTitle.trim());
  }
  return [...set];
});

const filteredTasks = computed(() => {
  if (stageFilter.value === 'all') return projectTasks.value;
  return projectTasks.value.filter((t) => t.stageTitle.trim() === stageFilter.value);
});

const kanbanCols = computed(() => ({
  todo: filteredTasks.value.filter((t) => t.status === 'todo'),
  doing: filteredTasks.value.filter((t) => t.status === 'doing'),
  done: filteredTasks.value.filter((t) => t.status === 'done'),
}));

const memberWorkload = computed(() => {
  const map = new Map<string, { name: string; active: number; done: number }>();
  for (const t of projectTasks.value) {
    const key = t.assigneeUserId ?? 'unassigned';
    const name = t.assigneeName ?? tx('待认领', 'Unclaimed', '未担当', '미지정');
    const cur = map.get(key) ?? { name, active: 0, done: 0 };
    if (t.status === 'done') cur.done++;
    else cur.active++;
    map.set(key, cur);
  }
  return [...map.values()];
});

// Project create/edit modal
const projectModalOpen = ref(false);
const editingProject = ref<TeamProject | null>(null);
const pTitle = ref('');
const pDesc = ref('');
const pColor = ref<HabitColor>('ocean');
const pStatus = ref<TeamProjectStatus>('active');
const pStartOn = ref('');
const pDueOn = ref('');
const pNotes = ref('');
const pTemplate = ref('blank');

function openCreateProject() {
  editingProject.value = null;
  pTitle.value = '';
  pDesc.value = '';
  pColor.value = 'ocean';
  pStatus.value = 'active';
  pStartOn.value = '';
  pDueOn.value = '';
  pNotes.value = '';
  pTemplate.value = 'blank';
  projectModalOpen.value = true;
}

function openEditProject(project: TeamProject) {
  editingProject.value = project;
  pTitle.value = project.title;
  pDesc.value = project.description;
  pColor.value = project.color;
  pStatus.value = project.status;
  pStartOn.value = project.startOn ?? '';
  pDueOn.value = project.dueOn ?? '';
  pNotes.value = project.notes;
  pTemplate.value = 'blank';
  projectModalOpen.value = true;
}

function pickTemplate(id: string) {
  pTemplate.value = id;
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === id);
  if (tpl && !editingProject.value) pColor.value = tpl.defaultColor;
}

async function submitProject() {
  const teamId = props.detail.team.id;
  if (!pTitle.value.trim()) return;
  if (editingProject.value) {
    const ok = await teams.updateProject(
      teamId,
      editingProject.value.id,
      {
        title: pTitle.value,
        description: pDesc.value,
        color: pColor.value,
        status: pStatus.value,
        ...(pStartOn.value ? { startOn: pStartOn.value } : { clearStartOn: true }),
        ...(pDueOn.value ? { dueOn: pDueOn.value } : { clearDueOn: true }),
        notes: pNotes.value,
      },
      props.today,
    );
    if (ok) projectModalOpen.value = false;
  } else {
    const initialTasks = templateInitialTeamTasks(pTemplate.value);
    const ok = await teams.createProject(
      teamId,
      {
        title: pTitle.value,
        description: pDesc.value,
        color: pColor.value,
        startOn: pStartOn.value || null,
        dueOn: pDueOn.value || null,
        notes: pNotes.value,
        initialTasks,
      },
      props.today,
    );
    if (ok) {
      projectModalOpen.value = false;
      const latest = teams.activeTeam?.projects[0];
      if (latest) selectedProjectId.value = latest.id;
    }
  }
}

async function confirmDeleteProject(project: TeamProject) {
  if (!window.confirm(tx(`确认删除协作项目「${project.title}」？关联的任务会保留在小队共享任务中。`, `Delete squad project “${project.title}”? Linked tasks will remain in your squad’s shared tasks.`, `共同プロジェクト「${project.title}」を削除しますか？関連タスクは小隊の共有タスクに残ります。`, `협업 프로젝트 「${project.title}」을(를) 삭제할까요? 연결된 할 일은 소대 공동 할 일에 유지됩니다.`))) return;
  const ok = await teams.deleteProject(props.detail.team.id, project.id, props.today);
  if (ok && selectedProjectId.value === project.id) {
    selectedProjectId.value = null;
  }
}

// Inline add task to active team project
const newTaskTitle = ref('');
const newTaskStage = ref('');
const newTaskDue = ref('');
const newTaskAssignMe = ref(false);

async function submitProjectTask() {
  if (!activeProject.value || !newTaskTitle.value.trim()) return;
  const ok = await teams.createTask(
    props.detail.team.id,
    {
      projectId: activeProject.value.id,
      title: newTaskTitle.value,
      stageTitle: newTaskStage.value.trim(),
      dueOn: newTaskDue.value || null,
      assignToMe: newTaskAssignMe.value,
    },
    props.today,
  );
  if (ok) {
    newTaskTitle.value = '';
    newTaskDue.value = '';
  }
}

async function moveTaskStatus(task: TeamTask, status: TeamTaskStatus) {
  await teams.updateTask(props.detail.team.id, task.id, { status }, props.today);
}

async function toggleClaim(task: TeamTask) {
  const isMine = task.assigneeUserId === props.myUserId;
  await teams.updateTask(
    props.detail.team.id,
    task.id,
    isMine ? { unclaim: true } : { claim: true },
    props.today,
  );
}

function isOverdue(task: TeamTask): boolean {
  return task.status !== 'done' && !!task.dueOn && task.dueOn < props.today;
}

const notesDraft = ref('');
watch(
  activeProject,
  (proj) => {
    notesDraft.value = proj?.notes ?? '';
  },
  { immediate: true },
);

const copiedInvite = ref(false);
async function copyTeamInviteCode() {
  try {
    await navigator.clipboard.writeText(props.detail.team.inviteCode);
    copiedInvite.value = true;
    setTimeout(() => {
      copiedInvite.value = false;
    }, 2000);
  } catch {
    /* ignore clipboard permission */
  }
}

async function saveNotes() {
  if (!activeProject.value) return;
  await teams.updateProject(props.detail.team.id, activeProject.value.id, { notes: notesDraft.value }, props.today);
}
</script>

<template>
  <section class="team-projects-wrap">
    <template v-if="!activeProject">
      <div class="section-bar">
        <span class="muted">{{ tx('和小队成员一起推进长期项目，用 3 列看板协作分工', 'Advance long-term goals with your squad on a shared 3-column Kanban board', '小隊メンバーと3列カンバンで長期プロジェクトを分担・進行します', '소대 멤버들과 3열 칸반 보드로 장기 프로젝트를 함께 분담하고 진행합니다') }}</span>
        <button class="button secondary" :disabled="teams.busy" @click="openCreateProject">
          <UiIcon name="plus" /><span>{{ tx('新建协作项目', 'New Squad Project', '共同プロジェクトを作成', '새 협업 프로젝트') }}</span>
        </button>
      </div>

      <p v-if="!detail.projects.length" class="surface empty-card muted">
        {{ tx('小队还没有协作项目。新建一个项目（支持套用模板），把目标拆成大家可认领的任务吧。', 'No squad projects yet. Create one (templates supported) and break your goal into claimable tasks.', 'まだ共同プロジェクトがありません。テンプレートから作成して、みんなが担当できるタスクに分けましょう。', '아직 협업 프로젝트가 없습니다. 템플릿으로 새 프로젝트를 만들고 멤버들이 맡을 수 있는 할 일로 나누어 보세요.') }}
      </p>

      <div v-else class="tp-grid">
        <article
          v-for="proj in detail.projects"
          :key="proj.id"
          class="surface tp-card"
          :style="{ '--proj-accent': projectColorHex(proj.color) }"
          @click="selectedProjectId = proj.id"
        >
          <div class="tp-card-head">
            <span class="tp-status">{{ statusLabels[proj.status] }}</span>
            <span v-if="proj.dueOn" class="muted tp-due">{{ tx(`截止 ${proj.dueOn.slice(5)}`, `Due ${proj.dueOn.slice(5)}`, `期限 ${proj.dueOn.slice(5)}`, `마감 ${proj.dueOn.slice(5)}`) }}</span>
          </div>
          <h3>{{ proj.title }}</h3>
          <p v-if="proj.description" class="muted tp-desc">{{ proj.description }}</p>
          <div class="tp-stats muted">
            <span>{{ tx(`${proj.doneTasks} / ${proj.totalTasks} 完成`, `${proj.doneTasks} / ${proj.totalTasks} done`, `${proj.doneTasks} / ${proj.totalTasks} 完了`, `${proj.doneTasks} / ${proj.totalTasks} 완료`) }}</span>
            <span v-if="proj.doingTasks">{{ tx(`${proj.doingTasks} 进行中`, `${proj.doingTasks} in progress`, `${proj.doingTasks} 進行中`, `${proj.doingTasks} 진행 중`) }}</span>
            <span v-if="proj.overdueTasks" class="overdue-text">{{ tx(`${proj.overdueTasks} 逾期`, `${proj.overdueTasks} overdue`, `${proj.overdueTasks} 超過`, `${proj.overdueTasks} 지연`) }}</span>
          </div>
          <progress :max="proj.totalTasks || 1" :value="proj.doneTasks"></progress>
          <div class="tp-card-actions" @click.stop>
            <button type="button" class="text-button" @click="selectedProjectId = proj.id">{{ tx('进入看板', 'Open Board', 'カンバンを開く', '칸반 열기') }}</button>
            <button type="button" class="text-button" @click="openEditProject(proj)">{{ tx('编辑', 'Edit', '編集', '편집') }}</button>
            <button
              v-if="detail.team.myRole === 'owner' || proj.createdBy === myUserId"
              type="button"
              class="text-button danger-text"
              :disabled="teams.busy"
              @click="confirmDeleteProject(proj)"
            >
              {{ tx('删除', 'Delete', '削除', '삭제') }}
            </button>
          </div>
        </article>
      </div>
    </template>

    <template v-else>
      <div class="surface tp-detail-head" :style="{ '--proj-accent': projectColorHex(activeProject.color) }">
        <div class="tp-detail-top">
          <button type="button" class="text-button" @click="selectedProjectId = null">{{ tx('← 返回项目列表', '← Back to Projects', '← 一覧へ戻る', '← 프로젝트 목록으로') }}</button>
          <div class="tp-detail-actions">
            <button type="button" class="button secondary" @click="copyTeamInviteCode">
              {{ tx(`👥 邀请成员 · ${detail.team.inviteCode}（${copiedInvite ? '已复制' : '复制'}）`, `👥 Invite · ${detail.team.inviteCode} (${copiedInvite ? 'Copied' : 'Copy'})`, `👥 メンバー招待 · ${detail.team.inviteCode}（${copiedInvite ? 'コピー済み' : 'コピー'}）`, `👥 멤버 초대 · ${detail.team.inviteCode} (${copiedInvite ? '복사됨' : '복사'})`) }}
            </button>
            <button type="button" class="button secondary" :disabled="teams.busy" @click="openEditProject(activeProject)">
              {{ tx('项目设置', 'Project Settings', 'プロジェクト設定', '프로젝트 설정') }}
            </button>
            <button
              v-if="detail.team.myRole === 'owner' || activeProject.createdBy === myUserId"
              type="button"
              class="text-button danger-text"
              :disabled="teams.busy"
              @click="confirmDeleteProject(activeProject)"
            >
              {{ tx('删除项目', 'Delete Project', 'プロジェクトを削除', '프로젝트 삭제') }}
            </button>
          </div>
        </div>
        <div class="tp-detail-title">
          <span class="tp-status">{{ statusLabels[activeProject.status] }}</span>
          <h2>{{ activeProject.title }}</h2>
        </div>
        <p v-if="activeProject.description" class="muted tp-detail-desc">{{ activeProject.description }}</p>
        <div class="tp-detail-meta muted">
          <span>{{ tx(`进度 ${activeProject.doneTasks} / ${activeProject.totalTasks}`, `Progress ${activeProject.doneTasks} / ${activeProject.totalTasks}`, `進捗 ${activeProject.doneTasks} / ${activeProject.totalTasks}`, `진행도 ${activeProject.doneTasks} / ${activeProject.totalTasks}`) }}</span>
          <span v-if="activeProject.doingTasks">{{ tx(`进行中 ${activeProject.doingTasks}`, `${activeProject.doingTasks} in progress`, `進行中 ${activeProject.doingTasks}`, `진행 중 ${activeProject.doingTasks}`) }}</span>
          <span v-if="activeProject.overdueTasks" class="overdue-text">{{ tx(`逾期 ${activeProject.overdueTasks}`, `${activeProject.overdueTasks} overdue`, `超過 ${activeProject.overdueTasks}`, `지연 ${activeProject.overdueTasks}`) }}</span>
          <span v-if="activeProject.startOn || activeProject.dueOn">
            {{ tx(`时间 ${activeProject.startOn ?? '未定'} → ${activeProject.dueOn ?? '未定'}`, `Timeline ${activeProject.startOn ?? 'TBD'} → ${activeProject.dueOn ?? 'TBD'}`, `期間 ${activeProject.startOn ?? '未定'} → ${activeProject.dueOn ?? '未定'}`, `기간 ${activeProject.startOn ?? '미정'} → ${activeProject.dueOn ?? '미정'}`) }}
          </span>
        </div>
        <div v-if="memberWorkload.length" class="workload-row">
          <span v-for="w in memberWorkload" :key="w.name" class="workload-chip">
            {{ tx(`${w.name}：${w.active} 待办 · ${w.done} 已完`, `${w.name}: ${w.active} open · ${w.done} done`, `${w.name}：未完 ${w.active} · 完了 ${w.done}`, `${w.name}: 진행 ${w.active} · 완료 ${w.done}`) }}
          </span>
        </div>
      </div>

      <form class="surface tp-add-task" @submit.prevent="submitProjectTask">
        <input
          v-model="newTaskTitle"
          type="text"
          maxlength="200"
          :placeholder="tx('给这个协作项目添加一件任务…', 'Add a task to this squad project…', 'この共同プロジェクトにタスクを追加…', '이 협업 프로젝트에 할 일 추가…')"
          :disabled="teams.busy"
        />
        <input
          v-model="newTaskStage"
          type="text"
          maxlength="60"
          class="stage-input"
          :placeholder="tx('阶段标签（可选）', 'Stage tag (optional)', 'フェーズ名（任意）', '단계 태그 (선택)')"
          :disabled="teams.busy"
        />
        <input v-model="newTaskDue" type="date" class="date-input" :aria-label="tx('截止日期', 'Due date', '期限日', '마감일')" :disabled="teams.busy" />
        <label class="claim-toggle">
          <input v-model="newTaskAssignMe" type="checkbox" />
          <span>{{ tx('我来认领', 'Claim for me', '自分が担当', '내가 맡기') }}</span>
        </label>
        <button type="submit" class="button" :disabled="teams.busy || !newTaskTitle.trim()">{{ tx('添加', 'Add', '追加', '추가') }}</button>
      </form>

      <div v-if="stageOptions.length" class="stage-filter-row">
        <button
          type="button"
          class="stage-pill"
          :class="{ active: stageFilter === 'all' }"
          @click="stageFilter = 'all'"
        >
          {{ tx('全部阶段', 'All Stages', 'すべてのフェーズ', '전체 단계') }}
        </button>
        <button
          v-for="st in stageOptions"
          :key="st"
          type="button"
          class="stage-pill"
          :class="{ active: stageFilter === st }"
          @click="stageFilter = st"
        >
          {{ st }}
        </button>
      </div>

      <div class="team-kanban">
        <section
          v-for="col in [
            { id: 'todo' as TeamTaskStatus, label: tx('待办', 'To Do', '未着手', '할 일'), items: kanbanCols.todo },
            { id: 'doing' as TeamTaskStatus, label: tx('进行中', 'In Progress', '進行中', '진행 중'), items: kanbanCols.doing },
            { id: 'done' as TeamTaskStatus, label: tx('已完成', 'Done', '完了', '완료'), items: kanbanCols.done },
          ]"
          :key="col.id"
          class="surface team-kanban-col"
        >
          <header class="tk-col-head">
            <strong>{{ col.label }}</strong>
            <span class="muted">{{ col.items.length }}</span>
          </header>
          <p v-if="!col.items.length" class="muted tk-empty">{{ tx('暂无任务', 'No tasks', 'タスクなし', '할 일 없음') }}</p>
          <article
            v-for="task in col.items"
            :key="task.id"
            class="tk-card"
            :class="{ done: task.status === 'done', overdue: isOverdue(task) }"
          >
            <div class="tk-title">{{ task.title }}</div>
            <div class="tk-tags">
              <span v-if="task.stageTitle" class="tk-tag">{{ task.stageTitle }}</span>
              <span v-if="task.assigneeName" class="tk-tag assignee">{{ task.assigneeName }}</span>
              <span v-else class="tk-tag">{{ tx('未认领', 'Unclaimed', '未担当', '미지정') }}</span>
              <span v-if="task.dueOn" class="tk-tag" :class="{ overdue: isOverdue(task) }">
                {{ tx(`截止 ${task.dueOn.slice(5)}`, `Due ${task.dueOn.slice(5)}`, `期限 ${task.dueOn.slice(5)}`, `마감 ${task.dueOn.slice(5)}`) }}
              </span>
            </div>
            <div class="tk-actions">
              <button
                v-if="task.status !== 'done'"
                type="button"
                class="mini-btn"
                :disabled="teams.busy"
                @click="toggleClaim(task)"
              >
                {{ task.assigneeUserId === myUserId ? tx('取消认领', 'Unclaim', '担当解除', '담당 해제') : tx('我来认领', 'Claim', '担当する', '내가 맡기') }}
              </button>
              <button
                v-if="col.id !== 'todo'"
                type="button"
                class="mini-btn"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'todo')"
              >
                {{ tx('待办', 'To Do', '未着手', '할 일') }}
              </button>
              <button
                v-if="col.id !== 'doing'"
                type="button"
                class="mini-btn"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'doing')"
              >
                {{ tx('进行中', 'Doing', '進行中', '진행 중') }}
              </button>
              <button
                v-if="col.id !== 'done'"
                type="button"
                class="mini-btn primary"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'done')"
              >
                {{ tx('完成 ✓', 'Done ✓', '完了 ✓', '완료 ✓') }}
              </button>
              <button
                v-if="detail.team.myRole === 'owner' || task.createdBy === myUserId"
                type="button"
                class="mini-btn danger-text"
                :disabled="teams.busy"
                @click="teams.deleteTask(detail.team.id, task.id, today)"
              >
                {{ tx('删', 'Del', '削除', '삭제') }}
              </button>
            </div>
          </article>
        </section>
      </div>

      <section class="surface tp-notes-box">
        <div class="tp-notes-head">
          <strong>{{ tx('项目备忘 & 协作复盘', 'Squad Project Notes & Retrospective', 'プロジェクトメモ・振り返り', '프로젝트 메모 & 협업 회고') }}</strong>
          <button
            type="button"
            class="button secondary"
            :disabled="teams.busy || notesDraft === activeProject.notes"
            @click="saveNotes"
          >
            {{ tx('保存备忘', 'Save Notes', 'メモを保存', '메모 저장') }}
          </button>
        </div>
        <textarea
          v-model="notesDraft"
          rows="3"
          maxlength="10000"
          :placeholder="tx('记录共同约定、会议纪要、资源链接或结项感想…', 'Jot down shared agreements, meeting notes, links, or retrospective thoughts…', '約束事やミーティングメモ、共有リンク、振り返りを記録…', '공동 약속, 회의록, 참고 링크나 마무리 소감을 기록하세요…')"
          :disabled="teams.busy"
        ></textarea>
      </section>
    </template>

    <div v-if="projectModalOpen" class="dialog-backdrop" @click.self="projectModalOpen = false">
      <div class="surface modal-card tp-modal" role="dialog" aria-modal="true">
        <h2>{{ editingProject ? tx('编辑协作项目', 'Edit Squad Project', '共同プロジェクトを編集', '협업 프로젝트 편집') : tx('新建小队协作项目', 'New Squad Project', '共同プロジェクトを作成', '새 소대 협업 프로젝트') }}</h2>
        <form class="modal-form" @submit.prevent="submitProject">
          <div v-if="!editingProject" class="field">
            <span>{{ tx('选择模板（可选）', 'Choose a Template (optional)', 'テンプレート（任意）', '템플릿 선택 (선택)') }}</span>
            <div class="tp-tpl-grid">
              <button
                v-for="tpl in PROJECT_TEMPLATES"
                :key="tpl.id"
                type="button"
                class="tp-tpl-card"
                :class="{ selected: pTemplate === tpl.id }"
                @click="pickTemplate(tpl.id)"
              >
                <strong>{{ projectTemplatesMap[tpl.id]?.name ?? tpl.name }}</strong>
                <small>{{ projectTemplatesMap[tpl.id]?.summary ?? tpl.summary }}</small>
              </button>
            </div>
          </div>
          <label class="field">
            <span>{{ tx('项目名称', 'Project Title', 'プロジェクト名', '프로젝트 이름') }}</span>
            <input v-model="pTitle" maxlength="120" required :placeholder="tx('例如：秋季露营筹备、v2.0 联合上线', 'e.g., Autumn Camping Trip, v2.0 Launch', '例：秋キャンプ企画、v2.0 共同リリース', '예: 가을 캠핑 준비, v2.0 공동 출시')" />
          </label>
          <label class="field">
            <span>{{ tx('项目说明（可选）', 'Description (optional)', '説明（任意）', '프로젝트 설명 (선택)') }}</span>
            <textarea v-model="pDesc" rows="2" maxlength="2000"></textarea>
          </label>
          <div class="color-row">
            <button
              v-for="c in PROJECT_COLORS"
              :key="c.id"
              type="button"
              class="color-chip"
              :class="{ selected: pColor === c.id }"
              @click="pColor = c.id"
            >
              {{ projectColorLabelsMap[c.id] ?? c.label }}
            </button>
          </div>
          <div class="tp-date-row">
            <label class="field">
              <span>{{ tx('开始日期', 'Start Date', '開始日', '시작일') }}</span>
              <input v-model="pStartOn" type="date" />
            </label>
            <label class="field">
              <span>{{ tx('目标截止', 'Target Due Date', '目標期限', '목표 마감일') }}</span>
              <input v-model="pDueOn" type="date" />
            </label>
          </div>
          <label v-if="editingProject" class="field">
            <span>{{ tx('项目状态', 'Project Status', 'プロジェクト状態', '프로젝트 상태') }}</span>
            <select v-model="pStatus">
              <option value="active">{{ statusLabels.active }}</option>
              <option value="paused">{{ statusLabels.paused }}</option>
              <option value="completed">{{ statusLabels.completed }}</option>
              <option value="archived">{{ statusLabels.archived }}</option>
            </select>
          </label>
          <label class="field">
            <span>{{ tx('项目备忘（可选）', 'Project Notes (optional)', 'プロジェクトメモ（任意）', '프로젝트 메모 (선택)') }}</span>
            <textarea v-model="pNotes" rows="2" maxlength="10000"></textarea>
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="projectModalOpen = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="teams.busy">{{ tx('保存', 'Save', '保存', '저장') }}</button>
          </div>
        </form>
      </div>
    </div>
  </section>
</template>

<style scoped>
.team-projects-wrap {
  display: grid;
  gap: 14px;
}
.section-bar {
  display: flex;
  justify-content: space-between;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
}
.empty-card {
  padding: 28px 20px;
  text-align: center;
}
.tp-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
  gap: 12px;
}
.tp-card {
  padding: 15px 16px;
  display: grid;
  gap: 7px;
  cursor: pointer;
  border-left: 4px solid var(--proj-accent, var(--accent));
}
.tp-card-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
}
.tp-status {
  font-size: 11px;
  font-weight: 700;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--proj-accent, var(--accent)) 14%, transparent);
  color: var(--proj-accent, var(--accent));
}
.tp-due {
  font-size: 12px;
}
.tp-card h3 {
  margin: 0;
  font-size: 15.5px;
}
.tp-desc {
  margin: 0;
  font-size: 12.5px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.tp-stats {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 12px;
}
.tp-card-actions {
  display: flex;
  gap: 12px;
  margin-top: 2px;
}
.overdue-text {
  color: #c06a4b;
  font-weight: 600;
}
.tp-detail-head {
  padding: 16px 18px;
  display: grid;
  gap: 8px;
  border-left: 4px solid var(--proj-accent, var(--accent));
}
.tp-detail-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 10px;
}
.tp-detail-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}
.tp-detail-title {
  display: flex;
  align-items: center;
  gap: 10px;
}
.tp-detail-title h2 {
  margin: 0;
  font-family: var(--font-journal);
}
.tp-detail-desc {
  margin: 0;
  font-size: 13.5px;
}
.tp-detail-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  font-size: 12.5px;
}
.workload-row {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.workload-chip {
  font-size: 11.5px;
  padding: 3px 9px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
}
.tp-add-task {
  padding: 12px 14px;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}
.tp-add-task input[type='text'] {
  flex: 1 1 200px;
  padding: 7px 10px;
  border-radius: 9px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 13px;
}
.tp-add-task .stage-input {
  flex: 0 1 130px;
}
.tp-add-task .date-input {
  padding: 6px 8px;
  border-radius: 9px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12.5px;
}
.claim-toggle {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  font-size: 12.5px;
}
.stage-filter-row {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.stage-pill {
  padding: 4px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.stage-pill.active {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.team-kanban {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 12px;
  align-items: start;
}
@media (max-width: 860px) {
  .team-kanban {
    grid-template-columns: 1fr;
  }
}
.team-kanban-col {
  padding: 12px;
  display: grid;
  gap: 9px;
  min-height: 180px;
}
.tk-col-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 13.5px;
}
.tk-empty {
  text-align: center;
  font-size: 12px;
  margin: 12px 0;
}
.tk-card {
  padding: 10px 11px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--page);
  display: grid;
  gap: 6px;
}
.tk-card.overdue {
  border-color: color-mix(in srgb, #c06a4b 55%, var(--line));
}
.tk-card.done {
  opacity: 0.78;
}
.tk-card.done .tk-title {
  text-decoration: line-through;
  color: var(--muted);
}
.tk-title {
  font-size: 13.5px;
  font-weight: 600;
}
.tk-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}
.tk-tag {
  font-size: 11px;
  padding: 1px 7px;
  border-radius: 999px;
  background: var(--surface);
  border: 1px solid var(--line);
  color: var(--muted);
}
.tk-tag.assignee {
  color: var(--accent);
  border-color: color-mix(in srgb, var(--accent) 35%, var(--line));
}
.tk-tag.overdue {
  color: #c06a4b;
  border-color: color-mix(in srgb, #c06a4b 45%, transparent);
}
.tk-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}
.mini-btn {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  border-radius: 7px;
  padding: 2px 7px;
  font: inherit;
  font-size: 11.5px;
  cursor: pointer;
}
.mini-btn.primary {
  background: var(--accent-soft);
  color: var(--accent);
  border-color: color-mix(in srgb, var(--accent) 40%, var(--line));
  font-weight: 600;
}
.tp-notes-box {
  padding: 14px 16px;
  display: grid;
  gap: 8px;
}
.tp-notes-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.tp-notes-box textarea {
  width: 100%;
  padding: 9px 11px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 13.5px;
  resize: vertical;
}
.tp-modal {
  max-width: 520px;
  max-height: 86vh;
  overflow-y: auto;
}
.tp-tpl-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 8px;
}
.tp-tpl-card {
  display: grid;
  gap: 3px;
  text-align: left;
  padding: 8px 10px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  cursor: pointer;
}
.tp-tpl-card strong {
  font-size: 12.5px;
}
.tp-tpl-card small {
  font-size: 11px;
  color: var(--muted);
}
.tp-tpl-card.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.tp-date-row {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
}
</style>
