<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import type { Task, Workspace } from '../domain/model.ts';
import { groupTasksByQuadrant } from '../domain/views.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import TaskList from './TaskList.vue';
const props=defineProps<{tasks:Task[];state:Workspace;saving:boolean;today:string;tomorrow:string}>();
const emit=defineEmits<{edit:[task:Task];toggle:[task:Task];child:[task:Task];schedule:[task:Task,offset:0|1];activity:[task:Task];move:[task:Task,quadrant:TaskQuadrant]}>();
const groups=computed(()=>groupTasksByQuadrant(props.tasks));
const draggingId=ref<string|null>(null);
const dropTarget=ref<TaskQuadrant|null>(null);
function clearDrag() {draggingId.value=null;dropTarget.value=null;}
watch(()=>props.saving,saving=>{if(saving)clearDrag();});
function dragOver(event:DragEvent,quadrant:TaskQuadrant) {
  if(props.saving || !draggingId.value)return;
  event.preventDefault();
  if(event.dataTransfer)event.dataTransfer.dropEffect='move';
  dropTarget.value=quadrant;
}
function dragLeave(event:DragEvent) {
  if(event.relatedTarget instanceof Node && (event.currentTarget as HTMLElement).contains(event.relatedTarget))return;
  dropTarget.value=null;
}
function drop(event:DragEvent,quadrant:TaskQuadrant) {
  if(props.saving || !draggingId.value)return;
  event.preventDefault();
  const task=props.tasks.find(task=>task.id===draggingId.value);
  clearDrag();
  if(task && !groups.value[quadrant].some(item=>item.id===task.id))emit('move',task,quadrant);
}
const quadrants:{key:TaskQuadrant;title:string;hint:string}[]=[
  {key:'do',title:'重要且紧急',hint:'优先处理'},
  {key:'plan',title:'重要不紧急',hint:'留时间，持续推进'},
  {key:'handle',title:'紧急不重要',hint:'集中处理，减少打断'},
  {key:'defer',title:'不重要不紧急',hint:'默认归类，可稍后判断'},
];
</script>

<template>
  <div class="task-quadrants" aria-label="任务四象限">
    <section v-for="quadrant in quadrants" :key="quadrant.key" class="quadrant-paper" :class="[`quadrant-${quadrant.key}`,{'is-drop-target':dropTarget===quadrant.key,'can-drop':!!draggingId && !saving}]" :aria-label="quadrant.title" @dragover="dragOver($event,quadrant.key)" @dragleave="dragLeave" @drop="drop($event,quadrant.key)">
      <header class="quadrant-heading"><h3>{{quadrant.title}}</h3><span>{{groups[quadrant.key].length}} 件</span></header>
      <p class="quadrant-hint">{{quadrant.hint}}</p>
      <TaskList v-if="groups[quadrant.key].length" :tasks="groups[quadrant.key]" :state="state" :saving="saving" :today="today" :tomorrow="tomorrow" :draggable="true" :dragging-id="draggingId" :quadrant="quadrant.key" @dragstart="task=>draggingId=task.id" @dragend="clearDrag" @move="(task,target)=>$emit('move',task,target)" @edit="task=>$emit('edit',task)" @toggle="task=>$emit('toggle',task)" @schedule="(task,offset)=>$emit('schedule',task,offset)" @activity="task=>$emit('activity',task)" @child="task=>$emit('child',task)"/>
      <p v-else class="quadrant-empty">暂无任务</p>
    </section>
  </div>
</template>
