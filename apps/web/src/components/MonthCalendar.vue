<script setup lang="ts">
import { computed } from 'vue';
import { Button, Calendar } from 'tdesign-vue-next';
import type { Task } from '../domain/model.ts';
import { localDate, scheduledTasksByDate } from '../domain/views.ts';
import { isDateRange } from '../domain/taskSchedule.ts';
import { calendarFestival, lunarDateLabel, shiftCalendarMonth } from '../domain/dates.ts';

const props=defineProps<{tasks:Task[];selectedOn:string;today:string;disabled:boolean}>();
const emit=defineEmits<{select:[date:string]}>();
const selectedDate=computed(()=>new Date(`${props.selectedOn}T12:00:00`));
const monthLabel=computed(()=>selectedDate.value.toLocaleDateString('zh-CN',{year:'numeric',month:'long'}));
const monthWindow=computed(()=>({from:`${props.selectedOn.slice(0,7)}-01`,through:localDate(new Date(selectedDate.value.getFullYear(),selectedDate.value.getMonth()+1,0,12))}));
const tasksByDate=computed(()=>scheduledTasksByDate(props.tasks,monthWindow.value));
function dayTasks(date:string) {return tasksByDate.value[date] ?? [];}
function count(date:string) {const tasks=dayTasks(date);const done=tasks.filter(task=>task.status==='done').length;return {pending:tasks.length-done,done};}
function dateAnnotation(date:string) {
  const lunar=lunarDateLabel(date);
  const festival=calendarFestival(date);
  return {label:festival ?? lunar?.label,festival:!!festival,full:[festival,lunar?`农历${lunar.full}`:null].filter(Boolean).join(' · ')};
}
const monthTotal=computed(()=>new Set(Object.values(tasksByDate.value).flat().map(task=>task.id)).size);
</script>

<template>
  <section class="month-schedule" aria-label="每月任务安排">
    <header class="month-schedule-heading">
      <div class="month-caption">
        <h2>{{monthLabel}}</h2>
        <span class="month-total" title="跨天任务只计一次">共 {{monthTotal}} 件任务</span>
      </div>
      <div class="month-schedule-actions">
        <Button variant="outline" class="month-step" aria-label="上个月" :disabled="disabled" @click="emit('select',shiftCalendarMonth(selectedOn,-1))">
          <svg aria-hidden="true" viewBox="0 0 24 24"><path d="m15 6-6 6 6 6"/></svg>
        </Button>
        <Button variant="outline" :disabled="disabled" @click="emit('select',today)">回到今天</Button>
        <Button variant="outline" class="month-step" aria-label="下个月" :disabled="disabled" @click="emit('select',shiftCalendarMonth(selectedOn,1))">
          <svg aria-hidden="true" viewBox="0 0 24 24"><path d="m9 6 6 6-6 6"/></svg>
        </Button>
      </div>
    </header>
    <Calendar class="task-month-calendar" theme="full" mode="month" :controller-config="false" :first-day-of-week="1" :fill-with-zero="false" :week="['一','二','三','四','五','六','日']" :year="selectedDate.getFullYear()" :month="selectedDate.getMonth()+1" :value="selectedOn">
      <template #cell="cell">
        <button type="button" class="month-day" :class="{'is-selected':cell.formattedDate===selectedOn,'is-today':cell.formattedDate===today,'is-other-month':cell.belongTo!==0}" :disabled="disabled || cell.belongTo!==0" :aria-pressed="cell.formattedDate===selectedOn" :aria-current="cell.formattedDate===today?'date':undefined" :aria-label="`${cell.formattedDate}${dateAnnotation(cell.formattedDate).full?`，${dateAnnotation(cell.formattedDate).full}`:''}，${count(cell.formattedDate).pending} 件待完成，${count(cell.formattedDate).done} 件已完成`" @click.stop="emit('select',cell.formattedDate)">
          <span class="month-day-heading">
            <span class="month-day-number">
              <svg v-if="cell.formattedDate===today" class="month-today-pencil" aria-hidden="true" viewBox="0 0 40 34">
                <path class="month-today-wash" d="m5 19 28-4-.9 2 2 4-28 3 .8-2z"/>
                <path d="M25 3C17 1 5 7 3.6 16.8 1 31 22 35 32 25.2 39 19 38 9 31 5.6 26 2.6 16 4 11 7"/>
                <path stroke-width=".75" opacity=".7" d="M7 26c5.5 6.5 19 6.5 25 0M18 2.7c11-3 21 4 19 13"/>
              </svg>
              {{cell.date.getDate()}}
            </span>
            <span v-if="dateAnnotation(cell.formattedDate).label" class="month-day-lunar" :class="{'is-festival':dateAnnotation(cell.formattedDate).festival}" :title="dateAnnotation(cell.formattedDate).full" :aria-label="dateAnnotation(cell.formattedDate).full">{{dateAnnotation(cell.formattedDate).label}}</span>
          </span>
          <span v-if="dayTasks(cell.formattedDate).length" class="month-tally" :class="{done:!count(cell.formattedDate).pending}" aria-hidden="true">
            <i></i>{{dayTasks(cell.formattedDate).length}}
          </span>
          <span class="month-day-tasks">
            <span v-for="task in dayTasks(cell.formattedDate).slice(0,2)" :key="task.id" class="month-task" :class="task.status==='done'?'done':'pending'" :title="`${task.title}（${task.status==='done'?'已完成':'未完成'}）${isDateRange(task)?` · ${task.startOn}—${task.dueOn}`:''}`"><i aria-hidden="true"></i><span class="month-task-title">{{isDateRange(task)?'↔ ':''}}{{task.title}}</span></span>
            <span v-if="dayTasks(cell.formattedDate).length>2" class="month-task-more">还有 {{dayTasks(cell.formattedDate).length-2}} 项</span>
          </span>
        </button>
      </template>
    </Calendar>
    <p class="month-calendar-note">
      <span class="month-count pending"><i aria-hidden="true"></i>未完成</span>
      <span class="month-count done"><i aria-hidden="true"></i>已完成</span>
      <span>选中日期查看当天任务</span>
      <span class="month-range-key">↔ 跨天任务只需完成一次</span>
      <span>节日标注仅供参考</span>
    </p>
  </section>
</template>
