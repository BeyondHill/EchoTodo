<script setup lang="ts">
import { computed, reactive, ref } from 'vue';
import type { Project, Task, Workspace } from '../domain/model.ts';
import { diffDays, projectColorHex, projectRoadmap } from '../domain/projects.ts';
import UiIcon from './UiIcon.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const { tx } = useWorkspaceI18n();

const props = defineProps<{
  project: Project;
  state: Workspace;
  today: string;
  saving: boolean;
  disabled?: boolean;
}>();

const emit = defineEmits<{
  toggle: [task: Task];
  edit: [task: Task];
  addStage: [title: string];
  addStep: [stage: Task, title: string];
}>();

const roadmap = computed(() => projectRoadmap(props.state.tasks, props.project, props.today));
const accentHex = computed(() => projectColorHex(props.project.color));
const newStageTitle = ref('');
const stepDrafts = reactive<Record<string, string>>({});

function submitStage() {
  const title = newStageTitle.value.trim();
  if (!title || props.saving || props.disabled) return;
  emit('addStage', title);
  newStageTitle.value = '';
}

function submitStep(stage: Task) {
  const title = (stepDrafts[stage.id] ?? '').trim();
  if (!title || props.saving || props.disabled) return;
  emit('addStep', stage, title);
  stepDrafts[stage.id] = '';
}

function timelineStyle(startOn: string | null, dueOn: string | null): { left: string; width: string } {
  const rs = roadmap.value.rangeStart;
  const re = roadmap.value.rangeEnd;
  if (!rs || !re || (!startOn && !dueOn)) return { left: '0%', width: '100%' };
  const totalSpan = Math.max(1, diffDays(rs, re) + 1);
  const s = startOn ?? dueOn!;
  const e = dueOn ?? startOn!;
  const startIdx = Math.max(0, diffDays(rs, s));
  const len = Math.max(1, diffDays(s, e) + 1);
  const left = Math.min(92, Math.round((startIdx / totalSpan) * 100));
  const width = Math.max(8, Math.min(100 - left, Math.round((len / totalSpan) * 100)));
  return { left: `${left}%`, width: `${width}%` };
}
</script>

<template>
  <div class="roadmap-wrap" :style="{ '--proj-accent': accentHex }">
    <div v-if="roadmap.rangeStart && roadmap.rangeEnd" class="roadmap-axis muted">
      <span>{{ tx('时间轴', 'Timeline', 'タイムライン', '타임라인') }}：{{ roadmap.rangeStart }}</span>
      <span class="axis-line"></span>
      <span>{{ roadmap.rangeEnd }}</span>
    </div>

    <div v-if="!roadmap.stages.length && !roadmap.looseTasks.length" class="surface roadmap-empty muted">
      {{ tx('还没有规划阶段。可以在下方新建第一个阶段，把大目标拆成清晰的小步骤。', 'No milestone stages yet. Add your first stage below to break big goals into calm steps.', 'まだフェーズがありません。下から最初のフェーズを追加しましょう。', '아직 등록된 단계가 없습니다. 아래에서 첫 단계를 추가해 큰 목표를 나누어 보세요.') }}
    </div>

    <section
      v-for="(item, idx) in roadmap.stages"
      :key="item.stage.id"
      class="surface stage-card"
      :class="{ done: item.stage.status === 'done', overdue: item.overdue }"
    >
      <header class="stage-head">
        <div class="stage-title-wrap">
          <span class="stage-index">{{ tx(`阶段 ${idx + 1}`, `Stage ${idx + 1}`, `フェーズ ${idx + 1}`, `단계 ${idx + 1}`) }}</span>
          <button type="button" class="stage-title-btn" @click="emit('edit', item.stage)">
            {{ item.stage.title }}
          </button>
          <span v-if="item.overdue" class="stage-overdue-pill">{{ tx('已逾期', 'Overdue', '期限超過', '기한 지남') }}</span>
        </div>
        <div class="stage-meta muted">
          <span v-if="item.startOn || item.dueOn">
            {{ item.startOn ?? '—' }} → {{ item.dueOn ?? '—' }}
          </span>
          <strong>
            {{ item.total ? `${item.completed} / ${item.total}` : (item.stage.status === 'done' ? tx('已完成', 'Done', '完了', '완료') : tx('待拆解', 'Open', '未分割', '세분화 전')) }}
          </strong>
        </div>
      </header>

      <div class="timeline-track">
        <div
          class="timeline-segment"
          :style="timelineStyle(item.startOn, item.dueOn)"
        >
          <div
            class="timeline-progress"
            :style="{ width: `${Math.round(item.ratio * 100)}%` }"
          ></div>
        </div>
      </div>

      <ul v-if="item.children.length" class="stage-steps">
        <li v-for="child in item.children" :key="child.id" class="stage-step-row" :class="{ done: child.status === 'done' }">
          <input
            type="checkbox"
            :checked="child.status === 'done'"
            :disabled="saving"
            @change="emit('toggle', child)"
          />
          <button type="button" class="step-title" @click="emit('edit', child)">
            {{ child.title }}
          </button>
          <span v-if="child.status === 'doing'" class="step-doing">{{ tx('进行中', 'In Progress', '進行中', '진행 중') }}</span>
          <span v-if="child.dueOn" class="step-due muted" :class="{ overdue: child.status !== 'done' && child.dueOn < today }">
            {{ child.dueOn.slice(5) }}
          </span>
        </li>
      </ul>

      <form v-if="!disabled" class="stage-quick-step" @submit.prevent="submitStep(item.stage)">
        <input
          v-model="stepDrafts[item.stage.id]"
          type="text"
          maxlength="200"
          :placeholder="tx('在此阶段下添加一个步骤，回车保存…', 'Add a step to this stage, press Enter to save…', 'このフェーズにステップを追加（Enterで保存）…', '이 단계에 세부 할 일 추가 (Enter로 저장)…')"
          :disabled="saving"
        />
        <button type="submit" class="text-button" :disabled="saving || !(stepDrafts[item.stage.id] ?? '').trim()">
          {{ tx('＋ 添加步骤', '+ Add Step', '＋ ステップ追加', '＋ 단계 항목 추가') }}
        </button>
      </form>
    </section>

    <section v-if="roadmap.looseTasks.length" class="surface stage-card">
      <header class="stage-head">
        <div class="stage-title-wrap">
          <span class="stage-index">{{ tx('零散事项', 'Unstaged', '単独タスク', '개별 항목') }}</span>
          <strong class="stage-loose-title">{{ tx('未归入阶段的任务', 'Tasks outside stages', 'フェーズ未割り当てのタスク', '단계에 속하지 않은 할 일') }}</strong>
        </div>
        <span class="muted">{{ roadmap.looseTasks.filter((t) => t.status === 'done').length }} / {{ roadmap.looseTasks.length }}</span>
      </header>
      <ul class="stage-steps">
        <li v-for="task in roadmap.looseTasks" :key="task.id" class="stage-step-row" :class="{ done: task.status === 'done' }">
          <input
            type="checkbox"
            :checked="task.status === 'done'"
            :disabled="saving"
            @change="emit('toggle', task)"
          />
          <button type="button" class="step-title" @click="emit('edit', task)">{{ task.title }}</button>
          <span v-if="task.dueOn" class="step-due muted">{{ task.dueOn.slice(5) }}</span>
        </li>
      </ul>
    </section>

    <form v-if="!disabled" class="surface add-stage-bar" @submit.prevent="submitStage">
      <input
        v-model="newStageTitle"
        type="text"
        maxlength="200"
        :placeholder="tx('新增一个项目阶段（例如：第一阶段 · 需求梳理）…', 'Add a project stage (e.g., Phase 1 · Outline & Scope)…', '新しいフェーズを追加（例：フェーズ1・要件整理）…', '새 프로젝트 단계 추가 (예: 1단계 · 기획 및 범위 정리)…')"
        :disabled="saving"
      />
      <button type="submit" class="button secondary" :disabled="saving || !newStageTitle.trim()">
        <UiIcon name="plus" /><span>{{ tx('新建阶段', 'New Stage', 'フェーズを追加', '새 단계 추가') }}</span>
      </button>
    </form>
  </div>
</template>

<style scoped>
.roadmap-wrap {
  display: grid;
  gap: 12px;
}
.roadmap-axis {
  display: flex;
  align-items: center;
  gap: 10px;
  font-size: 12px;
  padding: 0 4px;
}
.axis-line {
  flex: 1;
  height: 1px;
  background: var(--line);
}
.roadmap-empty {
  padding: 28px 20px;
  text-align: center;
  font-size: 13.5px;
}
.stage-card {
  padding: 15px 16px;
  display: grid;
  gap: 10px;
  border-left: 3px solid var(--proj-accent, var(--accent));
}
.stage-card.overdue {
  border-left-color: #c06a4b;
}
.stage-card.done {
  opacity: 0.85;
}
.stage-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 8px;
}
.stage-title-wrap {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.stage-index {
  font-size: 11px;
  font-weight: 700;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--proj-accent, var(--accent)) 14%, transparent);
  color: var(--proj-accent, var(--accent));
}
.stage-title-btn {
  border: 0;
  background: transparent;
  padding: 0;
  color: var(--ink);
  font: inherit;
  font-size: 15px;
  font-weight: 700;
  cursor: pointer;
}
.stage-loose-title {
  font-size: 14px;
}
.stage-overdue-pill {
  font-size: 11px;
  padding: 2px 7px;
  border-radius: 999px;
  color: #c06a4b;
  background: color-mix(in srgb, #c06a4b 12%, transparent);
  font-weight: 600;
}
.stage-meta {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  font-size: 12.5px;
}
.timeline-track {
  position: relative;
  height: 8px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  overflow: hidden;
}
.timeline-segment {
  position: absolute;
  top: 0;
  bottom: 0;
  border-radius: 999px;
  background: color-mix(in srgb, var(--proj-accent, var(--accent)) 22%, transparent);
  overflow: hidden;
}
.timeline-progress {
  height: 100%;
  border-radius: 999px;
  background: var(--proj-accent, var(--accent));
  transition: width 0.2s ease;
}
.stage-steps {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 6px;
}
.stage-step-row {
  display: flex;
  align-items: center;
  gap: 9px;
  padding: 6px 8px;
  border-radius: 9px;
  background: var(--page);
}
.stage-step-row.done .step-title {
  text-decoration: line-through;
  color: var(--muted);
}
.step-title {
  flex: 1;
  border: 0;
  background: transparent;
  padding: 0;
  text-align: left;
  color: var(--ink);
  font: inherit;
  font-size: 13.5px;
  cursor: pointer;
}
.step-doing {
  font-size: 11px;
  padding: 1px 7px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.step-due {
  font-size: 11.5px;
}
.step-due.overdue {
  color: #c06a4b;
  font-weight: 600;
}
.stage-quick-step {
  display: flex;
  align-items: center;
  gap: 8px;
  padding-top: 2px;
}
.stage-quick-step input {
  flex: 1;
  padding: 6px 10px;
  border-radius: 9px;
  border: 1px dashed var(--line);
  background: transparent;
  color: var(--ink);
  font: inherit;
  font-size: 13px;
}
.add-stage-bar {
  padding: 12px 14px;
  display: flex;
  align-items: center;
  gap: 10px;
}
.add-stage-bar input {
  flex: 1;
  padding: 8px 12px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 13.5px;
}
</style>
