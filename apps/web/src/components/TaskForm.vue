<script setup lang="ts">
import { computed, nextTick, reactive, ref } from 'vue';
import { Checkbox } from 'tdesign-vue-next';
import type { Task, Project, TaskCategory } from '../domain/model.ts';
import { createTask, taskProjectIssue, updateProject, upsertTask } from '../domain/tasks.ts';
import { addSeries, localTime, repeatDates, shiftDay } from '../domain/planner.ts';
import type { Frequency } from '../domain/planner.ts';
import { mergeTaskEdits } from '../domain/edits.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useDialogFocus } from './useDialogFocus.ts';
import DateField from './DateField.vue';
import SelectField from './SelectField.vue';
import UiIcon from './UiIcon.vue';
import { isDateRange, taskDateFields } from '../domain/taskSchedule.ts';
import type { ScheduleMode } from '../domain/taskSchedule.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = defineProps<{ task?: Task; parent?: Task; projectId?: string; scheduledOn?: string; projects: Project[] }>();
const emit = defineEmits<{ close: []; saved: [] }>();
const store = useWorkspace();
const { tx, categoryOptionsList, repeatOptionsList } = useWorkspaceI18n();
const dialog = useDialogFocus();
const form = reactive<{
  title: string;
  description: string;
  kind: Task['kind'];
  status: Task['status'];
  category: TaskCategory;
  projectId: string;
  scheduledOn: string;
  startOn: string;
  dueOn: string;
  important: boolean;
  urgent: boolean;
}>({
  title: props.task?.title ?? '',
  description: props.task?.description ?? '',
  kind: props.task?.kind ?? 'task',
  status: props.task?.status ?? 'todo',
  category: props.task?.category ?? 'work',
  projectId: props.task?.projectId ?? props.parent?.projectId ?? props.projectId ?? '',
  scheduledOn: props.task ? (props.task.scheduledOn ?? '') : (props.scheduledOn ?? ''),
  startOn: props.task?.startOn ?? '',
  dueOn: props.task?.dueOn ?? '',
  important: props.task?.important ?? false,
  urgent: props.task?.urgent ?? false,
});
function close() {
  if (!store.saving) emit('close');
}
const expanded = ref(!!props.task || !!props.parent);
const scheduleMode = ref<ScheduleMode>(props.task && isDateRange(props.task) ? 'range' : 'single');
function changeScheduleMode(mode: ScheduleMode) {
  if (mode === scheduleMode.value) return;
  if (mode === 'range') {
    if (!form.startOn) form.startOn = form.scheduledOn;
  } else if (!form.scheduledOn) form.scheduledOn = form.startOn;
  scheduleMode.value = mode;
  error.value = '';
}
const error = ref('');
const submitting = ref(false);
const canRepeat = computed(() => !props.task && !props.parent && scheduleMode.value === 'single' && form.kind === 'task');
const frequency = ref<Frequency>('none');
const count = ref(7),
  interval = ref(2);
const repeating = computed(() => canRepeat.value && frequency.value !== 'none');
const preview = computed(() => {
  if (!repeating.value) return null;
  try {
    const dates = repeatDates(form.scheduledOn, frequency.value, count.value, interval.value);
    return { last: dates.at(-1), error: '' };
  } catch (e) {
    return { last: '', error: (e as Error).message };
  }
});
const originalReminder = props.task?.reminderAt ? localTime(props.task.reminderAt) : '';
const reminder = ref(originalReminder);
const anchor = computed(() => (scheduleMode.value === 'single' ? form.scheduledOn : form.startOn));
function presetReminder(offset: number) {
  reminder.value = shiftDay(anchor.value, offset) + (offset === 0 ? 'T09:00' : 'T20:00');
}
function reminderValue() {
  if (!reminder.value) return null;
  if (reminder.value === originalReminder) return props.task!.reminderAt;
  const time = new Date(reminder.value);
  if (!Number.isFinite(time.getTime()) || localTime(time.toISOString()) !== reminder.value)
    throw new Error(tx('请检查提醒时间', 'Please check reminder time', 'リマインダー時刻を確認してください', '알림 시간을 확인해 주세요'));
  return time.toISOString();
}
const selectedProject = computed(() => props.projects.find((p) => p.id === form.projectId));
const projectIssue = computed(() => taskProjectIssue(selectedProject.value, form.status));
const projectOptions = computed(() => [
  { value: '', label: tx('个人待办', 'Personal', '個人タスク', '개인 할 일') },
  ...props.projects.map((p) => ({
    value: p.id,
    label:
      p.title +
      (p.status === 'completed'
        ? tx('（已完成）', ' (Completed)', '（完了）', ' (완료됨)')
        : p.status === 'archived'
          ? tx('（已归档）', ' (Archived)', '（アーカイブ）', ' (보관됨)')
          : ''),
    disabled: !!taskProjectIssue(p, form.status),
  })),
]);
async function restoreProject() {
  const selected = selectedProject.value;
  if (!selected || store.saving) return;
  error.value = '';
  try {
    await store.mutate((state) => {
      const current = state.projects.find((p) => p.id === selected.id);
      if (!current) throw new Error(tx('关联项目不存在', 'Project not found', 'プロジェクトが見つかりません', '프로젝트를 찾을 수 없습니다'));
      return current.status === 'completed' ? updateProject(state, { ...current, status: 'active' }) : state;
    });
  } catch (e) {
    error.value = e instanceof Error ? e.message : tx('恢复项目失败', 'Failed to reopen project', '再開に失敗しました', '복원에 실패했습니다');
  }
}
async function submit() {
  if (submitting.value || store.saving || projectIssue.value || preview.value?.error) return;
  submitting.value = true;
  error.value = '';
  try {
    const task = createTask({
      ...props.task,
      ...form,
      reminderAt: reminderValue(),
      projectId: form.projectId || null,
      parentId: props.parent?.id ?? props.task?.parentId ?? null,
      ...taskDateFields(scheduleMode.value, form),
    });
    const series = repeating.value ? { frequency: frequency.value, count: count.value, interval: interval.value } : null;
    await store.mutate((state) => {
      if (series) return addSeries(state, task, series.frequency, series.count, series.interval);
      const draft = props.task ? mergeTaskEdits(props.task, state.tasks.find((t) => t.id === props.task!.id), task) : task;
      return upsertTask(state, draft);
    });
    emit('saved');
  } catch (e) {
    error.value = e instanceof Error ? e.message : tx('未能保存', 'Could not save', '保存できませんでした', '저장하지 못했습니다');
    await nextTick();
    dialog.value?.querySelector('[role="alert"]')?.scrollIntoView({ block: 'nearest' });
  } finally {
    submitting.value = false;
  }
}
</script>

<template>
  <div class="dialog-backdrop drawer-layer" @click.self="close" @keydown.esc="close">
    <section ref="dialog" class="dialog task-note" role="dialog" aria-modal="true" aria-labelledby="task-form-title">
      <header class="drawer-heading">
        <h2 id="task-form-title">
          {{
            task
              ? tx('任务详情', 'Task Details', 'タスクの詳細', '할 일 상세')
              : parent
                ? tx('添加子任务', 'Add Subtask', 'サブタスクを追加', '하위 할 일 추가')
                : tx('添加任务', 'New Task', '新しいタスク', '새 할 일')
          }}
        </h2>
        <button type="button" class="plain-icon" :aria-label="tx('关闭任务表单', 'Close', '閉じる', '닫기')" :disabled="store.saving" @click="close">
          <UiIcon name="close" />
        </button>
      </header>
      <form class="drawer-form" @submit.prevent="submit">
        <div class="drawer-content">
          <label class="field title-field">
            <span class="sr-only">{{ tx('任务标题', 'Task title', 'タイトル', '할 일 제목') }}</span>
            <input
              v-model="form.title"
              autofocus
              required
              maxlength="200"
              :placeholder="tx('想要推进什么？', 'What would you like to move forward?', '何を進めますか？', '어떤 일을 진행할까요?')"
            />
          </label>
          <label class="field description-field">
            <span class="sr-only">{{ tx('补充说明', 'Notes', 'メモ', '메모') }}</span>
            <textarea
              v-model="form.description"
              rows="2"
              maxlength="5000"
              :placeholder="tx('添加任务说明…', 'Add notes or details…', '補足メモを追加…', '상세 설명이나 메모 추가…')"
            ></textarea>
          </label>
          <div v-if="projectIssue" class="form-error" role="status">
            <p>
              {{
                tx(
                  `“${selectedProject?.title}”已完成，暂时不能添加未完成任务。已填写的内容会保留。`,
                  `“${selectedProject?.title}” is completed. Reopen it or switch to Personal.`,
                  `「${selectedProject?.title}」は完了済みです。再開するか個人タスクに変更してください。`,
                  `“${selectedProject?.title}” 프로젝트는 완료 상태입니다. 다시 열거나 개인 할 일로 변경해 주세요.`,
                )
              }}
            </p>
            <button type="button" class="text-button mt-2" :disabled="store.saving" @click="restoreProject">
              {{ tx('恢复项目，保留草稿', 'Reopen project', 'プロジェクトを再開', '프로젝트 다시 열기') }}
            </button>
            <button v-if="!parent && !task?.parentId" type="button" class="text-button mt-2 ml-4" :disabled="store.saving" @click="form.projectId = ''; error = ''">
              {{ tx('改为个人待办', 'Switch to Personal', '個人タスクに変更', '개인 할 일로 변경') }}
            </button>
          </div>
          <div class="schedule-options">
            <h3><UiIcon name="calendar" />{{ tx('日期', 'Schedule', '日程', '일정') }}</h3>
            <div class="switch-row" role="group" :aria-label="tx('时间安排', 'Date mode', '日程モード', '날짜 유형')">
              <button type="button" :disabled="store.saving" :aria-pressed="scheduleMode === 'single'" @click="changeScheduleMode('single')">
                {{ tx('单日', 'Single Day', '単日', '하루') }}
              </button>
              <button type="button" :disabled="store.saving" :aria-pressed="scheduleMode === 'range'" @click="changeScheduleMode('range')">
                {{ tx('日期范围', 'Date Span', '期間', '기간') }}
              </button>
            </div>
          </div>
          <DateField v-if="scheduleMode === 'single'" v-model="form.scheduledOn" :label="tx('安排日期', 'Scheduled Date', '予定日', '예정일')" :disabled="store.saving" />
          <div v-else class="space-y-2">
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <DateField v-model="form.startOn" :label="tx('开始日期', 'Start Date', '開始日', '시작일')" :max="form.dueOn" :disabled="store.saving" />
              <DateField v-model="form.dueOn" :label="tx('截止日期', 'End Date', '終了日', '마감일')" :min="form.startOn" :disabled="store.saving" />
            </div>
            <p class="muted text-sm">
              {{
                tx(
                  '范围内每天都能看到同一件事，只需完成一次，不会每天重复创建。',
                  'Appears across the date span as a single task that only needs to be checked off once.',
                  '期間中毎日表示され、1回完了するだけで達成となります。',
                  '기간 동안 매일 표시되며 한 번만 완료 체크하면 됩니다.',
                )
              }}
            </p>
          </div>
          <div v-if="canRepeat" class="space-y-2">
            <SelectField v-model="frequency" :label="tx('重复安排', 'Repeat', '繰り返し', '반복')" :options="repeatOptionsList" :disabled="store.saving" />
            <template v-if="preview">
              <div class="flex gap-3">
                <label v-if="frequency === 'custom'" class="field">
                  {{ tx('间隔天数', 'Every N days', '間隔日数', '간격(일)') }}
                  <input v-model.number="interval" type="number" required min="1" max="365" />
                </label>
                <label class="field">
                  {{ tx('总次数（含首次）', 'Occurrences', '合計回数', '총 횟수') }}
                  <input v-model.number="count" type="number" required min="2" max="52" />
                </label>
              </div>
              <small v-if="preview.error" class="text-amber-800" role="status">{{ preview.error }}</small>
              <small v-else class="muted">
                {{
                  tx(
                    `至 ${preview.last}，共创建 ${count} 件独立任务。`,
                    `Creates ${count} independent tasks through ${preview.last}.`,
                    `${preview.last} まで計 ${count} 件のタスクを作成します。`,
                    `${preview.last}까지 총 ${count}개의 개별 할 일을 생성합니다.`,
                  )
                }}
              </small>
            </template>
          </div>
          <div class="space-y-2 reminder-field">
            <label class="field">
              <span><UiIcon name="bell" /> {{ tx('应用内提醒', 'In-App Reminder', 'アプリ内リマインダー', '앱 내 알림') }}</span>
              <input v-model="reminder" type="datetime-local" :disabled="store.saving" />
            </label>
            <div class="reminder-quick">
              <template v-if="anchor">
                <button type="button" @click="presetReminder(0)">{{ tx('当天 09:00', 'Same day 09:00', '当日 09:00', '당일 09:00') }}</button>
                <button v-if="anchor > '0001-01-01'" type="button" @click="presetReminder(-1)">
                  {{ tx('前一天 20:00', 'Day before 20:00', '前日 20:00', '전날 20:00') }}
                </button>
              </template>
              <button v-if="reminder" type="button" @click="reminder = ''">{{ tx('清除提醒', 'Clear', 'クリア', '알림 지우기') }}</button>
            </div>
            <small v-if="reminder" class="muted">
              {{
                tx(
                  '仅在打开回响时提示，错过的提醒会在下次打开时显示。',
                  'Notifies while EchoTodo is open; missed reminders appear next time you open the app.',
                  'アプリを開いている間に通知されます。見逃した通知は次回起動時に表示されます。',
                  '앱이 열려 있을 때 알려주며, 놓친 알림은 다음에 열 때 표시됩니다.',
                )
              }}
            </small>
          </div>
          <div class="drawer-pair">
            <SelectField v-model="form.category" :label="tx('活动类型', 'Category', 'カテゴリ', '활동 유형')" :options="categoryOptionsList" :disabled="store.saving" />
            <SelectField
              v-if="form.kind === 'task' && form.status !== 'done'"
              v-model="form.status"
              :label="tx('当前状态', 'Status', '状態', '현재 상태')"
              :options="[
                { value: 'todo', label: tx('待办', 'To Do', '未着手', '할 일') },
                { value: 'doing', label: tx('进行中', 'In Progress', '進行中', '진행 중') },
              ]"
              :disabled="store.saving"
            />
          </div>
          <fieldset class="priority-options">
            <legend>{{ tx('优先级', 'Priority', '優先度', '우선순위') }}</legend>
            <Checkbox v-model="form.important" :disabled="store.saving">{{ tx('重要', 'Important', '重要', '중요') }}</Checkbox>
            <Checkbox v-model="form.urgent" :disabled="store.saving">{{ tx('紧急', 'Urgent', '緊急', '긴급') }}</Checkbox>
          </fieldset>
          <button type="button" class="more-options" :aria-expanded="expanded" @click="expanded = !expanded">
            {{ tx('项目与截止日期', 'Project & Due Date', 'プロジェクトと期限', '프로젝트 및 마감일') }}<UiIcon name="down" />
          </button>
          <div v-if="expanded" class="space-y-4">
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <SelectField
                v-model="form.kind"
                :label="tx('类型', 'Type', '種類', '유형')"
                :options="[
                  { value: 'task', label: tx('普通待办', 'Standard Task', '通常タスク', '일반 할 일') },
                  { value: 'stage', label: tx('跨天总任务', 'Milestone / Parent', '親タスク（段階）', '상위 단계 할 일') },
                ]"
                :disabled="store.saving || !!parent || !!task?.parentId"
              />
              <SelectField
                v-model="form.projectId"
                :label="tx('所属项目', 'Project', 'プロジェクト', '소속 프로젝트')"
                :options="projectOptions"
                :filterable="true"
                :disabled="store.saving || !!parent || !!task?.parentId"
              />
            </div>
            <div v-if="scheduleMode === 'single'" class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <DateField v-if="form.startOn" v-model="form.startOn" :label="tx('原开始日期', 'Start Date', '開始日', '시작일')" :max="form.dueOn" :disabled="store.saving" />
              <DateField v-model="form.dueOn" :label="tx('截止日期（可选）', 'Due Date (optional)', '期限日（任意）', '마감일(선택)')" :min="form.startOn" :disabled="store.saving" />
            </div>
          </div>
          <div v-if="error" role="alert" class="form-error">
            <p>{{ error }}</p>
            <button v-if="store.error && !projectIssue" type="button" class="text-button mt-2" :disabled="store.loading || store.saving" @click="store.reload">
              {{ tx('刷新数据，保留草稿', 'Reload data (keep draft)', '再読み込み', '데이터 새로고침') }}
            </button>
          </div>
        </div>
        <div class="dialog-actions">
          <button type="button" class="button secondary" :disabled="store.saving" @click="close">
            {{ tx('取消', 'Cancel', 'キャンセル', '취소') }}
          </button>
          <button class="button" :disabled="submitting || store.saving || !!projectIssue || !!preview?.error">
            {{
              submitting
                ? tx('保存中…', 'Saving…', '保存中…', '저장 중…')
                : task
                  ? tx('保存修改', 'Save Changes', '変更を保存', '변경사항 저장')
                  : repeating
                    ? tx(`创建 ${count} 件任务`, `Create ${count} Tasks`, `${count} 件作成`, `${count}개 생성`)
                    : tx('创建任务', 'Create Task', 'タスクを作成', '할 일 만들기')
            }}
          </button>
        </div>
      </form>
    </section>
  </div>
</template>
