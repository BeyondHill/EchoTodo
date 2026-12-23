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
import { useTeams } from '../state/useTeams.ts';
import UiIcon from './UiIcon.vue';

const props = defineProps<{
  detail: TeamDetail;
  today: string;
  myUserId: string;
  initialProjectId?: string;
}>();

const teams = useTeams();

const statusLabels: Record<TeamProjectStatus, string> = {
  active: '进行中',
  paused: '暂歇',
  completed: '已完成',
  archived: '已归档',
};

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
    const name = t.assigneeName ?? '待认领';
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
  if (!window.confirm(`确认删除协作项目「${project.title}」？关联的任务会保留在小队共享任务中。`)) return;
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
        <span class="muted">和小队成员一起推进长期项目，用 3 列看板协作分工</span>
        <button class="button secondary" :disabled="teams.busy" @click="openCreateProject">
          <UiIcon name="plus" /><span>新建协作项目</span>
        </button>
      </div>

      <p v-if="!detail.projects.length" class="surface empty-card muted">
        小队还没有协作项目。新建一个项目（支持套用模板），把目标拆成大家可认领的任务吧。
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
            <span v-if="proj.dueOn" class="muted tp-due">截止 {{ proj.dueOn.slice(5) }}</span>
          </div>
          <h3>{{ proj.title }}</h3>
          <p v-if="proj.description" class="muted tp-desc">{{ proj.description }}</p>
          <div class="tp-stats muted">
            <span>{{ proj.doneTasks }} / {{ proj.totalTasks }} 完成</span>
            <span v-if="proj.doingTasks">{{ proj.doingTasks }} 进行中</span>
            <span v-if="proj.overdueTasks" class="overdue-text">{{ proj.overdueTasks }} 逾期</span>
          </div>
          <progress :max="proj.totalTasks || 1" :value="proj.doneTasks"></progress>
          <div class="tp-card-actions" @click.stop>
            <button type="button" class="text-button" @click="selectedProjectId = proj.id">进入看板</button>
            <button type="button" class="text-button" @click="openEditProject(proj)">编辑</button>
            <button
              v-if="detail.team.myRole === 'owner' || proj.createdBy === myUserId"
              type="button"
              class="text-button danger-text"
              :disabled="teams.busy"
              @click="confirmDeleteProject(proj)"
            >
              删除
            </button>
          </div>
        </article>
      </div>
    </template>

    <template v-else>
      <div class="surface tp-detail-head" :style="{ '--proj-accent': projectColorHex(activeProject.color) }">
        <div class="tp-detail-top">
          <button type="button" class="text-button" @click="selectedProjectId = null">← 返回项目列表</button>
          <div class="tp-detail-actions">
            <button type="button" class="button secondary" @click="copyTeamInviteCode">
              👥 邀请成员 · {{ detail.team.inviteCode }}（{{ copiedInvite ? '已复制' : '复制' }}）
            </button>
            <button type="button" class="button secondary" :disabled="teams.busy" @click="openEditProject(activeProject)">
              项目设置
            </button>
            <button
              v-if="detail.team.myRole === 'owner' || activeProject.createdBy === myUserId"
              type="button"
              class="text-button danger-text"
              :disabled="teams.busy"
              @click="confirmDeleteProject(activeProject)"
            >
              删除项目
            </button>
          </div>
        </div>
        <div class="tp-detail-title">
          <span class="tp-status">{{ statusLabels[activeProject.status] }}</span>
          <h2>{{ activeProject.title }}</h2>
        </div>
        <p v-if="activeProject.description" class="muted tp-detail-desc">{{ activeProject.description }}</p>
        <div class="tp-detail-meta muted">
          <span>进度 {{ activeProject.doneTasks }} / {{ activeProject.totalTasks }}</span>
          <span v-if="activeProject.doingTasks">进行中 {{ activeProject.doingTasks }}</span>
          <span v-if="activeProject.overdueTasks" class="overdue-text">逾期 {{ activeProject.overdueTasks }}</span>
          <span v-if="activeProject.startOn || activeProject.dueOn">
            时间 {{ activeProject.startOn ?? '未定' }} → {{ activeProject.dueOn ?? '未定' }}
          </span>
        </div>
        <div v-if="memberWorkload.length" class="workload-row">
          <span v-for="w in memberWorkload" :key="w.name" class="workload-chip">
            {{ w.name }}：{{ w.active }} 待办 · {{ w.done }} 已完
          </span>
        </div>
      </div>

      <form class="surface tp-add-task" @submit.prevent="submitProjectTask">
        <input
          v-model="newTaskTitle"
          type="text"
          maxlength="200"
          placeholder="给这个协作项目添加一件任务…"
          :disabled="teams.busy"
        />
        <input
          v-model="newTaskStage"
          type="text"
          maxlength="60"
          class="stage-input"
          placeholder="阶段标签（可选）"
          :disabled="teams.busy"
        />
        <input v-model="newTaskDue" type="date" class="date-input" aria-label="截止日期" :disabled="teams.busy" />
        <label class="claim-toggle">
          <input v-model="newTaskAssignMe" type="checkbox" />
          <span>我来认领</span>
        </label>
        <button type="submit" class="button" :disabled="teams.busy || !newTaskTitle.trim()">添加</button>
      </form>

      <div v-if="stageOptions.length" class="stage-filter-row">
        <button
          type="button"
          class="stage-pill"
          :class="{ active: stageFilter === 'all' }"
          @click="stageFilter = 'all'"
        >
          全部阶段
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
            { id: 'todo' as TeamTaskStatus, label: '待办', items: kanbanCols.todo },
            { id: 'doing' as TeamTaskStatus, label: '进行中', items: kanbanCols.doing },
            { id: 'done' as TeamTaskStatus, label: '已完成', items: kanbanCols.done },
          ]"
          :key="col.id"
          class="surface team-kanban-col"
        >
          <header class="tk-col-head">
            <strong>{{ col.label }}</strong>
            <span class="muted">{{ col.items.length }}</span>
          </header>
          <p v-if="!col.items.length" class="muted tk-empty">暂无任务</p>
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
              <span v-else class="tk-tag">未认领</span>
              <span v-if="task.dueOn" class="tk-tag" :class="{ overdue: isOverdue(task) }">
                截止 {{ task.dueOn.slice(5) }}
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
                {{ task.assigneeUserId === myUserId ? '取消认领' : '我来认领' }}
              </button>
              <button
                v-if="col.id !== 'todo'"
                type="button"
                class="mini-btn"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'todo')"
              >
                待办
              </button>
              <button
                v-if="col.id !== 'doing'"
                type="button"
                class="mini-btn"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'doing')"
              >
                进行中
              </button>
              <button
                v-if="col.id !== 'done'"
                type="button"
                class="mini-btn primary"
                :disabled="teams.busy"
                @click="moveTaskStatus(task, 'done')"
              >
                完成 ✓
              </button>
              <button
                v-if="detail.team.myRole === 'owner' || task.createdBy === myUserId"
                type="button"
                class="mini-btn danger-text"
                :disabled="teams.busy"
                @click="teams.deleteTask(detail.team.id, task.id, today)"
              >
                删
              </button>
            </div>
          </article>
        </section>
      </div>

      <section class="surface tp-notes-box">
        <div class="tp-notes-head">
          <strong>项目备忘 & 协作复盘</strong>
          <button
            type="button"
            class="button secondary"
            :disabled="teams.busy || notesDraft === activeProject.notes"
            @click="saveNotes"
          >
            保存备忘
          </button>
        </div>
        <textarea
          v-model="notesDraft"
          rows="3"
          maxlength="10000"
          placeholder="记录共同约定、会议纪要、资源链接或结项感想…"
          :disabled="teams.busy"
        ></textarea>
      </section>
    </template>

    <div v-if="projectModalOpen" class="dialog-backdrop" @click.self="projectModalOpen = false">
      <div class="surface modal-card tp-modal" role="dialog" aria-modal="true">
        <h2>{{ editingProject ? '编辑协作项目' : '新建小队协作项目' }}</h2>
        <form class="modal-form" @submit.prevent="submitProject">
          <div v-if="!editingProject" class="field">
            <span>选择模板（可选）</span>
            <div class="tp-tpl-grid">
              <button
                v-for="tpl in PROJECT_TEMPLATES"
                :key="tpl.id"
                type="button"
                class="tp-tpl-card"
                :class="{ selected: pTemplate === tpl.id }"
                @click="pickTemplate(tpl.id)"
              >
                <strong>{{ tpl.name }}</strong>
                <small>{{ tpl.summary }}</small>
              </button>
            </div>
          </div>
          <label class="field">
            <span>项目名称</span>
            <input v-model="pTitle" maxlength="120" required placeholder="例如：秋季露营筹备、v2.0 联合上线" />
          </label>
          <label class="field">
            <span>项目说明（可选）</span>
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
              {{ c.label }}
            </button>
          </div>
          <div class="tp-date-row">
            <label class="field">
              <span>开始日期</span>
              <input v-model="pStartOn" type="date" />
            </label>
            <label class="field">
              <span>目标截止</span>
              <input v-model="pDueOn" type="date" />
            </label>
          </div>
          <label v-if="editingProject" class="field">
            <span>项目状态</span>
            <select v-model="pStatus">
              <option value="active">进行中</option>
              <option value="paused">暂歇</option>
              <option value="completed">已完成</option>
              <option value="archived">已归档</option>
            </select>
          </label>
          <label class="field">
            <span>项目备忘（可选）</span>
            <textarea v-model="pNotes" rows="2" maxlength="10000"></textarea>
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="projectModalOpen = false">取消</button>
            <button type="submit" class="button" :disabled="teams.busy">保存</button>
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
