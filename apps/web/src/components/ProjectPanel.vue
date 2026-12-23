<script setup lang="ts">
import { reactive, ref } from 'vue';
import type { HabitColor, Project } from '../domain/model.ts';
import { updateProject, upsertTask } from '../domain/tasks.ts';
import {
  instantiateProjectTemplate,
  PROJECT_COLORS,
  PROJECT_TEMPLATES,
} from '../domain/projects.ts';
import { mergeEdits } from '../domain/edits.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import SelectField from './SelectField.vue';
import UiIcon from './UiIcon.vue';

const props = defineProps<{ project?: Project }>();
const emit = defineEmits<{ close: []; saved: [id: string] }>();
const store = useWorkspace();
const dialog = useDialogFocus();

function close() {
  if (!store.saving) emit('close');
}

const form = reactive<Project>(
  props.project
    ? {
        ...props.project,
        color: props.project.color ?? 'ocean',
        startOn: props.project.startOn ?? null,
        dueOn: props.project.dueOn ?? null,
        notes: props.project.notes ?? '',
      }
    : {
        id: crypto.randomUUID(),
        title: '',
        description: '',
        status: 'active',
        building: 'house',
        color: 'ocean',
        startOn: null,
        dueOn: null,
        notes: '',
      },
);

const selectedTemplate = ref('blank');
const error = ref('');

function chooseTemplate(id: string) {
  selectedTemplate.value = id;
  const tpl = PROJECT_TEMPLATES.find((t) => t.id === id);
  if (tpl && !props.project) {
    form.color = tpl.defaultColor;
  }
}

function chooseColor(color: HabitColor) {
  form.color = color;
}

async function save() {
  error.value = '';
  const payload: Project = {
    ...form,
    startOn: form.startOn || null,
    dueOn: form.dueOn || null,
    notes: form.notes ?? '',
  };
  try {
    await store.mutate((s) => {
      let next = updateProject(
        s,
        props.project
          ? mergeEdits(props.project, s.projects.find((p) => p.id === props.project!.id), payload)
          : payload,
      );
      if (!props.project && selectedTemplate.value !== 'blank') {
        const starterTasks = instantiateProjectTemplate(payload.id, selectedTemplate.value);
        for (const t of starterTasks) {
          next = upsertTask(next, t);
        }
      }
      return next;
    });
    emit('saved', form.id);
  } catch (e) {
    error.value = e instanceof Error ? e.message : '保存失败';
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close" @keydown.esc="close">
    <section
      ref="dialog"
      class="dialog project-note project-panel-wide"
      role="dialog"
      aria-modal="true"
      aria-labelledby="project-form-title"
    >
      <header class="drawer-heading">
        <h2 id="project-form-title">{{ project ? '编辑项目' : '新建项目' }}</h2>
        <button type="button" class="plain-icon" aria-label="关闭项目表单" :disabled="store.saving" @click="close">
          <UiIcon name="close" />
        </button>
      </header>
      <form class="mt-5 space-y-4" @submit.prevent="save">
        <div v-if="!project" class="field">
          <span>选择手帐模板</span>
          <div class="template-grid">
            <button
              v-for="tpl in PROJECT_TEMPLATES"
              :key="tpl.id"
              type="button"
              class="template-card"
              :class="{ selected: selectedTemplate === tpl.id }"
              :disabled="store.saving"
              @click="chooseTemplate(tpl.id)"
            >
              <strong>{{ tpl.name }}</strong>
              <small>{{ tpl.summary }}</small>
            </button>
          </div>
        </div>

        <label class="field">
          项目名称
          <input v-model="form.title" required maxlength="120" placeholder="例如：个人作品集、秋季旅行" />
        </label>

        <label class="field">
          说明
          <textarea v-model="form.description" rows="2" maxlength="3000" placeholder="写下这个项目的初衷或目标"></textarea>
        </label>

        <div class="field">
          <span>主题色标</span>
          <div class="color-swatch-row">
            <button
              v-for="c in PROJECT_COLORS"
              :key="c.id"
              type="button"
              class="color-swatch"
              :class="{ selected: form.color === c.id }"
              :style="{ '--swatch': c.hex }"
              :disabled="store.saving"
              @click="chooseColor(c.id)"
            >
              <i></i><span>{{ c.label }}</span>
            </button>
          </div>
        </div>

        <div class="date-pair">
          <label class="field">
            开始日期（可选）
            <input v-model="form.startOn" type="date" :disabled="store.saving" />
          </label>
          <label class="field">
            目标截止（可选）
            <input v-model="form.dueOn" type="date" :disabled="store.saving" />
          </label>
        </div>

        <SelectField
          v-model="form.status"
          label="项目状态"
          :options="[
            { value: 'active', label: '进行中' },
            { value: 'paused', label: '暂歇' },
            { value: 'completed', label: '已完成' },
            { value: 'archived', label: '已归档' },
          ]"
          :disabled="store.saving"
        />

        <label class="field">
          项目备忘 / 结项复盘（可选）
          <textarea
            v-model="form.notes"
            rows="3"
            maxlength="10000"
            placeholder="随时记录里程碑、参考资料或结项心得"
          ></textarea>
        </label>

        <p class="muted text-sm">归档不会删除任务。结束前需要先处理所有未完成事项。</p>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="dialog-actions">
          <button type="button" class="button secondary" :disabled="store.saving" @click="close">取消</button>
          <button class="button" :disabled="store.saving">{{ store.saving ? '保存中…' : '保存项目' }}</button>
        </div>
      </form>
      <button
        v-if="error && store.error"
        type="button"
        class="text-button mt-3"
        :disabled="store.loading || store.saving"
        @click="store.reload"
      >
        刷新数据，保留草稿
      </button>
    </section>
  </div>
</template>

<style scoped>
.project-panel-wide {
  max-width: 540px;
  max-height: 88vh;
  overflow-y: auto;
}
.template-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 8px;
  margin-top: 6px;
}
.template-card {
  display: grid;
  gap: 3px;
  text-align: left;
  padding: 9px 11px;
  border-radius: 11px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  cursor: pointer;
}
.template-card strong {
  font-size: 13px;
}
.template-card small {
  font-size: 11.5px;
  color: var(--muted);
  line-height: 1.35;
}
.template-card.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.color-swatch-row {
  display: flex;
  flex-wrap: wrap;
  gap: 7px;
  margin-top: 6px;
}
.color-swatch {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 10px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.color-swatch i {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--swatch);
}
.color-swatch.selected {
  border-color: var(--swatch);
  background: color-mix(in srgb, var(--swatch) 14%, var(--surface));
  font-weight: 600;
}
.date-pair {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
}
</style>
