<script setup lang="ts">
import { computed } from 'vue';
import type { Habit } from '../domain/model.ts';
import type { PublicHabitSummary } from '../domain/hall.ts';
import { HABIT_COLOR_HEX, isHabitCheckedOn } from '../domain/habits.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = defineProps<{
  habits: Habit[];
  hallHabits?: PublicHabitSummary[];
  day: string;
  saving: boolean;
}>();

const emit = defineEmits<{
  checkin: [habit: Habit];
  checkinHall: [habit: PublicHabitSummary];
}>();

const { tx } = useWorkspaceI18n();
const activeHabits = computed(() => props.habits.filter((h) => h.status === 'active'));
const joinedHallHabits = computed(() => props.hallHabits ?? []);
const totalCount = computed(() => activeHabits.value.length + joinedHallHabits.value.length);
const checkedCount = computed(
  () =>
    activeHabits.value.filter((h) => isHabitCheckedOn(h, props.day)).length +
    joinedHallHabits.value.filter((h) => h.checkedInToday).length,
);
</script>

<template>
  <section v-if="totalCount" class="today-habits-strip" :aria-label="tx('今日打卡', 'Daily Habits', '今日の習慣', '오늘의 습관')">
    <header class="today-habits-head">
      <div class="today-habits-title">
        <strong>{{ tx('今日打卡', 'Daily Habits', '今日の習慣', '오늘의 습관') }}</strong>
        <small>{{ checkedCount }} / {{ totalCount }}</small>
      </div>
      <div class="today-habits-links">
        <RouterLink to="/habits?tab=hall" class="text-button">{{ tx('打卡大厅', 'Habit Hall', '公開ホール', '습관 홀') }}</RouterLink>
        <RouterLink to="/habits" class="text-button">{{ tx('管理打卡 →', 'Manage →', '習慣を管理 →', '습관 관리 →') }}</RouterLink>
      </div>
    </header>
    <div class="today-habits-pills">
      <template v-for="habit in activeHabits" :key="habit.id">
        <span
          v-if="isHabitCheckedOn(habit, day)"
          class="today-habit-pill checked readonly"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
          :title="tx('今日已打卡', 'Checked in today', '今日達成済み', '오늘 인증 완료')"
        >
          <span class="pill-mark" aria-hidden="true">✓</span>
          <span class="pill-text">{{ habit.title }}</span>
        </span>
        <button
          v-else
          type="button"
          class="today-habit-pill"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
          :disabled="saving"
          :title="tx('点击一键打卡', 'Click to check in', 'クリックで達成', '클릭하여 인증')"
          @click="emit('checkin', habit)"
        >
          <span class="pill-mark" aria-hidden="true"></span>
          <span class="pill-text">{{ habit.title }}</span>
        </button>
      </template>
      <template v-for="item in joinedHallHabits" :key="'hall-' + item.id">
        <span
          v-if="item.checkedInToday"
          class="today-habit-pill checked readonly"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[item.color] ?? '#285e89' }"
        >
          <span class="pill-mark" aria-hidden="true">✓</span>
          <span class="pill-text">{{ item.title }}</span>
          <span class="pill-hall-tag">{{ tx('大厅', 'Hall', 'ホール', '홀') }}</span>
        </span>
        <button
          v-else
          type="button"
          class="today-habit-pill"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[item.color] ?? '#285e89' }"
          :disabled="saving"
          @click="emit('checkinHall', item)"
        >
          <span class="pill-mark" aria-hidden="true"></span>
          <span class="pill-text">{{ item.title }}</span>
          <span class="pill-hall-tag">{{ tx('大厅', 'Hall', 'ホール', '홀') }}</span>
        </button>
      </template>
    </div>
  </section>
</template>

<style scoped>
.today-habits-strip {
  margin: 0 0 14px;
  padding: 12px 14px;
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 12px 14px 11px 13px;
}
.today-habits-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  margin-bottom: 10px;
}
.today-habits-links {
  display: inline-flex;
  align-items: center;
  gap: 12px;
}
.pill-hall-tag {
  font-size: 10px;
  padding: 1px 5px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
}
.today-habits-title {
  display: flex;
  align-items: baseline;
  gap: 8px;
}
.today-habits-title strong {
  font-family: var(--font-journal);
  font-size: 15px;
}
.today-habits-title small {
  color: var(--muted);
  font-size: 12px;
}
.today-habits-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.today-habit-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font-size: 12.5px;
  cursor: pointer;
  transition: border-color 0.15s, background 0.15s;
}
.today-habit-pill:hover:not(:disabled):not(.readonly) {
  border-color: var(--habit-accent);
}
.today-habit-pill.checked {
  background: color-mix(in srgb, var(--habit-accent) 14%, var(--surface));
  border-color: color-mix(in srgb, var(--habit-accent) 42%, var(--line));
  color: var(--ink);
}
.today-habit-pill.readonly {
  cursor: default;
}
.pill-mark {
  width: 15px;
  height: 15px;
  border-radius: 50%;
  border: 1.5px solid var(--habit-accent);
  display: inline-grid;
  place-items: center;
  font-size: 10px;
  font-weight: 700;
  color: #fff;
  flex: none;
}
.today-habit-pill.checked .pill-mark {
  background: var(--habit-accent);
}
.pill-text {
  max-width: 190px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
