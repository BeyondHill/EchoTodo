<script setup lang="ts">
import { computed, ref } from 'vue';
import type { Habit, HabitColor, HabitFrequency, HabitStatus } from '../domain/model.ts';
import {
  HABIT_COLORS,
  HABIT_COLOR_HEX,
  HABIT_COLOR_LABELS,
  HABIT_FREQUENCY_LABELS,
  HABIT_STATUS_LABELS,
  checkInHabit,
  createHabit,
  dailyHabitSummary,
  deleteHabit,
  habitFrequencyCaption,
  habitMonthCount,
  habitWeekCount,
  habitWeekGoal,
  isHabitCheckedOn,
  nextHabitMilestoneHint,
  recentCheckinDays,
  upsertHabit,
} from '../domain/habits.ts';
import { localDate } from '../domain/views.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from '../components/UiIcon.vue';

const store = useWorkspace();
const today = computed(() => localDate());
const filter = ref<'active' | 'inactive'>('active');

const allHabits = computed(() => store.state.habits ?? []);
const activeHabits = computed(() => allHabits.value.filter((h) => h.status === 'active'));
const inactiveHabits = computed(() => allHabits.value.filter((h) => h.status !== 'active'));
const visibleHabits = computed(() => (filter.value === 'active' ? activeHabits.value : inactiveHabits.value));

const summary = computed(() => dailyHabitSummary(store.state, today.value));
const totalCheckins = computed(() => allHabits.value.reduce((sum, h) => sum + h.checkins.length, 0));
const monthCheckins = computed(() =>
  allHabits.value.reduce((sum, h) => sum + habitMonthCount(h, today.value), 0),
);
const recentDays = computed(() => recentCheckinDays(today.value, 14));

const editorOpen = ref(false);
const editingHabit = ref<Habit | null>(null);
const draftTitle = ref('');
const draftNote = ref('');
const draftColor = ref<HabitColor>('ocean');
const draftFrequency = ref<HabitFrequency>('daily');
const draftWeeklyTarget = ref(3);
const draftStatus = ref<HabitStatus>('active');
const formError = ref('');

function openEditor(habit?: Habit) {
  editingHabit.value = habit ?? null;
  draftTitle.value = habit?.title ?? '';
  draftNote.value = habit?.note ?? '';
  draftColor.value = habit?.color ?? 'ocean';
  draftFrequency.value = habit?.frequency ?? 'daily';
  draftWeeklyTarget.value = habit?.weeklyTarget ?? 3;
  draftStatus.value = habit?.status ?? 'active';
  formError.value = '';
  editorOpen.value = true;
}

function closeEditor() {
  if (store.saving) return;
  editorOpen.value = false;
  editingHabit.value = null;
  formError.value = '';
}

async function saveHabit() {
  if (store.saving) return;
  formError.value = '';
  try {
    const base = editingHabit.value;
    const habit: Habit = base
      ? {
          ...base,
          title: draftTitle.value,
          note: draftNote.value,
          color: draftColor.value,
          frequency: draftFrequency.value,
          weeklyTarget: draftWeeklyTarget.value,
          status: draftStatus.value,
        }
      : createHabit({
          title: draftTitle.value,
          note: draftNote.value,
          color: draftColor.value,
          frequency: draftFrequency.value,
          weeklyTarget: draftWeeklyTarget.value,
          status: 'active',
        });
    await store.mutate((state) => upsertHabit(state, habit));
    editorOpen.value = false;
    editingHabit.value = null;
  } catch (e) {
    formError.value = e instanceof Error ? e.message : '保存失败，请稍后重试';
  }
}

async function checkInToday(habit: Habit) {
  if (store.saving || habit.status !== 'active' || isHabitCheckedOn(habit, today.value)) return;
  try {
    await store.mutate((state) => checkInHabit(state, habit.id, today.value, today.value));
  } catch {
    /* store keeps visible error */
  }
}

async function setHabitStatus(habit: Habit, status: HabitStatus) {
  if (store.saving) return;
  try {
    await store.mutate((state) => upsertHabit(state, { ...habit, status }));
  } catch {
    /* store keeps visible error */
  }
}

async function removeHabit(habit: Habit) {
  if (store.saving) return;
  if (!window.confirm(`确认删除「${habit.title}」及其 ${habit.checkins.length} 天打卡记录？`)) return;
  try {
    await store.mutate((state) => deleteHabit(state, habit.id));
  } catch {
    /* store keeps visible error */
  }
}
</script>

<template>
  <div class="sketch-workspace habits-page">
    <header class="page-heading">
      <div>
        <p class="eyebrow">念念不忘，必有回响</p>
        <h1>打卡</h1>
      </div>
      <div class="heading-actions">
        <button class="button" :disabled="store.saving" @click="openEditor()">
          <UiIcon name="plus" /><span>新建习惯</span>
        </button>
      </div>
    </header>

    <div class="review-stats">
      <div><small>今日已打卡</small><span><b>{{ summary.checked }}</b> / {{ summary.total }} 项</span></div>
      <div><small>本月回响</small><span><b>{{ monthCheckins }}</b> 次</span></div>
      <div><small>累计打卡</small><span><b>{{ totalCheckins }}</b> 天次</span></div>
    </div>

    <div class="habits-toolbar">
      <div class="switch-row" role="group" aria-label="习惯筛选">
        <button type="button" :aria-pressed="filter === 'active'" @click="filter = 'active'">
          进行中（{{ activeHabits.length }}）
        </button>
        <button type="button" :aria-pressed="filter === 'inactive'" @click="filter = 'inactive'">
          暂歇与归档（{{ inactiveHabits.length }}）
        </button>
      </div>
      <p class="muted habits-tip">不惩罚中断，只记录每次点亮；仅支持当天打卡，打卡后不可取消。</p>
    </div>

    <section v-if="!visibleHabits.length" class="surface habits-empty">
      <img src="../assets/sprout.svg" width="52" height="52" alt="" aria-hidden="true" />
      <h2>{{ filter === 'active' ? '还没有进行中的习惯' : '还没有暂歇或归档的习惯' }}</h2>
      <p class="muted">
        {{
          filter === 'active'
            ? '建一件想坚持的小事，每天轻轻点一下，让点滴积累留下回响。'
            : '需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。'
        }}
      </p>
      <button v-if="filter === 'active'" class="button mt-4" :disabled="store.saving" @click="openEditor()">
        <UiIcon name="plus" /><span>新建习惯</span>
      </button>
    </section>

    <div v-else class="habits-list">
      <article
        v-for="habit in visibleHabits"
        :key="habit.id"
        class="surface habit-card"
        :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
      >
        <header class="habit-card-head">
          <div class="habit-card-info">
            <div class="habit-title-row">
              <span class="habit-dot" aria-hidden="true"></span>
              <h2>{{ habit.title }}</h2>
              <span class="habit-tag">{{ habitFrequencyCaption(habit) }}</span>
              <span v-if="habit.status !== 'active'" class="habit-tag muted-tag">
                {{ HABIT_STATUS_LABELS[habit.status] }}
              </span>
            </div>
            <p v-if="habit.note" class="muted habit-note">{{ habit.note }}</p>
          </div>
          <div class="habit-card-actions">
            <span
              v-if="habit.status === 'active' && isHabitCheckedOn(habit, today)"
              class="checkin-btn checked readonly"
            >
              ✓ 今日已打卡
            </span>
            <button
              v-else-if="habit.status === 'active'"
              type="button"
              class="checkin-btn"
              :disabled="store.saving"
              @click="checkInToday(habit)"
            >
              <span>一键打卡</span>
            </button>
            <button type="button" class="text-button" :disabled="store.saving" @click="openEditor(habit)">编辑</button>
            <button
              v-if="habit.status === 'active'"
              type="button"
              class="text-button"
              :disabled="store.saving"
              @click="setHabitStatus(habit, 'paused')"
            >
              暂歇
            </button>
            <button
              v-else
              type="button"
              class="text-button"
              :disabled="store.saving"
              @click="setHabitStatus(habit, 'active')"
            >
              恢复
            </button>
            <button type="button" class="text-button danger-text" :disabled="store.saving" @click="removeHabit(habit)">
              删除
            </button>
          </div>
        </header>

        <div class="footprint-grid" role="group" :aria-label="`${habit.title} 近14天打卡足迹`">
          <template v-for="day in recentDays" :key="day">
            <button
              v-if="day === today && habit.status === 'active' && !isHabitCheckedOn(habit, day)"
              type="button"
              class="footprint-day today"
              :disabled="store.saving"
              :title="`${day}（今天）· 未打卡（点击打卡）`"
              @click="checkInToday(habit)"
            >
              <span class="footprint-box" aria-hidden="true"></span>
              <small>{{ Number(day.slice(8)) }}</small>
            </button>
            <div
              v-else
              class="footprint-day readonly"
              :class="{ checked: isHabitCheckedOn(habit, day), today: day === today }"
              :title="`${day}${day === today ? '（今天）' : ''} · ${isHabitCheckedOn(habit, day) ? '已打卡' : '未打卡（不支持补卡）'}`"
            >
              <span class="footprint-box" aria-hidden="true">{{ isHabitCheckedOn(habit, day) ? '✓' : '' }}</span>
              <small>{{ Number(day.slice(8)) }}</small>
            </div>
          </template>
        </div>

        <footer class="habit-metrics">
          <strong class="metric-accent">累计回响 {{ habit.checkins.length }} 天</strong>
          <span>本周 {{ habitWeekCount(habit, today) }} / {{ habitWeekGoal(habit) }} 天</span>
          <span>本月 {{ habitMonthCount(habit, today) }} 天</span>
          <span>{{ nextHabitMilestoneHint(habit.checkins.length) }}</span>
        </footer>
      </article>
    </div>

    <div v-if="editorOpen" class="dialog-backdrop" @click.self="closeEditor">
      <div class="surface habit-dialog" role="dialog" aria-modal="true" :aria-label="editingHabit ? '编辑习惯' : '新建习惯'">
        <header class="habit-dialog-head">
          <div>
            <p class="eyebrow">日常小习惯</p>
            <h2>{{ editingHabit ? '编辑习惯' : '新建习惯' }}</h2>
          </div>
          <button type="button" class="plain-icon" aria-label="关闭" @click="closeEditor">
            <UiIcon name="close" />
          </button>
        </header>

        <form class="habit-form" @submit.prevent="saveHabit">
          <label class="field">
            <span>习惯名称</span>
            <input
              v-model="draftTitle"
              type="text"
              maxlength="100"
              placeholder="例如：早起喝一杯温水、阅读 15 分钟"
              :disabled="store.saving"
              required
            />
          </label>
          <label class="field">
            <span>一句初心（可选）</span>
            <textarea
              v-model="draftNote"
              rows="2"
              maxlength="500"
              placeholder="写一句温柔提醒自己的话"
              :disabled="store.saving"
            ></textarea>
          </label>

          <div class="field">
            <span>手帐色标</span>
            <div class="color-swatches">
              <button
                v-for="color in HABIT_COLORS"
                :key="color"
                type="button"
                class="color-chip"
                :class="{ selected: draftColor === color }"
                :style="{ '--chip-color': HABIT_COLOR_HEX[color] }"
                :disabled="store.saving"
                @click="draftColor = color"
              >
                <i aria-hidden="true"></i>{{ HABIT_COLOR_LABELS[color] }}
              </button>
            </div>
          </div>

          <div class="field">
            <span>打卡节奏</span>
            <div class="switch-row">
              <button
                v-for="(label, freq) in HABIT_FREQUENCY_LABELS"
                :key="freq"
                type="button"
                :aria-pressed="draftFrequency === freq"
                :disabled="store.saving"
                @click="draftFrequency = freq as HabitFrequency"
              >
                {{ label }}
              </button>
            </div>
          </div>

          <div v-if="draftFrequency === 'weekly'" class="field">
            <span>每周目标天数</span>
            <div class="target-days">
              <button
                v-for="n in 7"
                :key="n"
                type="button"
                class="target-chip"
                :class="{ selected: draftWeeklyTarget === n }"
                :disabled="store.saving"
                @click="draftWeeklyTarget = n"
              >
                {{ n }} 天
              </button>
            </div>
          </div>

          <div v-if="editingHabit" class="field">
            <span>状态</span>
            <div class="switch-row">
              <button
                v-for="(label, status) in HABIT_STATUS_LABELS"
                :key="status"
                type="button"
                :aria-pressed="draftStatus === status"
                :disabled="store.saving"
                @click="draftStatus = status as HabitStatus"
              >
                {{ label }}
              </button>
            </div>
          </div>

          <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>

          <div class="habit-dialog-actions">
            <button type="button" class="button secondary" :disabled="store.saving" @click="closeEditor">取消</button>
            <button type="submit" class="button" :disabled="store.saving">{{ store.saving ? '保存中…' : '保存' }}</button>
          </div>
        </form>
      </div>
    </div>
  </div>
</template>

<style scoped>
.habits-toolbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 12px;
  margin: 18px 0 16px;
}
.habits-tip {
  margin: 0;
  font-size: 12px;
}
.habits-empty {
  padding: 40px 24px;
  text-align: center;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
}
.habits-empty h2 {
  margin: 6px 0 0;
  font-family: var(--font-journal);
  font-size: 19px;
}
.habits-empty p {
  margin: 0;
  max-width: 420px;
}
.habits-list {
  display: grid;
  gap: 14px;
}
.habit-card {
  padding: 18px 20px;
  display: grid;
  gap: 14px;
}
.habit-card-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 14px;
  flex-wrap: wrap;
}
.habit-card-info {
  min-width: 0;
  flex: 1 1 260px;
}
.habit-title-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
.habit-title-row h2 {
  margin: 0;
  font-family: var(--font-journal);
  font-size: 19px;
}
.habit-dot {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--habit-accent);
  flex: none;
}
.habit-tag {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
}
.habit-tag.muted-tag {
  background: var(--page);
  color: var(--muted);
}
.habit-note {
  margin: 6px 0 0 18px;
  font-size: 13px;
}
.habit-card-actions {
  display: inline-flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
}
.checkin-btn {
  padding: 8px 16px;
  border-radius: 999px;
  border: 1px solid var(--habit-accent);
  background: var(--habit-accent);
  color: #fff;
  font: inherit;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
  transition: transform .12s ease, background-color .15s ease, color .15s ease;
}
.checkin-btn:hover:not(:disabled) {
  transform: translateY(-1px);
}
.checkin-btn.checked {
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
}
.checkin-btn.readonly {
  cursor: default;
}
.checkin-btn.readonly:hover {
  transform: none;
}
.danger-text {
  color: var(--danger, #b84239);
}
.footprint-grid {
  display: grid;
  grid-template-columns: repeat(14, minmax(0, 1fr));
  gap: 6px;
}
.footprint-day {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  padding: 4px 2px;
  border: 0;
  background: transparent;
  cursor: pointer;
  color: var(--muted);
  font: inherit;
}
.footprint-day.readonly {
  cursor: default;
}
.footprint-box {
  width: 24px;
  height: 24px;
  border-radius: 7px;
  border: 1px solid var(--line);
  background: var(--page);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-size: 12px;
  font-weight: 700;
  color: #fff;
  transition: background-color .15s ease, border-color .15s ease;
}
.footprint-day.today .footprint-box {
  border-color: var(--habit-accent);
  border-width: 1.8px;
}
.footprint-day.today small {
  color: var(--habit-accent);
  font-weight: 700;
}
.footprint-day.checked .footprint-box {
  background: var(--habit-accent);
  border-color: var(--habit-accent);
}
.footprint-day small {
  font-size: 10px;
  font-variant-numeric: tabular-nums;
}
.habit-metrics {
  display: flex;
  flex-wrap: wrap;
  gap: 16px;
  padding-top: 10px;
  border-top: 1px dashed var(--line);
  font-size: 12px;
  color: var(--muted);
}
.metric-accent {
  color: var(--habit-accent);
}
.dialog-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(20, 32, 48, 0.32);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 20px;
  z-index: 60;
}
.habit-dialog {
  width: min(480px, 100%);
  max-height: 90vh;
  overflow: auto;
  padding: 22px 24px;
}
.habit-dialog-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  margin-bottom: 16px;
}
.habit-dialog-head h2 {
  margin: 4px 0 0;
  font-family: var(--font-journal);
  font-size: 21px;
}
.habit-form {
  display: grid;
  gap: 14px;
}
.color-swatches,
.target-days {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.color-chip,
.target-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.color-chip i {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--chip-color);
}
.color-chip.selected {
  border-color: var(--chip-color);
  background: color-mix(in srgb, var(--chip-color) 14%, transparent);
  color: var(--chip-color);
  font-weight: 600;
}
.target-chip.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.habit-dialog-actions {
  display: flex;
  justify-content: flex-end;
  gap: 10px;
  margin-top: 6px;
}
@media (max-width: 680px) {
  .footprint-grid {
    grid-template-columns: repeat(7, minmax(0, 1fr));
  }
}
</style>
