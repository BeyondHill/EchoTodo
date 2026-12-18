<script setup lang="ts">
import { computed } from 'vue';
import type { Habit } from '../domain/model.ts';
import type { PublicHabitSummary } from '../domain/hall.ts';
import { HABIT_COLOR_HEX, isHabitCheckedOn } from '../domain/habits.ts';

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
  <section v-if="totalCount" class="today-habits-strip" aria-label="今日打卡">
    <header class="today-habits-head">
      <div class="today-habits-title">
        <strong>今日打卡</strong>
        <small>{{ checkedCount }} / {{ totalCount }}</small>
      </div>
      <div class="today-habits-links">
        <RouterLink to="/habits?tab=hall" class="text-button">打卡大厅</RouterLink>
        <RouterLink to="/habits" class="text-button">管理打卡 →</RouterLink>
      </div>
    </header>
    <div class="today-habits-pills">
      <template v-for="habit in activeHabits" :key="habit.id">
        <span
          v-if="isHabitCheckedOn(habit, day)"
          class="today-habit-pill checked readonly"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
          title="今日已打卡"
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
          title="点击一键打卡"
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
          :title="`公开大厅 · 今日 ${item.checkedInTodayCount} 人点亮`"
        >
          <span class="pill-mark" aria-hidden="true">✓</span>
          <span class="pill-text">{{ item.title }}</span>
          <span class="pill-hall-tag">大厅</span>
        </span>
        <button
          v-else
          type="button"
          class="today-habit-pill"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[item.color] ?? '#285e89' }"
          :disabled="saving"
          :title="`公开大厅 · 今日 ${item.checkedInTodayCount} 人点亮 · 点击一键打卡`"
          @click="emit('checkinHall', item)"
        >
          <span class="pill-mark" aria-hidden="true"></span>
          <span class="pill-text">{{ item.title }}</span>
          <span class="pill-hall-tag">大厅</span>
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
  display: inline-flex;
  align-items: baseline;
  gap: 8px;
  font-size: 13px;
}
.today-habits-title small {
  color: var(--muted);
  font-variant-numeric: tabular-nums;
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
  padding: 6px 12px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 13px;
  cursor: pointer;
  transition: background-color .15s ease, border-color .15s ease, color .15s ease;
}
.today-habit-pill:hover:not(:disabled) {
  border-color: var(--habit-accent);
}
.today-habit-pill.checked {
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  border-color: color-mix(in srgb, var(--habit-accent) 55%, transparent);
  color: var(--habit-accent);
  font-weight: 600;
}
.today-habit-pill.readonly {
  cursor: default;
}
.pill-mark {
  width: 15px;
  height: 15px;
  border-radius: 999px;
  border: 1.5px solid var(--habit-accent);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-size: 10px;
  line-height: 1;
}
.today-habit-pill.checked .pill-mark {
  background: var(--habit-accent);
  color: #fff;
}
.pill-text {
  max-width: 160px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
