<script setup lang="ts">
import { Dropdown } from 'tdesign-vue-next';
import type { DropdownOption } from 'tdesign-vue-next';
import type { Task, Workspace } from '../domain/model.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import { stageProgress } from '../domain/tasks.ts';
import { categoryLabels } from '../domain/activity.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
const props=defineProps<{tasks:Task[]; state:Workspace; saving:boolean; today:string; tomorrow:string;draggable?:boolean;draggingId?:string|null;quadrant?:TaskQuadrant}>();
const emit=defineEmits<{edit:[task:Task];toggle:[task:Task];child:[task:Task];schedule:[task:Task,offset:0|1];activity:[task:Task];dragstart:[task:Task];dragend:[];move:[task:Task,quadrant:TaskQuadrant]}>();
const moveOptions=[{content:'重要且紧急',value:'do'},{content:'重要不紧急',value:'plan'},{content:'紧急不重要',value:'handle'},{content:'不重要不紧急',value:'defer'}];
function startDrag(event:DragEvent,task:Task) {
  if(!props.draggable || props.saving || !event.dataTransfer) {event.preventDefault();return;}
  event.dataTransfer.effectAllowed='move';
  event.dataTransfer.setData('application/x-taskloom-task',task.id);
  emit('dragstart',task);
}
function move(task:Task,item:DropdownOption) {
  if(props.saving || item.value===props.quadrant || !moveOptions.some(option=>option.value===item.value))return;
  emit('move',task,item.value as TaskQuadrant);
}
</script>
<template>
  <div class="task-list">
    <article v-for="task in tasks" :key="task.id" class="task-row" :class="{'is-done':task.status==='done','is-stage':task.kind==='stage','is-doing':task.status==='doing','is-dragging':task.id===draggingId}" :draggable="!!draggable && !saving" @dragstart="startDrag($event,task)" @dragend="$emit('dragend')">
      <span v-if="draggable" class="task-drag-handle" role="img" :aria-label="`拖动任务：${task.title}`" title="按住拖到其他象限">⠿</span>
      <input v-if="!state.tasks.some(t=>t.parentId===task.id)" type="checkbox" :checked="task.status==='done'" :disabled="saving" :aria-label="`${task.status==='done'?'撤回完成':'完成'}：${task.title}`" @change="$emit('toggle',task)">
      <span v-else class="stage-symbol" aria-label="阶段">⚑</span>
      <div class="min-w-0 flex-1">
        <button class="task-title" @click="$emit('edit',task)">{{task.title}}</button>
        <div class="task-meta"><span v-if="task.important" class="accent-text">重要</span><span v-if="task.urgent" class="task-urgent-badge">紧急</span><span class="task-category-badge">{{categoryLabels[task.category || 'work']}}</span><span v-if="task.kind==='stage'">跨天总任务</span><span>{{state.projects.find(p=>p.id===task.projectId)?.title || '个人待办'}}</span><span v-if="isDateRange(task)">跨天 · {{task.startOn}}—{{task.dueOn}}</span><span v-else-if="task.scheduledOn">安排 {{task.scheduledOn===today?'今天':task.scheduledOn===tomorrow?'明天':task.scheduledOn.slice(5)}}</span><span v-if="task.dueOn && !isDateRange(task)">截止 {{task.dueOn.slice(5)}}</span><span v-if="isDateRange(task) && task.status!=='done' && task.dueOn!<today" class="task-urgent-badge">已逾期</span><span v-if="task.status==='doing'" class="task-status-badge">进行中</span></div>
        <p v-if="task.parentId" class="task-context">属于：{{state.tasks.find(t=>t.id===task.parentId)?.title}}</p>
        <p v-if="task.nextStep && task.status!=='done'" class="next-step">↳ {{task.nextStep}}</p>
        <p v-if="task.description" class="task-context whitespace-pre-wrap">{{task.description}}</p>
        <div v-if="task.status!=='done' && !state.tasks.some(t=>t.parentId===task.id)" class="task-inline-actions">
          <button v-if="!isDateRange(task) && task.scheduledOn!==today" type="button" :disabled="saving" :aria-label="`安排到今天：${task.title}`" @click="$emit('schedule',task,0)">安排到今天</button>
          <button v-if="!isDateRange(task) && task.scheduledOn!==tomorrow" type="button" :disabled="saving" :aria-label="`安排到明天：${task.title}`" @click="$emit('schedule',task,1)">{{task.scheduledOn===today?'移到明天':'安排到明天'}}</button>
          <button type="button" class="task-start-action" :disabled="saving" :aria-label="`${task.status==='doing'?'回到待办':'开始'}：${task.title}`" @click="$emit('activity',task)">{{task.status==='doing'?'回到待办':'开始'}}</button>
          <RouterLink :to="{path:'/focus',query:{task:task.id}}" class="task-focus-link" :aria-label="`专注：${task.title}`" :draggable="false">专注</RouterLink>
        </div>
        <div v-if="state.tasks.some(t=>t.parentId===task.id)" class="mt-3"><div class="progress-track" role="progressbar" :aria-label="`${task.title}进度`" :aria-valuenow="Math.round(stageProgress(state.tasks,task.id).ratio*100)" aria-valuemin="0" aria-valuemax="100"><div :style="{width:`${stageProgress(state.tasks,task.id).ratio*100}%`}"></div></div><small class="muted">{{stageProgress(state.tasks,task.id).completed}} / {{stageProgress(state.tasks,task.id).total}} 个步骤</small></div>
      </div>
      <div class="task-tools"><button v-if="task.kind==='stage'" class="text-button" :disabled="saving" @click="$emit('child',task)">＋ 子任务</button><Dropdown v-if="draggable" trigger="click" placement="bottom-right" :disabled="saving" :options="moveOptions.map(option=>({...option,disabled:option.value===quadrant}))" @click="item=>move(task,item)"><button type="button" class="task-move-button" :disabled="saving" :aria-label="`移动到其他象限：${task.title}`" aria-haspopup="menu">移动到…</button></Dropdown><button class="icon-button" :aria-label="`编辑：${task.title}`" @click="$emit('edit',task)">⋯</button></div>
    </article>
  </div>
</template>
