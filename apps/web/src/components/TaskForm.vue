<script setup lang="ts">
import { computed, reactive, ref } from 'vue';
import { Checkbox } from 'tdesign-vue-next';
import type { Task, Project, TaskCategory } from '../domain/model.ts';
import { createTask, taskProjectIssue, updateProject, upsertTask } from '../domain/tasks.ts';
import { mergeTaskEdits } from '../domain/edits.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import DateField from './DateField.vue';
import SelectField from './SelectField.vue';
import SketchArt from './SketchArt.vue';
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
  if (store.saving || projectIssue.value) return;
  error.value='';
  try {
    const task = createTask({...props.task,...form,projectId:form.projectId || null,parentId:props.parent?.id ?? props.task?.parentId ?? null,...taskDateFields(scheduleMode.value,form)});
    await store.mutate(state => upsertTask(state,props.task ? mergeTaskEdits(props.task,state.tasks.find(t=>t.id===props.task!.id),task) : task));
    emit('saved');
  } catch(e) { error.value = e instanceof Error ? e.message : '未能保存'; }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close" @keydown.esc="close">
    <section ref="dialog" class="dialog task-note" role="dialog" aria-modal="true" aria-labelledby="task-form-title">
      <header class="note-heading"><div><p class="note-kicker">{{task ? '任务手帐' : '一张新便签'}}</p><h2 id="task-form-title">{{task ? '编辑这件事' : parent ? '添加一个步骤' : '记下一件事'}}</h2></div><SketchArt kind="sprout" class="note-sprout"/><button type="button" class="icon-button" aria-label="关闭任务表单" :disabled="store.saving" @click="close">×</button></header>
      <p class="muted mt-2">先记下来，其他的慢慢安排。</p>
      <form class="mt-6 space-y-4" @submit.prevent="submit">
        <label class="field">任务标题<input v-model="form.title" autofocus required maxlength="200" placeholder="想要推进什么？"></label>
        <div v-if="projectIssue" class="form-error" role="status"><p>“{{selectedProject?.title}}”已完成，暂时不能添加未完成任务。已填写的内容会保留。</p><button type="button" class="text-button mt-2" :disabled="store.saving" @click="restoreProject">恢复项目，保留草稿</button><button v-if="!parent && !task?.parentId" type="button" class="text-button mt-2 ml-4" :disabled="store.saving" @click="form.projectId='';error=''">改为个人待办</button></div>
        <SelectField :model-value="scheduleMode" label="时间安排" :options="[{value:'single',label:'单日安排'},{value:'range',label:'日期范围'}]" :disabled="store.saving" @update:model-value="changeScheduleMode"/>
        <DateField v-if="scheduleMode==='single'" v-model="form.scheduledOn" label="准备哪天做？" hint="留空进入待安排，不是截止日期。" :disabled="store.saving"/>
        <div v-else class="space-y-2"><div class="grid grid-cols-1 sm:grid-cols-2 gap-4"><DateField v-model="form.startOn" label="开始日期" :max="form.dueOn" :disabled="store.saving"/><DateField v-model="form.dueOn" label="截止日期" :min="form.startOn" :disabled="store.saving"/></div><p class="muted text-sm">范围内每天都能看到同一件事，只需完成一次，不会每天重复创建。</p></div>
        <SelectField v-model="form.category" label="活动类型" :options="categoryOptions" :disabled="store.saving"/>
        <fieldset class="task-priority-fields"><legend>优先级 · 可选</legend><div><Checkbox v-model="form.important" :disabled="store.saving">重要</Checkbox><Checkbox v-model="form.urgent" :disabled="store.saving">紧急</Checkbox></div><p class="muted">不勾选也能保存，默认归入“不重要、不紧急”。</p></fieldset>
        <button type="button" class="text-button" :aria-expanded="expanded" @click="expanded=!expanded">{{expanded ? '收起详细信息 −' : '添加项目、下一步等信息 ＋'}}</button>
        <div v-if="expanded" class="space-y-4">
          <SelectField v-if="form.kind==='task' && form.status!=='done'" v-model="form.status" label="当前状态" :options="[{value:'todo',label:'待办'},{value:'doing',label:'进行中'}]" :disabled="store.saving"/>
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <SelectField v-model="form.kind" label="类型" :options="[{value:'task',label:'普通待办'},{value:'stage',label:'跨天总任务'}]" :disabled="store.saving || !!parent || !!task?.parentId"/>
            <SelectField v-model="form.projectId" label="所属项目" :options="projectOptions" :filterable="true" :disabled="store.saving || !!parent || !!task?.parentId"/>
          </div>
          <div v-if="scheduleMode==='single'" class="grid grid-cols-1 sm:grid-cols-2 gap-4"><DateField v-if="form.startOn" v-model="form.startOn" label="原开始日期" :max="form.dueOn" :disabled="store.saving"/><DateField v-model="form.dueOn" label="截止日期（可选）" :min="form.startOn" :disabled="store.saving"/></div>
          <label class="field">下一步<input v-model="form.nextStep" maxlength="500" placeholder="停在哪里了？下次从哪一步继续？"><small>记录进展，不会把任务标记为完成。</small></label>
          <label class="field">补充说明<textarea v-model="form.description" rows="3" maxlength="5000" placeholder="留一点对下次有用的信息"></textarea></label>
        </div>
        <div v-if="error" role="alert" class="form-error"><p>{{error}}</p><button v-if="store.error && !projectIssue" type="button" class="text-button mt-2" :disabled="store.loading || store.saving" @click="store.reload">刷新数据，保留草稿</button></div>
        <div class="dialog-actions"><button type="button" class="button secondary" :disabled="store.saving" @click="close">取消</button><button class="button" :disabled="store.saving || !!projectIssue">{{store.saving?'保存中…':task?'保存修改':'记下来'}}</button></div>
      </form>
    </section>
  </div>
</template>
