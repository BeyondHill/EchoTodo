<script setup lang="ts">
import { computed, nextTick, reactive, ref } from 'vue';
import { Checkbox } from 'tdesign-vue-next';
import type { Task, Project, TaskCategory } from '../domain/model.ts';
import { createTask, taskProjectIssue, updateProject, upsertTask } from '../domain/tasks.ts';
import { addSeries, localTime, repeats, repeatDates, shiftDay } from '../domain/planner.ts';
import type { Frequency } from '../domain/planner.ts';
import { mergeTaskEdits } from '../domain/edits.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import DateField from './DateField.vue';
import SelectField from './SelectField.vue';
import UiIcon from './UiIcon.vue';
import { categoryOptions } from '../domain/activity.ts';
import { isDateRange, taskDateFields } from '../domain/taskSchedule.ts';
import type { ScheduleMode } from '../domain/taskSchedule.ts';
const props = defineProps<{task?:Task; parent?:Task; projectId?:string; scheduledOn?:string; projects:Project[]}>();
const emit = defineEmits<{close:[]; saved:[]}>();
const store = useWorkspace();
const dialog = useDialogFocus();
const form = reactive<{title:string;description:string;nextStep:string;kind:Task['kind'];status:Task['status'];category:TaskCategory;projectId:string;scheduledOn:string;startOn:string;dueOn:string;important:boolean;urgent:boolean}>({title:props.task?.title ?? '',description:props.task?.description ?? '',nextStep:props.task?.nextStep ?? '',kind:props.task?.kind ?? 'task',status:props.task?.status ?? 'todo',category:props.task?.category ?? 'work',projectId:props.task?.projectId ?? props.parent?.projectId ?? props.projectId ?? '',scheduledOn:props.task ? props.task.scheduledOn ?? '' : props.scheduledOn ?? '',startOn:props.task?.startOn ?? '',dueOn:props.task?.dueOn ?? '',important:props.task?.important ?? false,urgent:props.task?.urgent ?? false});
function close() { if (!store.saving) emit('close'); }
const expanded = ref(!!props.task || !!props.parent);
const scheduleMode=ref<ScheduleMode>(props.task && isDateRange(props.task)?'range':'single');
function changeScheduleMode(mode:ScheduleMode) {
  if(mode===scheduleMode.value)return;
  if(mode==='range') {if(!form.startOn)form.startOn=form.scheduledOn;}
  else if(!form.scheduledOn) form.scheduledOn=form.startOn;
  scheduleMode.value=mode;
  error.value='';
}
const error = ref('');
const submitting=ref(false);
const canRepeat=computed(()=>!props.task && !props.parent && scheduleMode.value==='single' && form.kind==='task');
const frequency=ref<Frequency>('none');
const count=ref(7), interval=ref(2);
const repeating=computed(()=>canRepeat.value && frequency.value!=='none');
const preview=computed(()=>{
  if(!repeating.value) return null;
  try {
    const dates=repeatDates(form.scheduledOn,frequency.value,count.value,interval.value);
    return {last:dates.at(-1),error:''};
  } catch(e) {return {last:'',error:(e as Error).message};}
});
const originalReminder=props.task?.reminderAt ? localTime(props.task.reminderAt) : '';
const reminder=ref(originalReminder);
const anchor=computed(()=>scheduleMode.value==='single'?form.scheduledOn:form.startOn);
function presetReminder(offset:number) {
  reminder.value=shiftDay(anchor.value,offset)+(offset===0?'T09:00':'T20:00');
}
function reminderValue() {
  if(!reminder.value) return null;
  if(reminder.value===originalReminder) return props.task!.reminderAt;
  const time=new Date(reminder.value);
  if(!Number.isFinite(time.getTime()) || localTime(time.toISOString())!==reminder.value) throw new Error('请检查提醒时间');
  return time.toISOString();
}
const selectedProject = computed(()=>props.projects.find(p=>p.id===form.projectId));
const projectIssue = computed(()=>taskProjectIssue(selectedProject.value,form.status));
const projectOptions = computed(()=>[{value:'',label:'个人待办'},...props.projects.map(p=>({value:p.id,label:p.title+(p.status==='completed'?'（已完成）':p.status==='archived'?'（已归档）':''),disabled:!!taskProjectIssue(p,form.status)}))]);
async function restoreProject() {
  const selected = selectedProject.value;
  if (!selected || store.saving) return;
  error.value='';
  try {
    await store.mutate(state=>{
      const current = state.projects.find(p=>p.id===selected.id);
      if (!current) throw new Error('关联项目不存在');
      return current.status==='completed' ? updateProject(state,{...current,status:'active'}) : state;
    });
  } catch(e) {error.value=e instanceof Error ? e.message : '恢复项目失败';}
}
async function submit() {
  if (submitting.value || store.saving || projectIssue.value || preview.value?.error) return;
  submitting.value=true;
  error.value='';
  try {
    const task = createTask({...props.task,...form,reminderAt:reminderValue(),projectId:form.projectId || null,parentId:props.parent?.id ?? props.task?.parentId ?? null,...taskDateFields(scheduleMode.value,form)});
    const series=repeating.value ? {frequency:frequency.value,count:count.value,interval:interval.value} : null;
    await store.mutate(state => {
      if(series) return addSeries(state,task,series.frequency,series.count,series.interval);
      const draft=props.task ? mergeTaskEdits(props.task,state.tasks.find(t=>t.id===props.task!.id),task) : task;
      return upsertTask(state,draft);
    });
    emit('saved');
  } catch(e) {
    error.value=e instanceof Error ? e.message : '未能保存';
    await nextTick();
    dialog.value?.querySelector('[role="alert"]')?.scrollIntoView({block:'nearest'});
  } finally {submitting.value=false;}
}
</script>

<template>
  <div class="dialog-backdrop drawer-layer" @click.self="close" @keydown.esc="close">
    <section ref="dialog" class="dialog task-note" role="dialog" aria-modal="true" aria-labelledby="task-form-title">
      <header class="drawer-heading">
        <h2 id="task-form-title">{{task?'任务详情':parent?'添加子任务':'添加任务'}}</h2>
        <button type="button" class="plain-icon" aria-label="关闭任务表单" :disabled="store.saving" @click="close"><UiIcon name="close"/></button>
      </header>
      <form class="drawer-form" @submit.prevent="submit">
        <div class="drawer-content">
        <label class="field title-field"><span class="sr-only">任务标题</span><input v-model="form.title" autofocus required maxlength="200" placeholder="想要推进什么？"></label>
        <label class="field description-field"><span class="sr-only">补充说明</span><textarea v-model="form.description" rows="2" maxlength="5000" placeholder="添加任务说明…"></textarea></label>
        <div v-if="projectIssue" class="form-error" role="status"><p>“{{selectedProject?.title}}”已完成，暂时不能添加未完成任务。已填写的内容会保留。</p><button type="button" class="text-button mt-2" :disabled="store.saving" @click="restoreProject">恢复项目，保留草稿</button><button v-if="!parent && !task?.parentId" type="button" class="text-button mt-2 ml-4" :disabled="store.saving" @click="form.projectId='';error=''">改为个人待办</button></div>
        <div class="schedule-options"><h3><UiIcon name="calendar"/>日期</h3>
          <div class="switch-row" role="group" aria-label="时间安排">
            <button type="button" :disabled="store.saving" :aria-pressed="scheduleMode==='single'" @click="changeScheduleMode('single')">单日</button>
            <button type="button" :disabled="store.saving" :aria-pressed="scheduleMode==='range'" @click="changeScheduleMode('range')">日期范围</button>
          </div>
        </div>
        <DateField v-if="scheduleMode==='single'" v-model="form.scheduledOn" label="安排日期" :disabled="store.saving"/>
        <div v-else class="space-y-2"><div class="grid grid-cols-1 sm:grid-cols-2 gap-4"><DateField v-model="form.startOn" label="开始日期" :max="form.dueOn" :disabled="store.saving"/><DateField v-model="form.dueOn" label="截止日期" :min="form.startOn" :disabled="store.saving"/></div><p class="muted text-sm">范围内每天都能看到同一件事，只需完成一次，不会每天重复创建。</p></div>
        <div v-if="canRepeat" class="space-y-2">
          <SelectField v-model="frequency" label="重复安排" :options="[...repeats]" :disabled="store.saving"/>
          <template v-if="preview">
            <div class="flex gap-3">
              <label v-if="frequency==='custom'" class="field">间隔天数<input v-model.number="interval" type="number" required min="1" max="365"></label>
              <label class="field">总次数（含首次）<input v-model.number="count" type="number" required min="2" max="52"></label>
            </div>
            <small v-if="preview.error" class="text-amber-800" role="status">{{preview.error}}</small>
            <small v-else class="muted">至 {{preview.last}}，共创建 {{count}} 件独立任务。提醒和截止日期随每次安排顺延。</small>
          </template>
        </div>
        <div class="space-y-2 reminder-field">
          <label class="field"><span><UiIcon name="bell"/> 应用内提醒</span><input v-model="reminder" type="datetime-local" :disabled="store.saving"></label>
          <div class="reminder-quick">
            <template v-if="anchor">
              <button type="button" @click="presetReminder(0)">当天 09:00</button>
              <button v-if="anchor>'0001-01-01'" type="button" @click="presetReminder(-1)">前一天 20:00</button>
            </template>
            <button v-if="reminder" type="button" @click="reminder=''">清除提醒</button>
          </div>
          <small v-if="reminder" class="muted">仅在打开回响时提示，错过的提醒会在下次打开时显示。</small>
        </div>
        <div class="drawer-pair">
          <SelectField v-model="form.category" label="活动类型" :options="categoryOptions" :disabled="store.saving"/>
          <SelectField v-if="form.kind==='task' && form.status!=='done'" v-model="form.status" label="当前状态" :options="[{value:'todo',label:'待办'},{value:'doing',label:'进行中'}]" :disabled="store.saving"/>
        </div>
        <fieldset class="priority-options"><legend>优先级</legend>
          <Checkbox v-model="form.important" :disabled="store.saving">重要</Checkbox>
          <Checkbox v-model="form.urgent" :disabled="store.saving">紧急</Checkbox>
        </fieldset>
        <button type="button" class="more-options" :aria-expanded="expanded" @click="expanded=!expanded">项目、截止日期与下一步<UiIcon name="down"/></button>
        <div v-if="expanded" class="space-y-4">
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <SelectField v-model="form.kind" label="类型" :options="[{value:'task',label:'普通待办'},{value:'stage',label:'跨天总任务'}]" :disabled="store.saving || !!parent || !!task?.parentId"/>
            <SelectField v-model="form.projectId" label="所属项目" :options="projectOptions" :filterable="true" :disabled="store.saving || !!parent || !!task?.parentId"/>
          </div>
          <div v-if="scheduleMode==='single'" class="grid grid-cols-1 sm:grid-cols-2 gap-4"><DateField v-if="form.startOn" v-model="form.startOn" label="原开始日期" :max="form.dueOn" :disabled="store.saving"/><DateField v-model="form.dueOn" label="截止日期（可选）" :min="form.startOn" :disabled="store.saving"/></div>
          <label class="field">下一步<input v-model="form.nextStep" maxlength="500" placeholder="停在哪里了？下次从哪一步继续？"><small>记录进展，不会把任务标记为完成。</small></label>
        </div>
        <div v-if="error" role="alert" class="form-error"><p>{{error}}</p><button v-if="store.error && !projectIssue" type="button" class="text-button mt-2" :disabled="store.loading || store.saving" @click="store.reload">刷新数据，保留草稿</button></div>
        </div>
        <div class="dialog-actions"><button type="button" class="button secondary" :disabled="store.saving" @click="close">取消</button><button class="button" :disabled="submitting || store.saving || !!projectIssue || !!preview?.error">{{submitting?'保存中…':task?'保存修改':repeating?'创建 '+count+' 件任务':'创建任务'}}</button></div>
      </form>
    </section>
  </div>
</template>
