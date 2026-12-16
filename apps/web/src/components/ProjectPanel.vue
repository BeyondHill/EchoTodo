<script setup lang="ts">
import { reactive, ref } from 'vue';
import type { Project } from '../domain/model.ts';
import { updateProject } from '../domain/tasks.ts';
import { mergeEdits } from '../domain/edits.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import SelectField from './SelectField.vue';
import UiIcon from './UiIcon.vue';
const props = defineProps<{project?:Project}>();
const emit = defineEmits<{close:[];saved:[id:string]}>();
const store = useWorkspace();
const dialog = useDialogFocus();
function close() { if (!store.saving) emit('close'); }
const form = reactive<Project>(props.project ? {...props.project} : {id:crypto.randomUUID(),title:'',description:'',status:'active',building:'house'});
const error = ref('');
async function save() {
  error.value='';
  try { await store.mutate(s=>updateProject(s,props.project ? mergeEdits(props.project,s.projects.find(p=>p.id===props.project!.id),{...form}) : {...form})); emit('saved',form.id); }
  catch(e) { error.value=e instanceof Error?e.message:'保存失败'; }
}
</script>
<template>
  <div class="dialog-backdrop" @click.self="close" @keydown.esc="close"><section ref="dialog" class="dialog project-note" role="dialog" aria-modal="true" aria-labelledby="project-form-title"><header class="drawer-heading">
      <h2 id="project-form-title">{{project?'编辑项目':'新建项目'}}</h2>
      <button type="button" class="plain-icon" aria-label="关闭项目表单" :disabled="store.saving" @click="close"><UiIcon name="close"/></button>
    </header>
    <form class="mt-6 space-y-4" @submit.prevent="save">
      <label class="field">项目名称<input v-model="form.title" required maxlength="120" placeholder="例如：个人作品集"></label>
      <label class="field">说明<textarea v-model="form.description" rows="3" maxlength="3000"></textarea></label>
      <SelectField v-model="form.status" label="项目状态" :options="[{value:'active',label:'进行中'},{value:'paused',label:'暂歇'},{value:'completed',label:'已完成'},{value:'archived',label:'已归档'}]" :disabled="store.saving"/>
      <p class="muted text-sm">归档不会删除任务。结束前需要先处理所有未完成事项。</p><p v-if="error" class="form-error" role="alert">{{error}}</p><div class="dialog-actions"><button type="button" class="button secondary" :disabled="store.saving" @click="close">取消</button><button class="button" :disabled="store.saving">{{store.saving?'保存中…':'保存项目'}}</button></div>
    </form>
    <button v-if="error && store.error" type="button" class="text-button mt-3" :disabled="store.loading || store.saving" @click="store.reload">刷新数据，保留草稿</button>
  </section></div>
</template>
