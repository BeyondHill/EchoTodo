<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue';
import type { Task } from '../domain/model.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import UiIcon from './UiIcon.vue';

const props=defineProps<{task:Task;position:{x:number;y:number};today:string;tomorrow:string;actionable:boolean;quadrant?:TaskQuadrant;saving:boolean}>();
const emit=defineEmits<{close:[];edit:[task:Task];activity:[task:Task];schedule:[task:Task,offset:0|1];child:[task:Task];move:[task:Task,q:TaskQuadrant]}>();
const dialog=useDialogFocus();
const style=ref({});
const labels={do:'重要且紧急',plan:'重要不紧急',handle:'紧急不重要',defer:'不重要不紧急'};
function place() {
  if(!dialog.value) return;
  const {width,height}=dialog.value.getBoundingClientRect();
  const left=Math.max(10, Math.min(props.position.x-width, innerWidth-width-10));
  const top=Math.max(10, Math.min(props.position.y, innerHeight-height-10));
  style.value={left:left+'px',top:top+'px'};
}
function run(action:()=>void) {
  if(!props.saving) action();
  emit('close');
}
onMounted(()=>{place();window.addEventListener('resize',place);});
onUnmounted(()=>window.removeEventListener('resize',place));
</script>
<template>
  <Teleport to="body">
    <div class="action-layer" @click.self="emit('close')" @contextmenu.prevent="emit('close')" @keydown.esc="emit('close')">
      <section ref="dialog" role="dialog" aria-modal="true" aria-label="任务操作" class="action-menu" :style="style">
        <header><strong class="truncate">{{task.title}}</strong><button aria-label="关闭菜单" class="plain-icon" @click="emit('close')"><UiIcon name="close"/></button></header>
        <template v-if="actionable && !isDateRange(task)">
          <button v-if="task.scheduledOn!==today" @click="run(()=>emit('schedule',task,0))"><UiIcon name="today"/>安排到今天</button>
          <button v-if="task.scheduledOn!==tomorrow" @click="run(()=>emit('schedule',task,1))"><UiIcon name="next"/>移到明天</button>
        </template>
        <button @click="run(()=>emit('edit',task))"><UiIcon name="edit"/>编辑任务与日期</button>
        <template v-if="actionable">
          <button @click="run(()=>emit('activity',task))"><UiIcon name="play"/>{{task.status==='doing'?'回到待办':'开始任务'}}</button>
          <RouterLink :to="{path:'/focus',query:{task:task.id}}" @click="emit('close')"><UiIcon name="focus"/>专注计时</RouterLink>
        </template>
        <button v-if="task.kind==='stage'" @click="run(()=>emit('child',task))"><UiIcon name="plus"/>添加子任务</button>
        <template v-if="quadrant">
          <h3>移动到其他象限</h3>
          <button v-for="(label,key) in labels" :key="key" :disabled="key===quadrant" @click="run(()=>emit('move',task,key))"><UiIcon name="grid"/>{{label}}</button>
        </template>
      </section>
    </div>
  </Teleport>
</template>
