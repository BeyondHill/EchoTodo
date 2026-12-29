<script setup lang="ts">
import { computed } from 'vue';
import { Button, Calendar } from 'tdesign-vue-next';
import type { Task } from '../domain/model.ts';
import { localDate, scheduledTasksByDate } from '../domain/views.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
import { calendarFestival, lunarDateLabel, shiftCalendarMonth } from '../domain/dates.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = defineProps<{ tasks: Task[]; selectedOn: string; today: string; disabled: boolean }>();
const emit = defineEmits<{ select: [date: string] }>();
const { tx, showLunar, shortWeekdays, fmtYearMonth } = useWorkspaceI18n();

const selectedDate = computed(() => new Date(`${props.selectedOn}T12:00:00`));
const monthLabel = computed(() => fmtYearMonth(selectedDate.value));
const monthWindow = computed(() => ({
  from: `${props.selectedOn.slice(0, 7)}-01`,
  through: localDate(new Date(selectedDate.value.getFullYear(), selectedDate.value.getMonth() + 1, 0, 12)),
}));
const tasksByDate = computed(() => scheduledTasksByDate(props.tasks, monthWindow.value));
function dayTasks(date: string) {
  return tasksByDate.value[date] ?? [];
}
function count(date: string) {
  const tasks = dayTasks(date);
  const done = tasks.filter((task) => task.status === 'done').length;
  return { pending: tasks.length - done, done };
}
function dateAnnotation(date: string) {
  if (!showLunar.value) return { label: undefined, festival: false, full: '' };
  const lunar = lunarDateLabel(date);
  const festival = calendarFestival(date);
  return {
    label: festival ?? lunar?.label,
    festival: !!festival,
    full: [festival, lunar ? `农历${lunar.full}` : null].filter(Boolean).join(' · '),
  };
}
const monthTotal = computed(() => new Set(Object.values(tasksByDate.value).flat().map((task) => task.id)).size);
</script>

<template>
  <section class="month-schedule" :aria-label="tx('每月任务安排', 'Monthly Schedule', '月間スケジュール', '월간 일정')">
    <header class="month-schedule-heading">
      <div class="month-caption">
        <h2>{{ monthLabel }}</h2>
        <span class="month-total">{{ tx(`共 ${monthTotal} 件任务`, `${monthTotal} tasks`, `計 ${monthTotal} 件`, `총 ${monthTotal}개 할 일`) }}</span>
      </div>
      <div class="month-schedule-actions">
        <Button
          variant="outline"
          class="month-step"
          :aria-label="tx('上个月', 'Previous month', '前の月', '이전 달')"
          :disabled="disabled"
          @click="emit('select', shiftCalendarMonth(selectedOn, -1))"
        >
          <svg aria-hidden="true" viewBox="0 0 24 24"><path d="m15 6-6 6 6 6" /></svg>
        </Button>
        <Button variant="outline" :disabled="disabled" @click="emit('select', today)">
          {{ tx('回到今天', 'Today', '今日へ戻る', '오늘로 이동') }}
        </Button>
        <Button
          variant="outline"
          class="month-step"
          :aria-label="tx('下个月', 'Next month', '次の月', '다음 달')"
          :disabled="disabled"
          @click="emit('select', shiftCalendarMonth(selectedOn, 1))"
        >
          <svg aria-hidden="true" viewBox="0 0 24 24"><path d="m9 6 6 6-6 6" /></svg>
        </Button>
      </div>
    </header>
    <Calendar
      class="task-month-calendar"
      theme="full"
      mode="month"
      :controller-config="false"
      :first-day-of-week="1"
      :fill-with-zero="false"
      :week="[...shortWeekdays]"
      :year="selectedDate.getFullYear()"
      :month="selectedDate.getMonth() + 1"
      :value="selectedOn"
    >
      <template #cell="cell">
        <button
          type="button"
          class="month-day"
          :class="{
            'is-selected': cell.formattedDate === selectedOn,
            'is-today': cell.formattedDate === today,
            'is-other-month': cell.belongTo !== 0,
          }"
          :disabled="disabled || cell.belongTo !== 0"
          :aria-pressed="cell.formattedDate === selectedOn"
          :aria-current="cell.formattedDate === today ? 'date' : undefined"
          :aria-label="`${cell.formattedDate} (${count(cell.formattedDate).pending} / ${count(cell.formattedDate).done})`"
          @click.stop="emit('select', cell.formattedDate)"
        >
          <span class="month-day-heading">
            <span class="month-day-number">
              <svg v-if="cell.formattedDate === today" class="month-today-pencil" aria-hidden="true" viewBox="0 0 40 34">
                <path class="month-today-wash" d="m5 19 28-4-.9 2 2 4-28 3 .8-2z" />
                <path d="M25 3C17 1 5 7 3.6 16.8 1 31 22 35 32 25.2 39 19 38 9 31 5.6 26 2.6 16 4 11 7" />
                <path stroke-width=".75" opacity=".7" d="M7 26c5.5 6.5 19 6.5 25 0M18 2.7c11-3 21 4 19 13" />
              </svg>
              {{ cell.date.getDate() }}
            </span>
            <span
              v-if="dateAnnotation(cell.formattedDate).label"
              class="month-day-lunar"
              :class="{ 'is-festival': dateAnnotation(cell.formattedDate).festival }"
              :title="dateAnnotation(cell.formattedDate).full"
            >
              {{ dateAnnotation(cell.formattedDate).label }}
            </span>
          </span>
          <span v-if="dayTasks(cell.formattedDate).length" class="month-tally" :class="{ done: !count(cell.formattedDate).pending }" aria-hidden="true">
            <i></i>{{ dayTasks(cell.formattedDate).length }}
          </span>
          <span class="month-day-tasks">
            <span
              v-for="task in dayTasks(cell.formattedDate).slice(0, 2)"
              :key="task.id"
              class="month-task"
              :class="task.status === 'done' ? 'done' : 'pending'"
              :title="task.title"
            >
              <i aria-hidden="true"></i>
              <span class="month-task-title">{{ isDateRange(task) ? '↔ ' : '' }}{{ task.title }}</span>
            </span>
            <span v-if="dayTasks(cell.formattedDate).length > 2" class="month-task-more">
              +{{ dayTasks(cell.formattedDate).length - 2 }}
            </span>
          </span>
        </button>
      </template>
    </Calendar>
    <p class="month-calendar-note">
      <span class="month-count pending"><i aria-hidden="true"></i>{{ tx('未完成', 'Pending', '未完了', '미완료') }}</span>
      <span class="month-count done"><i aria-hidden="true"></i>{{ tx('已完成', 'Completed', '完了', '완료') }}</span>
      <span>{{ tx('选中日期查看当天任务', 'Click a date to view its schedule', '日付を選択して予定を表示', '날짜를 선택해 일정 보기') }}</span>
      <span class="month-range-key">↔ {{ tx('跨天任务只需完成一次', 'Multi-day tasks complete once', '期間タスクは1回完了で達成', '기간 할 일은 한 번만 완료') }}</span>
    </p>
  </section>
</template>
