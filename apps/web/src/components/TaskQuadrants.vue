<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import type { Task, Workspace } from '../domain/model.ts';
import { groupTasksByQuadrant } from '../domain/views.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import TaskList from './TaskList.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = defineProps<{ tasks: Task[]; state: Workspace; saving: boolean; today: string; tomorrow: string }>();
const emit = defineEmits<{
  edit: [task: Task];
  toggle: [task: Task];
  child: [task: Task];
  schedule: [task: Task, offset: 0 | 1];
  activity: [task: Task];
  move: [task: Task, quadrant: TaskQuadrant];
}>();

const { tx, quadrantMap } = useWorkspaceI18n();
const groups = computed(() => groupTasksByQuadrant(props.tasks));
const draggingId = ref<string | null>(null);
const dropTarget = ref<TaskQuadrant | null>(null);
function clearDrag() {
  draggingId.value = null;
  dropTarget.value = null;
}
watch(
  () => props.saving,
  (saving) => {
    if (saving) clearDrag();
  },
);
function dragOver(event: DragEvent, quadrant: TaskQuadrant) {
  if (props.saving || !draggingId.value) return;
  event.preventDefault();
  if (event.dataTransfer) event.dataTransfer.dropEffect = 'move';
  dropTarget.value = quadrant;
}
function dragLeave(event: DragEvent) {
  if (event.relatedTarget instanceof Node && (event.currentTarget as HTMLElement).contains(event.relatedTarget)) return;
  dropTarget.value = null;
}
function drop(event: DragEvent, quadrant: TaskQuadrant) {
  if (props.saving || !draggingId.value) return;
  event.preventDefault();
  const task = props.tasks.find((t) => t.id === draggingId.value);
  clearDrag();
  if (task && !groups.value[quadrant].some((item) => item.id === task.id)) emit('move', task, quadrant);
}
const quadrants = computed<{ key: TaskQuadrant; title: string; hint: string }[]>(() =>
  (['do', 'plan', 'handle', 'defer'] as const).map((key) => ({
    key,
    title: quadrantMap.value[key].title,
    hint: quadrantMap.value[key].hint,
  })),
);
</script>

<template>
  <div class="task-quadrants" :aria-label="tx('任务四象限', 'Eisenhower Matrix', '4象限マトリクス', '4사분면 매트릭스')">
    <section
      v-for="(quadrant, index) in quadrants"
      :key="quadrant.key"
      class="quadrant-paper"
      :class="[`quadrant-${quadrant.key}`, { 'is-drop-target': dropTarget === quadrant.key, 'can-drop': !!draggingId && !saving }]"
      :aria-label="quadrant.title"
      @dragover="dragOver($event, quadrant.key)"
      @dragleave="dragLeave"
      @drop="drop($event, quadrant.key)"
    >
      <header class="quadrant-heading">
        <svg class="quadrant-mark" viewBox="0 0 32 32" aria-hidden="true">
          <g :transform="'translate(' + (index % 2) * 13 + ' ' + (index > 1 ? 13 : 0) + ')'">
            <path class="quadrant-tint" d="M4 3.7 16.6 3l-.7 13.6L3 16z" />
            <path class="quadrant-hatch" d="M4 8.7 8 5M4.8 13.1 13.5 5 7 15l8-7-3.9 6.8 4.6-3.6" />
          </g>
          <path d="M3.8 4.2Q17 2.8 28 3.8l.6 24.5q-10 .9-25 .1L3 14l.1-11.3M15.7 2q.7 11 .2 27.6M2.4 16.6l27-1" />
          <path opacity=".55" stroke-width=".7" d="M7 29.5 26 29M29 4q1 8 .3 15" />
        </svg>
        <div class="quadrant-label">
          <h3>
            <svg class="quadrant-underline" aria-hidden="true" viewBox="0 0 100 12" preserveAspectRatio="none">
              <path d="M1 4Q32 2 97 2L96 4 100 8Q42 8.2 3 11L5 9 0 8Z" />
              <path d="M8 2Q47 0 89 1L86 2 8 4Z" opacity=".6" />
            </svg>
            {{ quadrant.title }}
          </h3>
          <p class="quadrant-hint">{{ quadrant.hint }}</p>
        </div>
        <span>{{ groups[quadrant.key].length }}</span>
      </header>
      <TaskList
        v-if="groups[quadrant.key].length"
        :tasks="groups[quadrant.key]"
        :state="state"
        :saving="saving"
        :today="today"
        :tomorrow="tomorrow"
        :draggable="true"
        :dragging-id="draggingId"
        :quadrant="quadrant.key"
        @dragstart="(task) => (draggingId = task.id)"
        @dragend="clearDrag"
        @move="(task, target) => $emit('move', task, target)"
        @edit="(task) => $emit('edit', task)"
        @toggle="(task) => $emit('toggle', task)"
        @schedule="(task, offset) => $emit('schedule', task, offset)"
        @activity="(task) => $emit('activity', task)"
        @child="(task) => $emit('child', task)"
      />
      <p v-else class="quadrant-empty">
        {{ draggingId ? tx('松开移到这里', 'Drop here', 'ここにドロップ', '여기에 놓기') : tx('暂无任务', 'No tasks', 'タスクなし', '할 일 없음') }}
      </p>
    </section>
  </div>
</template>
