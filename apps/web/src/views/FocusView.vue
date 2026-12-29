<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { Button, Dialog, InputNumber, RadioGroup } from 'tdesign-vue-next';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import type { FocusMode } from '../domain/pomodoro.ts';
import { setTaskCompletion } from '../domain/tasks.ts';
import { activeFocusSelection } from '../domain/pomodoro.ts';
import SelectField from '../components/SelectField.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const workspace = useWorkspace();
const focus = usePomodoro();
const route = useRoute();
const { tx, categoryLabelsMap, fmtClock } = useWorkspaceI18n();
const mode = ref<FocusMode>('focus');
const selectedTask = ref('');
const focusMinutes = ref(25);
const breakMinutes = ref(5);
const ending = ref(false);
const localError = ref('');
const settingsForm = ref<HTMLFormElement>();
onMounted(() => {
  const inputs = settingsForm.value?.querySelectorAll('input');
  if (inputs?.[0]) {
    inputs[0].id = 'focus-minutes';
    inputs[0].setAttribute('aria-label', 'Focus minutes');
  }
  if (inputs?.[1]) {
    inputs[1].id = 'break-minutes';
    inputs[1].setAttribute('aria-label', 'Break minutes');
  }
});
const session = computed(() => focus.state.session);
const active = computed(() => !!session.value && session.value.status !== 'completed');
const disabled = computed(() => !focus.ready || focus.loading || focus.saving);
const eligibleTasks = computed(() =>
  workspace.state.tasks.filter((task) => task.status !== 'done' && !workspace.state.tasks.some((child) => child.parentId === task.id)),
);
const taskOptions = computed(() => [
  { value: '', label: tx('不关联任务 · 独立专注', 'No linked task · Free focus', 'タスク未指定 · 単独集中', '연결할 일 없음 · 자유 집중') },
  ...eligibleTasks.value.map((task) => ({ value: task.id, label: `${task.title} · ${categoryLabelsMap.value[task.category || 'work']}` })),
]);
const entertainmentBudget = computed(() => workspace.state.settings.dailyEntertainmentMinutes);
const entertainmentUsed = computed(() => Math.floor(focus.entertainment.usedMs / 60000));
const entertainmentRemaining = computed(() => Math.ceil(focus.entertainment.remainingMs / 60000));
const entertainmentMessage = computed(() =>
  focus.entertainment.level === 'reached'
    ? focus.needsEntertainmentConfirmation
      ? tx('已经达到今日预算，继续娱乐需主动确认。', 'Daily leisure budget reached — confirm to continue.', '本日の目安に達しました。続ける場合は確認してください。', '오늘 예산에 도달했습니다. 계속하려면 확인해 주세요.')
      : session.value?.taskCategory === 'entertainment' && active.value
        ? tx('你已主动选择继续，时间仍会如实记录。', 'Continuing by choice — duration is still logged.', '継続を選択しました。時間はそのまま記録されます。', '직접 계속하기를 선택했으며 시간은 그대로 기록됩니다.')
        : tx('今日已达到预算，新一轮娱乐会提醒你确认。', 'Daily budget reached; next leisure session will ask to confirm.', '本日の目安に達しました。', '오늘 여가 예산에 도달했습니다.')
    : tx(
        `剩余约 ${entertainmentRemaining.value} 分钟${focus.entertainment.level === 'near' ? '，已接近预算，准备收尾吧。' : '。'}`,
        `About ${entertainmentRemaining.value} min remaining${focus.entertainment.level === 'near' ? ' — wrapping up soon.' : '.'}`,
        `残り約 ${entertainmentRemaining.value} 分${focus.entertainment.level === 'near' ? '（目安に近づいています）' : ''}`,
        `약 ${entertainmentRemaining.value}분 남음${focus.entertainment.level === 'near' ? ' (마무리할 시간입니다)' : ''}`,
      ),
);
watch(
  () => [focus.state.settings.focusMinutes, focus.state.settings.breakMinutes],
  () => {
    focusMinutes.value = focus.state.settings.focusMinutes;
    breakMinutes.value = focus.state.settings.breakMinutes;
  },
  { immediate: true },
);
watch(
  [() => session.value?.status, () => session.value?.mode, () => session.value?.taskId],
  () => {
    const selection = activeFocusSelection(session.value);
    if (selection) {
      mode.value = selection.mode;
      selectedTask.value = selection.taskId;
    }
  },
  { immediate: true },
);
watch(
  () => route.query.task,
  (value) => {
    localError.value = '';
    if (typeof value !== 'string') return;
    if (active.value && session.value?.taskId !== value) {
      localError.value = tx('当前已有计时，请先结束这一轮再切换任务。', 'Finish the active timer before switching tasks.', '現在のタイマーを終了してからタスクを切り替えてください。', '진행 중인 타이머를 마친 뒤 할 일을 전환해 주세요.');
      return;
    }
    if (eligibleTasks.value.some((task) => task.id === value)) {
      selectedTask.value = value;
      if (!active.value) mode.value = 'focus';
    } else localError.value = tx('这个任务已完成或暂时找不到，可选择其他任务或独立专注。', 'That task is already completed or unavailable.', 'そのタスクは完了済みか見つかりません。', '이미 완료되었거나 찾을 수 없는 할 일입니다.');
  },
  { immediate: true },
);
const displayTime = computed(() => {
  if (session.value && (active.value || session.value.mode === mode.value)) return focus.timeLabel;
  const minutes = mode.value === 'focus' ? focus.state.settings.focusMinutes : focus.state.settings.breakMinutes;
  if (mode.value === 'countup') return '00:00';
  return `${String(minutes).padStart(2, '0')}:00`;
});
const progress = computed(() =>
  !session.value || session.value.mode === 'countup' || session.value.mode !== mode.value
    ? 0
    : Math.min(100, Math.max(0, (1 - focus.remaining / session.value.durationMs) * 100)),
);
const statusLabel = computed(() => {
  if (session.value?.status === 'completed' && session.value.mode === mode.value)
    return tx('本轮已结束', 'Round Complete', 'ラウンド完了', '라운드 종료');
  if (session.value?.status === 'paused') return tx('已暂停', 'Paused', '一時停止中', '일시정지됨');
  if (!active.value)
    return mode.value === 'break'
      ? tx('准备休息', 'Ready for Break', '休憩の準備', '휴식 준비')
      : tx('准备开始', 'Ready to Focus', '開始の準備', '시작 준비');
  if (mode.value === 'break') return tx('休息中', 'Resting', '休憩中', '휴식 중');
  return session.value?.taskCategory === 'entertainment'
    ? tx('娱乐计时中', 'Leisure Timer', '娯楽タイマー', '여가 시간 측정 중')
    : tx('专注中', 'Focusing', '集中中', '집중 중');
});
const dialAngle = computed(() => (mode.value === 'countup' ? (focus.elapsed % 60000) * 0.006 : progress.value * 3.6));
async function run(action: () => Promise<void>) {
  localError.value = '';
  try {
    await action();
  } catch (e) {
    localError.value = e instanceof Error ? e.message : tx('操作未保存，请重试', 'Action failed, please retry', '保存できませんでした', '저장되지 않았습니다');
  }
}
async function start() {
  const task = (mode.value === 'focus' || mode.value === 'countup') && selectedTask.value ? eligibleTasks.value.find((t) => t.id === selectedTask.value) : null;
  if ((mode.value === 'focus' || mode.value === 'countup') && selectedTask.value && !task) {
    localError.value = tx('所选任务已完成或不存在，请重新选择。', 'Selected task is no longer pending.', '選択したタスクは既に完了しています。', '선택한 할 일이 이미 완료되었습니다.');
    return;
  }
  await run(() => focus.start(mode.value, task ? { id: task.id, title: task.title, category: task.category } : null));
}
const recordsOnStop = computed(() => session.value?.mode === 'countup' || session.value?.taskCategory === 'entertainment');
async function finish() {
  await run(() => (recordsOnStop.value ? focus.stop() : focus.reset()));
  if (!focus.error) ending.value = false;
}
function changeMode(value: unknown) {
  if (active.value || (value !== 'focus' && value !== 'break' && value !== 'countup')) return;
  mode.value = value;
}
const presets = computed(() => (mode.value === 'break' ? [5, 10, 15] : [15, 25, 45, 60]));
const activePreset = computed(() => (mode.value === 'break' ? focus.state.settings.breakMinutes : focus.state.settings.focusMinutes));
async function pickPreset(mins: number) {
  if (disabled.value || active.value) return;
  if (mode.value === 'break') {
    breakMinutes.value = mins;
    await run(() => focus.configure({ focusMinutes: focus.state.settings.focusMinutes, breakMinutes: mins }));
  } else {
    focusMinutes.value = mins;
    await run(() => focus.configure({ focusMinutes: mins, breakMinutes: focus.state.settings.breakMinutes }));
  }
}
const completedLinkedTask = computed(() => {
  if (!session.value || session.value.status !== 'completed' || session.value.mode !== 'focus' || !session.value.taskId) return null;
  const t = workspace.state.tasks.find((item) => item.id === session.value?.taskId);
  return t && t.status !== 'done' ? t : null;
});
async function completeLinkedAfterFocus() {
  const t = completedLinkedTask.value;
  if (!t || workspace.saving) return;
  try {
    await workspace.mutate((s) => setTaskCompletion(s, t.id, true, new Date().toISOString()));
    workspace.notice = tx(`已完成「${t.title}」`, `Completed “${t.title}”`, `「${t.title}」を完了しました`, `“${t.title}” 완료`);
  } catch {
    /* workspace retains visible error */
  }
}
async function startBreakAfterFocus() {
  if (disabled.value || active.value) return;
  mode.value = 'break';
  await run(() => focus.start('break', null));
}
async function saveSettings() {
  await run(() => focus.configure({ focusMinutes: focusMinutes.value, breakMinutes: breakMinutes.value }));
}
function clockTime(value: number) {
  return fmtClock(value);
}
function durationLabel(value: number) {
  const seconds = Math.floor(value / 1000);
  const mins = Math.floor(seconds / 60);
  const rem = seconds % 60;
  if (seconds < 60) return tx(`${seconds} 秒`, `${seconds}s`, `${seconds}秒`, `${seconds}초`);
  return rem
    ? tx(`${mins} 分钟 ${rem} 秒`, `${mins}m ${rem}s`, `${mins}分${rem}秒`, `${mins}분 ${rem}초`)
    : tx(`${mins} 分钟`, `${mins} min`, `${mins}分`, `${mins}분`);
}
</script>

<template>
  <div class="sketch-workspace focus-page">
    <header class="page-heading">
      <h1>{{ tx('番茄钟', 'Pomodoro', 'ポモドーロ', '뽀모도로') }}</h1>
      <RouterLink to="/today" class="text-button focus-return">
        <svg aria-hidden="true" viewBox="0 0 24 24"><path d="M20 12H4m6-6-6 6 6 6" /></svg>
        {{ tx('回到清单', 'Back to Today', '今日のリストへ', '오늘 목록으로') }}
      </RouterLink>
    </header>
    <div class="focus-layout">
      <section class="focus-paper" :aria-label="tx('专注计时', 'Focus Timer', '集中タイマー', '집중 타이머')">
        <RadioGroup
          :value="mode"
          :options="[
            { label: tx('倒计时', 'Countdown', 'カウントダウン', '카운트다운'), value: 'focus' },
            { label: tx('正计时', 'Stopwatch', 'カウントアップ', '스톱워치'), value: 'countup' },
            { label: tx('短休息', 'Break', '小休憩', '짧은 휴식'), value: 'break' },
          ]"
          theme="button"
          variant="default-filled"
          :disabled="disabled || active"
          @change="changeMode"
        />
        <div v-if="!active && mode !== 'countup'" class="focus-preset-row" role="group" aria-label="Presets">
          <button
            v-for="mins in presets"
            :key="mins"
            type="button"
            class="focus-preset-pill"
            :class="{ active: activePreset === mins }"
            :disabled="disabled"
            @click="pickPreset(mins)"
          >
            {{ tx(`${mins} 分钟`, `${mins}m`, `${mins}分`, `${mins}분`) }}
          </button>
        </div>
        <div class="focus-task-field">
          <SelectField
            v-if="!active && mode !== 'break'"
            v-model="selectedTask"
            :label="tx('这轮准备做什么', 'Focus Target', 'このラウンドで取り組むこと', '이번 라운드 집중 목표')"
            :options="taskOptions"
            :disabled="disabled"
            filterable
          />
          <div v-else class="focus-current-task">
            <span>{{ mode === 'break' ? tx('短休息', 'Short Break', '小休憩', '짧은 휴식') : tx('当前任务', 'Current Task', '現在のタスク', '현재 할 일') }}</span>
            <strong>{{
              mode === 'break'
                ? tx('喝口水，活动一下', 'Sip some water & stretch', 'お茶を飲んでひと休み', '물 한 잔 마시며 스트레칭하기')
                : session?.taskTitle || tx('独立专注', 'Free Focus', '単独集中', '자유 집중')
            }}</strong>
          </div>
        </div>
        <div
          class="focus-dial"
          :class="{ 'is-rest': mode === 'break', 'is-running': session?.status === 'running' }"
          role="timer"
          :aria-label="displayTime"
          aria-live="off"
        >
          <svg aria-hidden="true" class="focus-ring" viewBox="0 0 320 320">
            <g class="focus-pencil-outline">
              <path d="M164 5C79 2 8 67 5 156 2 244 70 317 160 315c83 1 154-66 155-154C317 67 242 2 149 5" />
              <path d="M36 64Q79 3 158 7M288 250c-23 36-73 66-123 63M7 177c.5 23 11 57 27 74" opacity=".45" />
            </g>
            <circle cx="160" cy="160" r="148" class="focus-ring-track" />
            <circle
              v-if="progress > 0"
              cx="160"
              cy="160"
              r="148"
              class="focus-ring-value"
              pathLength="100"
              :stroke-dasharray="progress + ' 100'"
              transform="rotate(-90 160 160)"
            />
            <line
              v-for="n in 60"
              :key="n"
              x1="160"
              y1="26"
              x2="160"
              :y2="n % 5 === 0 ? 34 : 30"
              :transform="'rotate(' + n * 6 + ' 160 160)'"
              :class="n % 5 === 0 ? 'focus-ring-hour' : 'focus-ring-tick'"
            />
            <circle cx="160" cy="12" r="6" class="focus-ring-marker" :transform="'rotate(' + dialAngle + ' 160 160)'" />
          </svg>
          <div class="focus-dial-content">
            <svg class="focus-sketch" aria-hidden="true" viewBox="0 0 68 54">
              <g v-if="mode === 'break'">
                <path class="sketch-shadow" d="M9 43q15-3 46 0l-6 3-37 .6 10 2 22-.3" />
                <path d="M47 23c17-6 16 13-.8 12" class="sketch-line" />
                <path class="sketch-cup" d="M13 19.5q16-4 36-1-1 22-11 24.5l-13 .4Q15 42 13 19.5Z" />
                <path class="sketch-line" d="M13 19.5q0 19 11 24 7 1 15-.5c7-3 9-17 10-25q-22-3-36 1.5Zm.3.2q18 5 34.7-.8M19 26l4 9m-1-7 2 5" />
                <path class="sketch-steam" d="M24 12c3-4-5-4 0-9m7 10c5-5-4-6 2-11m5 10c3-3-3-3 1-7" />
              </g>
              <g v-else>
                <path class="sketch-shadow" d="M12 45q14 3 44-1l-34 4 26-.2-16 2" />
                <path class="sketch-tomato" d="M34 14C19 8 8 21 13 34q6 16 24 11c11 2 21-8 19-20-2-10-12-14-22-11Z" />
                <path class="sketch-shade" d="M12 28c4 13 24 17 35 8q7-6 8-13c3 13-6 24-18 22Q13 49 12 28Z" />
                <path class="sketch-line" d="M34 14C19 8 8 22 13 34q6 16 23 11c11 2 22-8 20-20-2-10-13-15-22-11Z" />
                <path class="sketch-line" d="M34 15Q34 11 37 5m-4 7-9-4 4 6-9 2 10 1-3 6 8-5 6 4-1-5 9-1-10-3 5-4-7 2" />
                <path class="sketch-hatch" d="M37 41l3-2m1 2 5-4m-1 3 5-5m-2 4 3-3M9 28q-1 5 3 11M55 18q4 5 3.6 9" />
                <path class="sketch-highlight" d="M18 27q.3-3 3-5m-3.2 9v.5" />
              </g>
            </svg>
            <span class="focus-time" :class="{ 'long-time': displayTime.length > 6 }">{{ displayTime }}</span>
            <p class="focus-status">{{ statusLabel }}</p>
            <p class="focus-duration">
              {{
                mode === 'countup'
                  ? tx('已累计', 'Elapsed', '経過時間', '누적 시간')
                  : mode === 'break'
                    ? tx(`休息 ${focus.state.settings.breakMinutes} 分钟`, `${focus.state.settings.breakMinutes}m break`, `休憩 ${focus.state.settings.breakMinutes}分`, `휴식 ${focus.state.settings.breakMinutes}분`)
                    : tx(`专注 ${focus.state.settings.focusMinutes} 分钟`, `${focus.state.settings.focusMinutes}m focus`, `集中 ${focus.state.settings.focusMinutes}分`, `집중 ${focus.state.settings.focusMinutes}분`)
              }}
            </p>
          </div>
        </div>
        <div class="focus-controls">
          <Button v-if="!active" theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="start">
            <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M6 3.5 16.5 10 6 16.5Z" /></svg>
            {{
              mode === 'break'
                ? tx('开始休息', 'Start Break', '休憩を始める', '휴식 시작')
                : mode === 'countup'
                  ? tx('开始正计时', 'Start Stopwatch', '計測を始める', '스톱워치 시작')
                  : tx('开始专注', 'Start Focus', '集中を始める', '집중 시작')
            }}
          </Button>
          <Button v-else theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="run(session?.status === 'running' ? () => focus.pause() : () => focus.resume())">
            <svg viewBox="0 0 20 20" aria-hidden="true">
              <path v-if="session?.status === 'running'" d="M5 4h3v12H5zm7 0h3v12h-3Z" />
              <path v-else d="M6 3.5 16.5 10 6 16.5Z" />
            </svg>
            {{
              session?.status === 'running'
                ? tx('暂停', 'Pause', '一時停止', '일시정지')
                : tx('继续', 'Resume', '再開', '계속하기')
            }}
          </Button>
          <Button v-if="active" variant="outline" size="large" :disabled="disabled" @click="ending = true">
            {{ tx('结束这一轮', 'End Round', '終了する', '이번 라운드 종료') }}
          </Button>
          <Button v-else-if="session" variant="outline" size="large" :disabled="disabled" @click="run(() => focus.reset())">
            {{ tx('重置', 'Reset', 'リセット', '초기화') }}
          </Button>
        </div>
        <div v-if="!active && session?.status === 'completed' && session.mode === 'focus'" class="focus-after-card" role="status">
          <span class="focus-after-title">✦ {{ tx('本轮专注已完成', 'Focus round finished!', '集中ラウンド完了！', '이번 집중을 마쳤어요!') }}</span>
          <button v-if="completedLinkedTask" type="button" class="button" :disabled="workspace.saving" @click="completeLinkedAfterFocus">
            ✓ {{ tx(`顺手完成「${completedLinkedTask.title}」`, `Mark “${completedLinkedTask.title}” Done`, `「${completedLinkedTask.title}」を完了にする`, `“${completedLinkedTask.title}” 완료 체크`) }}
          </button>
          <button type="button" class="button secondary" :disabled="disabled" @click="startBreakAfterFocus">
            ☕ {{ tx(`休息 ${focus.state.settings.breakMinutes} 分钟`, `Take ${focus.state.settings.breakMinutes}m Break`, `${focus.state.settings.breakMinutes}分休憩する`, `${focus.state.settings.breakMinutes}분 휴식하기`) }}
          </button>
        </div>
        <p class="focus-save-note" :class="{ 'is-empty': !focus.notice && !localError }" :role="localError ? 'alert' : focus.notice ? 'status' : undefined">
          {{ localError || focus.notice || ' ' }}
        </p>
        <p class="focus-footnote">
          {{
            tx(
              '切换页面可继续计时，刷新后自动恢复。关闭网页或休眠可能错过提醒。',
              'Timer keeps running across tabs and recovers after reload.',
              'ページを移動しても計測は続き、再読み込み後も自動復元されます。',
              '페이지를 이동해도 타이머는 계속되며 새로고침 후에도 자동 복구됩니다.',
            )
          }}
        </p>
      </section>
      <aside class="focus-side">
        <section class="focus-summary-paper" :aria-label="tx('今日计时统计', 'Today’s Focus Stats', '今日の記録', '오늘 집중 통계')">
          <h2>{{ tx('今天的计时', 'Today’s Focus', '今日の計測', '오늘의 집중') }}</h2>
          <div class="focus-statistics">
            <div>
              <strong>{{ focus.summary.rounds }}<small> {{ tx('轮', 'rounds', '回', '회') }}</small></strong>
              <span>{{ tx('计时记录', 'Sessions', 'セッション', '완료 세션') }}</span>
            </div>
            <div>
              <strong>{{ focus.summary.minutes }}<small> {{ tx('分钟', 'min', '分', '분') }}</small></strong>
              <span>{{ tx('累计时长', 'Total Time', '合計時間', '누적 시간') }}</span>
            </div>
          </div>
        </section>
        <section class="focus-settings-paper">
          <h2>{{ tx('时长设置', 'Timer Duration', '時間設定', '시간 설정') }}</h2>
          <form ref="settingsForm" @submit.prevent="saveSettings">
            <div>
              <label for="focus-minutes">{{ tx('专注（分钟）', 'Focus (min)', '集中（分）', '집중 (분)') }}</label>
              <InputNumber v-model="focusMinutes" :min="1" :max="180" :decimal-places="0" :disabled="disabled || active" theme="column" />
            </div>
            <div>
              <label for="break-minutes">{{ tx('休息（分钟）', 'Break (min)', '休憩（分）', '휴식 (분)') }}</label>
              <InputNumber v-model="breakMinutes" :min="1" :max="60" :decimal-places="0" :disabled="disabled || active" theme="column" />
            </div>
            <Button type="submit" variant="outline" :disabled="disabled || active" :loading="focus.saving">
              {{ tx('保存时长', 'Save Durations', '設定を保存', '시간 저장') }}
            </Button>
          </form>
          <p>
            {{
              active
                ? tx('结束当前计时后可调整。', 'End the active timer to adjust durations.', 'タイマー終了後に変更できます。', '현재 타이머 종료 후 변경할 수 있습니다.')
                : tx('保存后下一轮生效，需手动开始。', 'Applies to the next round; never auto-starts.', '次のラウンドから適用されます。', '다음 라운드부터 적용되며 자동 시작되지 않습니다.')
            }}
          </p>
        </section>
        <section class="focus-summary-paper entertainment-budget" :aria-label="tx('今日娱乐时间', 'Leisure Budget', '娯楽時間目安', '오늘 여가 시간')">
          <header>
            <h2>{{ tx('今天的娱乐时间', 'Today’s Leisure', '今日の娯楽時間', '오늘의 여가 시간') }}</h2>
            <RouterLink to="/settings" class="text-button">{{ tx('调整预算', 'Edit Budget', '目安を変更', '예산 조정') }}</RouterLink>
          </header>
          <p class="budget-number">
            <strong>{{ entertainmentUsed }}</strong> / {{ entertainmentBudget }} {{ tx('分钟', 'min', '分', '분') }}
          </p>
          <div
            class="progress-track"
            role="progressbar"
            :aria-valuenow="Math.min(100, entertainmentBudget ? (focus.entertainment.usedMs / focus.entertainment.budgetMs) * 100 : 0)"
            aria-valuemin="0"
            aria-valuemax="100"
          >
            <div :style="{ width: `${entertainmentBudget ? Math.min(100, (focus.entertainment.usedMs / focus.entertainment.budgetMs) * 100) : 0}%` }"></div>
          </div>
          <p>{{ entertainmentMessage }}</p>
        </section>
      </aside>
    </div>
    <section class="focus-records" :aria-label="tx('今日专注记录', 'Today’s Sessions', '今日の履歴', '오늘 집중 기록')">
      <div class="section-heading">
        <h2>{{ tx('今日记录', 'Today’s Log', '今日の履歴', '오늘 기록') }}</h2>
        <span class="muted">{{ focus.today }}</span>
      </div>
      <p v-if="!focus.todayRecords.length" class="muted">
        {{ tx('还没有完成的专注轮次，先从一件小事开始。', 'No completed sessions today yet — start with one small step.', 'まだ完了したラウンドはありません。小さな一歩から始めましょう。', '아직 완료된 집중 기록이 없습니다. 작은 일 하나부터 시작해 보세요.') }}
      </p>
      <ol v-else>
        <li v-for="record in focus.todayRecords" :key="record.id">
          <span class="focus-record-check" aria-hidden="true">✓</span>
          <span class="focus-record-title">{{ record.taskTitle }}</span>
          <span>{{ durationLabel(record.durationMs) }}</span>
          <time :datetime="new Date(record.completedAt).toISOString()">{{ clockTime(record.completedAt) }}</time>
        </li>
      </ol>
    </section>
    <Dialog
      v-model:visible="ending"
      :header="tx('结束这一轮？', 'End this round?', 'このラウンドを終了しますか？', '이번 라운드를 종료할까요?')"
      :confirm-btn="{ content: recordsOnStop ? tx('结束并记录', 'End & Log', '終了して記録', '종료 및 기록') : tx('结束计时', 'End Timer', '終了する', '타이머 종료'), loading: focus.saving, disabled: focus.loading }"
      :cancel-btn="tx('继续这一轮', 'Keep Going', '続ける', '계속하기')"
      :close-on-overlay-click="false"
      @confirm="finish"
    >
      <p>
        {{
          recordsOnStop
            ? tx('这次会记录实际计时时长，任务状态保持不变。', 'Elapsed time will be logged; task completion stays unchanged.', '経過時間を記録します。タスクの完了状態は変わりません。', '실제 측정 시간을 기록하며 할 일 완료 상태는 유지됩니다.')
            : tx('中途结束不会计入完成轮数，任务状态保持不变。', 'Stopping early discards this countdown; task status stays unchanged.', '途中終了は完了回数に含まれません。', '중도 종료 시 완료 횟수에 포함되지 않습니다.')
        }}
      </p>
    </Dialog>
    <BottomHorizonScene scene="focus" position="center 50%" :height="220" />
  </div>
</template>

<style scoped>
.focus-page .page-heading,
.focus-page .focus-layout,
.focus-page .focus-records {
  max-width: 1040px;
  margin-inline: auto;
}
.focus-page .page-heading {
  margin: 12px auto 14px;
}
.focus-page .focus-paper {
  padding: 18px 22px 16px;
}
.focus-page .focus-task-field {
  margin-top: 12px;
  min-height: 54px;
}
.focus-page .focus-dial {
  width: clamp(210px, 27vh, 244px);
  margin: 10px auto 12px;
}
.focus-page .focus-records {
  margin-top: 14px;
  padding: 14px 18px;
  background: color-mix(in srgb, var(--surface) 88%, transparent);
  backdrop-filter: blur(4px);
}
.focus-preset-row {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 8px;
  margin-top: 10px;
}
.focus-preset-pill {
  padding: 3px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--muted);
  font-size: 12px;
  font-weight: 500;
  cursor: pointer;
  transition: background 0.15s, border-color 0.15s, color 0.15s;
}
.focus-preset-pill.active {
  background: color-mix(in srgb, var(--accent) 15%, var(--surface));
  border-color: color-mix(in srgb, var(--accent) 48%, var(--line));
  color: var(--accent);
  font-weight: 600;
}
.focus-after-card {
  margin-top: 14px;
  padding: 10px 14px;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, var(--warm, #b87d1c) 35%, var(--line));
  background: color-mix(in srgb, var(--butter, #ffe59e) 26%, var(--surface));
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: center;
  gap: 10px;
}
.focus-after-title {
  font-size: 12.5px;
  font-weight: 600;
  color: var(--ink);
}
</style>
