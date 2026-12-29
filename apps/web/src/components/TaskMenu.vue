<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue';
import type { Task } from '../domain/model.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import UiIcon from './UiIcon.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = defineProps<{
  task: Task;
  position: { x: number; y: number };
  today: string;
  tomorrow: string;
  actionable: boolean;
  quadrant?: TaskQuadrant;
  saving: boolean;
}>();
const emit = defineEmits<{
  close: [];
  edit: [task: Task];
  activity: [task: Task];
  schedule: [task: Task, offset: 0 | 1];
  child: [task: Task];
  move: [task: Task, q: TaskQuadrant];
}>();

const { tx, quadrantMap } = useWorkspaceI18n();
const dialog = useDialogFocus();
const style = ref({});
const quadrantKeys: TaskQuadrant[] = ['do', 'plan', 'handle', 'defer'];
const labels = computed(() => quadrantMap.value);

function place() {
  if (!dialog.value) return;
  const { width, height } = dialog.value.getBoundingClientRect();
  const left = Math.max(10, Math.min(props.position.x - width, innerWidth - width - 10));
  const top = Math.max(10, Math.min(props.position.y, innerHeight - height - 10));
  style.value = { left: left + 'px', top: top + 'px' };
}
function run(action: () => void) {
  if (!props.saving) action();
  emit('close');
}
onMounted(() => {
  place();
  window.addEventListener('resize', place);
});
onUnmounted(() => window.removeEventListener('resize', place));
</script>

<template>
  <Teleport to="body">
    <div class="action-layer" @click.self="emit('close')" @contextmenu.prevent="emit('close')" @keydown.esc="emit('close')">
      <section ref="dialog" role="dialog" aria-modal="true" :aria-label="tx('任务操作', 'Task actions', 'タスク操作', '할 일 작업')" class="action-menu" :style="style">
        <header>
          <strong class="truncate">{{ task.title }}</strong>
          <button :aria-label="tx('关闭菜单', 'Close', '閉じる', '닫기')" class="plain-icon" @click="emit('close')">
            <UiIcon name="close" />
          </button>
        </header>
        <template v-if="actionable && !isDateRange(task)">
          <button v-if="task.scheduledOn !== today" @click="run(() => emit('schedule', task, 0))">
            <UiIcon name="today" />{{ tx('安排到今天', 'Schedule for Today', '今日に予定する', '오늘로 배정') }}
          </button>
          <button v-if="task.scheduledOn !== tomorrow" @click="run(() => emit('schedule', task, 1))">
            <UiIcon name="next" />{{ tx('移到明天', 'Move to Tomorrow', '明日へ移動', '내일로 이동') }}
          </button>
        </template>
        <button @click="run(() => emit('edit', task))">
          <UiIcon name="edit" />{{ tx('编辑任务与日期', 'Edit Task & Dates', 'タスクと日付を編集', '할 일 및 날짜 편집') }}
        </button>
        <template v-if="actionable">
          <button @click="run(() => emit('activity', task))">
            <UiIcon name="play" />{{ task.status === 'doing' ? tx('回到待办', 'Move back to To Do', '未着手に戻す', '할 일로 되돌리기') : tx('开始任务', 'Start Task', '進行中にする', '진행 시작') }}
          </button>
          <RouterLink :to="{ path: '/focus', query: { task: task.id } }" @click="emit('close')">
            <UiIcon name="focus" />{{ tx('专注计时', 'Start Focus Timer', 'ポモドーロ集中', '집중 타이머') }}
          </RouterLink>
        </template>
        <button v-if="task.kind === 'stage'" @click="run(() => emit('child', task))">
          <UiIcon name="plus" />{{ tx('添加子任务', 'Add Subtask', 'サブタスクを追加', '하위 할 일 추가') }}
        </button>
        <template v-if="quadrant">
          <h3>{{ tx('移动到其他象限', 'Move to Quadrant', '他の象限へ移動', '다른 사분면으로 이동') }}</h3>
          <button v-for="key in quadrantKeys" :key="key" :disabled="key === quadrant" @click="run(() => emit('move', task, key))">
            <UiIcon name="grid" />{{ labels[key].title }}
          </button>
        </template>
      </section>
    </div>
  </Teleport>
</template>
