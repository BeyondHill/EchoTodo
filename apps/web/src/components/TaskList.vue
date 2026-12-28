<script setup lang="ts">
import { projectColorHex } from '../domain/projects.ts';
import { localTime } from '../domain/planner.ts';
import { ref, shallowRef } from 'vue';
import { swipeDirection } from '../domain/navigation.ts';
import UiIcon from './UiIcon.vue';
import TaskMenu from './TaskMenu.vue';
import type { Task, Workspace } from '../domain/model.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import { stageProgress } from '../domain/tasks.ts';
import { categoryLabels } from '../domain/activity.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
const props=defineProps<{tasks:Task[]; state:Workspace; saving:boolean; today:string; tomorrow:string;daily?:boolean;inbox?:boolean;draggable?:boolean;draggingId?:string|null;quadrant?:TaskQuadrant}>();
const emit=defineEmits<{edit:[task:Task];toggle:[task:Task];child:[task:Task];schedule:[task:Task,offset:0|1];activity:[task:Task];priority:[task:Task];dragstart:[task:Task];dragend:[];move:[task:Task,quadrant:TaskQuadrant]}>();
const active=shallowRef<Task>();
const position=ref({x:0,y:0});
function showMenu(task:Task,event:MouseEvent) {
  if(props.saving) return;
  const rect=(event.currentTarget as HTMLElement).getBoundingClientRect();
  position.value=event.type==='contextmenu'?{x:event.clientX,y:event.clientY}:{x:rect.right,y:rect.bottom+4};
  active.value=task;
}
function hasChildren(task:Task) {return props.state.tasks.some(t=>t.parentId===task.id);}
let start:Touch | undefined;
const swiping=ref('');
const distance=ref(0);
function begin(event:TouchEvent,task:Task) {
  if(props.saving || props.draggable || event.touches.length!==1 || hasChildren(task)) return;
  start=event.touches[0];
  swiping.value=task.id;
}
function slide(event:TouchEvent) {
  if(!start) return;
  const point=event.touches[0];
  if(!point || point.identifier!==start.identifier || event.touches.length!==1) return cancel();
  const dx=point.clientX-start.clientX,dy=point.clientY-start.clientY;
  if(Math.abs(dy)>12 && Math.abs(dy)>Math.abs(dx)) return cancel();
  if(Math.abs(dx)>10) distance.value=Math.min(96,Math.max(-96,dx));
}
function cancel() {start=undefined;swiping.value='';distance.value=0;}
function finish(event:TouchEvent,task:Task) {
  const point=event.changedTouches[0];
  const direction=start && point && start.identifier===point.identifier && swiping.value===task.id ?
    swipeDirection(point.clientX-start.clientX,point.clientY-start.clientY) : null;
  cancel();
  if(!direction || props.saving) return;
  if(event.cancelable) event.preventDefault();
  if(direction==='right') emit('toggle',task);
  else if(task.status!=='done') {
    if(isDateRange(task)) emit('edit',task);
    else {position.value={x:point.clientX,y:point.clientY};active.value=task;}
  } else emit('edit',task);
}
function startDrag(event:DragEvent,task:Task) {
  if(!props.draggable || props.saving || !event.dataTransfer) {event.preventDefault();return;}
  event.dataTransfer.effectAllowed='move';
  event.dataTransfer.setData('application/x-echotodo-task',task.id);
  emit('dragstart',task);
}
</script>
<template>
  <div class="task-list">
    <div v-for="task in tasks" :key="task.id" class="swipe-container">
      <div v-if="swiping===task.id && distance" class="swipe-hint" :class="{reschedule:distance<0}">
        {{distance>0?(task.status==='done'?'撤回':'完成'):(task.status==='done'?'编辑':'改期')}}
      </div>
      <article class="todo-line" :class="{'is-done':task.status==='done','is-doing':task.status==='doing','is-dragging':task.id===draggingId}"
        :style="swiping===task.id && distance?{transform:'translateX('+distance+'px)',background:'var(--surface)'}:undefined"
        :draggable="!!draggable && !saving" @dragstart="startDrag($event,task)" @dragend="$emit('dragend')"
        @contextmenu.prevent="showMenu(task,$event)" @touchstart.passive="begin($event,task)" @touchmove.passive="slide"
        @touchcancel="cancel" @touchend="finish($event,task)">
        <span v-if="draggable" class="task-drag-handle" role="img" :aria-label="'拖动任务 '+task.title" title="拖到其他象限">⠿</span>
        <label v-if="!hasChildren(task)" class="check-hit">
          <input type="checkbox" :checked="task.status==='done'" :disabled="saving" :aria-label="(task.status==='done'?'撤回完成：':'完成：')+task.title" @change="$emit('toggle',task)">
        </label>
        <UiIcon v-else name="projects"/>
        <button class="todo-copy" @click="$emit('edit',task)">
          <span class="todo-title">{{task.title}}</span>
          <span class="todo-info">
            <span v-if="task.important && !daily" class="info-star">重要</span>
            <span v-if="task.urgent" class="info-alert">紧急</span>
            <span v-if="task.status==='doing' && (!daily || (task.scheduledOn || task.dueOn || '') < today)" class="info-doing">进行中</span>
            <span v-if="task.kind==='stage'">总任务</span>
            <span v-if="task.parentId">{{state.tasks.find(t=>t.id===task.parentId)?.title}}</span>
            <span v-if="task.projectId && state.projects.find(p=>p.id===task.projectId)" class="info-project" :style="{'--proj-dot':projectColorHex(state.projects.find(p=>p.id===task.projectId)?.color)}"><i aria-hidden="true"></i>{{state.projects.find(p=>p.id===task.projectId)?.title}}</span>
            <span v-if="!daily || task.category!=='work'">{{categoryLabels[task.category || 'work']}}</span>
            <span v-if="isDateRange(task)" :class="{'info-alert':task.status!=='done' && task.dueOn!<today}">{{task.startOn?.slice(5)}} 至 {{task.dueOn?.slice(5)}}</span>
            <span v-else-if="task.scheduledOn && (!daily || task.scheduledOn!==today)">{{task.scheduledOn===today?'今天':task.scheduledOn===tomorrow?'明天':task.scheduledOn}}</span>
            <span v-if="task.reminderAt && task.status!=='done'" class="reminder-time"><UiIcon name="bell"/>{{localTime(task.reminderAt).replace('T',' ').replace(today+' ','')}}</span>
            <span v-if="task.dueOn && !isDateRange(task)" :class="{'info-alert':task.status!=='done' && task.dueOn<today}">截止 {{task.dueOn.slice(5)}}</span>
          </span>
          <span v-if="task.nextStep && task.status!=='done'" class="todo-next"><UiIcon name="next"/>{{task.nextStep}}</span>
          <span v-if="task.description && !daily && !draggable" class="todo-next">{{task.description}}</span>
          <span v-if="hasChildren(task)" class="stage-completion">
            <progress :aria-label="task.title+'进度'" :value="stageProgress(state.tasks,task.id).ratio"></progress>
            {{stageProgress(state.tasks,task.id).completed}} / {{stageProgress(state.tasks,task.id).total}} 个步骤
          </span>
        </button>
        <div class="line-actions">
          <template v-if="inbox && !draggable && task.status!=='done' && !hasChildren(task)">
            <button type="button" class="inbox-quick-pill is-today" :disabled="saving" @click="$emit('schedule',task,0)">今天</button>
            <button type="button" class="inbox-quick-pill" :disabled="saving" @click="$emit('schedule',task,1)">明天</button>
          </template>
          <template v-if="!draggable && task.status!=='done' && !hasChildren(task)">
            <button type="button" class="line-start" :class="{'is-active':task.status==='doing'}" :disabled="saving" @click="$emit('activity',task)">{{task.status==='doing'?'回到待办':'开始'}}</button>
            <RouterLink class="plain-icon line-focus" :to="{path:'/focus',query:{task:task.id}}" :aria-label="'专注：'+task.title" title="专注"><UiIcon name="focus"/></RouterLink>
          </template>
          <button v-if="daily && task.status!=='done'" class="plain-icon line-star" :disabled="saving" :aria-pressed="task.important"
            :aria-label="'标记重要：'+task.title" :title="task.important?'取消重要':'标记重要'" @click="$emit('priority',task)">
            <UiIcon name="star"/>
          </button>
          <button class="plain-icon line-more" aria-haspopup="dialog" :aria-label="'更多操作：'+task.title" :disabled="saving" @click="showMenu(task,$event)"><UiIcon name="more"/></button>
        </div>
      </article>
    </div>
    <TaskMenu v-if="active" :task="active" :position="position" :actionable="!hasChildren(active) && active.status!=='done'"
      :today="today" :tomorrow="tomorrow" :quadrant="quadrant" :saving="saving" @close="active=undefined"
      @edit="t=>$emit('edit',t)" @schedule="(t,n)=>$emit('schedule',t,n)" @activity="t=>$emit('activity',t)"
      @child="t=>$emit('child',t)" @move="(t,q)=>$emit('move',t,q)"/>
  </div>
</template>
<style scoped>
.info-project{display:inline-flex;align-items:center;gap:5px;padding:1px 8px;border-radius:999px;background:color-mix(in srgb,var(--proj-dot,var(--accent)) 14%,transparent);border:1px solid color-mix(in srgb,var(--proj-dot,var(--accent)) 28%,transparent);color:var(--proj-dot,var(--accent));font-weight:600}
.info-project i{width:6px;height:6px;border-radius:50%;background:var(--proj-dot,var(--accent));display:inline-block}
.inbox-quick-pill{padding:3px 9px;border-radius:999px;border:1px solid var(--line);background:var(--page);color:var(--ink);font-size:11.5px;font-weight:600;cursor:pointer;transition:background .15s,border-color .15s}
.inbox-quick-pill.is-today{background:color-mix(in srgb,var(--accent) 14%,var(--surface));border-color:color-mix(in srgb,var(--accent) 36%,var(--line));color:var(--accent)}
.inbox-quick-pill:hover:not(:disabled){border-color:var(--accent)}
.todo-line{border-radius:12px;transition:background-color .15s ease}
.check-hit input[type="checkbox"]{transition:transform .16s cubic-bezier(.34,1.56,.64,1)}
.check-hit input[type="checkbox"]:checked{transform:scale(1.08)}
@media (hover: hover) and (pointer: fine){
  .todo-line:hover{background:color-mix(in srgb,var(--accent) 5%,transparent)}
  .todo-line .line-actions > :not(.is-active):not([aria-pressed="true"]){opacity:0;transition:opacity .15s ease}
  .todo-line:hover .line-actions > *,.todo-line:focus-within .line-actions > *{opacity:1}
}
</style>
