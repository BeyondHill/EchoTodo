<script setup lang="ts">
import { computed, ref } from 'vue';
import type { Task, TaskStatus, Workspace } from '../domain/model.ts';
import { projectKanbanColumns } from '../domain/projects.ts';
import UiIcon from './UiIcon.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const { tx } = useWorkspaceI18n();

const props = defineProps<{
  projectId: string;
  state: Workspace;
  today: string;
  saving: boolean;
}>();

const emit = defineEmits<{
  moveStatus: [task: Task, status: TaskStatus];
  edit: [task: Task];
  quickAdd: [status: TaskStatus];
}>();

const cols = computed(() => projectKanbanColumns(props.state.tasks, props.projectId));
const stageNameById = computed(() => {
  const m = new Map<string, string>();
  for (const t of props.state.tasks) {
    if (t.kind === 'stage') m.set(t.id, t.title);
  }
  return m;
});

const dragTaskId = ref<string | null>(null);
const dragOverCol = ref<TaskStatus | null>(null);

const columnDefs = computed<{ id: TaskStatus; title: string; hint: string }[]>(() => [
  { id: 'todo', title: tx('待办', 'To Do', '未着手', '할 일'), hint: tx('还没开始的步骤', 'Not started yet', 'これから着手する項目', '아직 시작 전인 단계') },
  { id: 'doing', title: tx('进行中', 'In Progress', '進行中', '진행 중'), hint: tx('正在推进的事', 'Currently working on', '現在進めている項目', '현재 진행 중인 항목') },
  { id: 'done', title: tx('已完成', 'Done', '完了', '완료'), hint: tx('已经落地的回响', 'Completed steps', '完了した項目', '마무리된 항목') },
]);

function tasksFor(status: TaskStatus): Task[] {
  return cols.value[status];
}

function onDragStart(task: Task, e: DragEvent) {
  if (props.saving) return;
  dragTaskId.value = task.id;
  e.dataTransfer?.setData('text/plain', task.id);
}

function onDrop(target: TaskStatus) {
  const id = dragTaskId.value;
  dragTaskId.value = null;
  dragOverCol.value = null;
  if (!id || props.saving) return;
  const task = props.state.tasks.find((t) => t.id === id);
  if (!task || task.status === target) return;
  emit('moveStatus', task, target);
}

function isOverdue(task: Task): boolean {
  return task.status !== 'done' && !!task.dueOn && task.dueOn < props.today;
}
</script>

<template>
  <div class="kanban-board" role="region" :aria-label="tx('项目看板', 'Project Kanban', 'プロジェクトカンバン', '프로젝트 칸반')">
    <section
      v-for="col in columnDefs"
      :key="col.id"
      class="kanban-col surface"
      :class="['col-' + col.id, { 'drag-over': dragOverCol === col.id }]"
      @dragover.prevent="dragOverCol = col.id"
      @dragleave="dragOverCol === col.id && (dragOverCol = null)"
      @drop.prevent="onDrop(col.id)"
    >
      <header class="kanban-col-head">
        <div class="kanban-col-title">
          <i class="col-dot"></i>
          <h3>{{ col.title }}</h3>
          <span class="col-count">{{ tasksFor(col.id).length }}</span>
        </div>
        <button
          v-if="col.id !== 'done'"
          type="button"
          class="plain-icon"
          :aria-label="tx(`在${col.title}中添加任务`, `Add task to ${col.title}`, `${col.title}にタスクを追加`, `${col.title}에 할 일 추가`)"
          :disabled="saving"
          @click="emit('quickAdd', col.id)"
        >
          <UiIcon name="plus" />
        </button>
      </header>

      <div class="kanban-cards">
        <p v-if="!tasksFor(col.id).length" class="kanban-empty muted">{{ col.hint }}</p>
        <article
          v-for="task in tasksFor(col.id)"
          :key="task.id"
          class="kanban-card"
          :class="{ done: task.status === 'done', overdue: isOverdue(task) }"
          :draggable="!saving"
          @dragstart="onDragStart(task, $event)"
          @dragend="dragTaskId = null; dragOverCol = null"
        >
          <div class="kanban-card-top">
            <button type="button" class="kanban-card-title" @click="emit('edit', task)">
              <span v-if="task.important" class="star-flag" :aria-label="tx('重要', 'Priority', '重要', '중요')">★</span>
              {{ task.title }}
            </button>
          </div>
          <div class="kanban-card-tags">
            <span v-if="task.parentId && stageNameById.get(task.parentId)" class="stage-tag">
              {{ stageNameById.get(task.parentId) }}
            </span>
            <span v-else-if="task.kind === 'stage'" class="stage-tag">{{ tx('阶段', 'Stage', 'フェーズ', '단계') }}</span>
            <span v-if="task.dueOn" class="due-tag" :class="{ overdue: isOverdue(task) }">
              {{ isOverdue(task) ? tx('逾期 · ', 'Overdue · ', '超過 · ', '지연 · ') : tx('截止 ', 'Due ', '期限 ', '마감 ') }}{{ task.dueOn.slice(5) }}
            </span>
            <span v-else-if="task.scheduledOn" class="due-tag">
              {{ tx(`安排 ${task.scheduledOn.slice(5)}`, `Scheduled ${task.scheduledOn.slice(5)}`, `予定 ${task.scheduledOn.slice(5)}`, `예정 ${task.scheduledOn.slice(5)}`) }}
            </span>
          </div>
          <div class="kanban-card-actions">
            <button
              v-if="col.id !== 'todo'"
              type="button"
              class="mini-move"
              :disabled="saving"
              @click="emit('moveStatus', task, 'todo')"
            >
              {{ tx('退回待办', 'To Do', '未着手へ', '할 일로') }}
            </button>
            <button
              v-if="col.id !== 'doing'"
              type="button"
              class="mini-move"
              :disabled="saving"
              @click="emit('moveStatus', task, 'doing')"
            >
              {{ tx('进行中', 'Doing', '進行中へ', '진행 중') }}
            </button>
            <button
              v-if="col.id !== 'done'"
              type="button"
              class="mini-move primary"
              :disabled="saving"
              @click="emit('moveStatus', task, 'done')"
            >
              {{ tx('完成 ✓', 'Done ✓', '完了 ✓', '완료 ✓') }}
            </button>
          </div>
        </article>
      </div>
    </section>
  </div>
</template>

<style scoped>
.kanban-board {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
  align-items: start;
}
@media (max-width: 860px) {
  .kanban-board {
    grid-template-columns: 1fr;
  }
}
.kanban-col {
  padding: 14px;
  display: grid;
  gap: 10px;
  min-height: 220px;
  transition: border-color 0.15s ease, background 0.15s ease;
}
.kanban-col.drag-over {
  border-color: var(--accent);
  background: color-mix(in srgb, var(--accent-soft) 50%, var(--surface));
}
.kanban-col-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}
.kanban-col-title {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.kanban-col-title h3 {
  margin: 0;
  font-size: 14.5px;
  font-weight: 700;
}
.col-dot {
  width: 8px;
  height: 8px;
  border-radius: 999px;
  background: var(--muted);
}
.col-doing .col-dot {
  background: var(--accent);
}
.col-done .col-dot {
  background: #5d8768;
}
.col-count {
  font-size: 12px;
  color: var(--muted);
  padding: 1px 8px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
}
.kanban-cards {
  display: grid;
  gap: 9px;
}
.kanban-empty {
  margin: 14px 0;
  text-align: center;
  font-size: 12.5px;
}
.kanban-card {
  padding: 11px 12px;
  border-radius: 12px;
  border: 1px solid var(--line);
  background: var(--page);
  display: grid;
  gap: 7px;
  cursor: grab;
  transition: transform 0.12s ease, border-color 0.15s ease;
}
.kanban-card:hover {
  border-color: color-mix(in srgb, var(--accent) 45%, var(--line));
}
.kanban-card.overdue {
  border-color: color-mix(in srgb, #c06a4b 55%, var(--line));
}
.kanban-card.done {
  opacity: 0.78;
}
.kanban-card-title {
  border: 0;
  background: transparent;
  padding: 0;
  text-align: left;
  color: var(--ink);
  font: inherit;
  font-size: 13.5px;
  font-weight: 600;
  line-height: 1.45;
  cursor: pointer;
}
.kanban-card.done .kanban-card-title {
  text-decoration: line-through;
  color: var(--muted);
}
.star-flag {
  color: #c68a38;
  margin-right: 4px;
}
.kanban-card-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.stage-tag,
.due-tag {
  font-size: 11px;
  padding: 2px 7px;
  border-radius: 999px;
  background: var(--surface);
  border: 1px solid var(--line);
  color: var(--muted);
}
.due-tag.overdue {
  color: #c06a4b;
  border-color: color-mix(in srgb, #c06a4b 45%, transparent);
  background: color-mix(in srgb, #c06a4b 10%, transparent);
  font-weight: 600;
}
.kanban-card-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  padding-top: 2px;
}
.mini-move {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  border-radius: 8px;
  padding: 3px 8px;
  font: inherit;
  font-size: 11.5px;
  cursor: pointer;
}
.mini-move:hover {
  color: var(--ink);
  border-color: var(--accent);
}
.mini-move.primary {
  border-color: color-mix(in srgb, var(--accent) 40%, var(--line));
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
</style>
