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
      <div><h2>{{monthLabel}}</h2><p class="muted">本月 {{monthTotal}} 件任务（跨天去重） · 点击日期查看当天任务</p></div>
      <div class="month-schedule-actions">
        <Button variant="outline" aria-label="上个月" :disabled="disabled" @click="emit('select',shiftCalendarMonth(selectedOn,-1))">←</Button>
        <Button variant="outline" :disabled="disabled" @click="emit('select',today)">回到今天</Button>
        <Button variant="outline" aria-label="下个月" :disabled="disabled" @click="emit('select',shiftCalendarMonth(selectedOn,1))">→</Button>
      </div>
    </header>
    <Calendar class="task-month-calendar" theme="full" mode="month" :controller-config="false" :first-day-of-week="1" :fill-with-zero="false" :week="['一','二','三','四','五','六','日']" :year="selectedDate.getFullYear()" :month="selectedDate.getMonth()+1" :value="selectedOn">
      <template #cell="cell">
        <button type="button" class="month-day" :class="{'is-selected':cell.formattedDate===selectedOn,'is-today':cell.formattedDate===today,'is-other-month':cell.belongTo!==0}" :disabled="disabled || cell.belongTo!==0" :aria-pressed="cell.formattedDate===selectedOn" :aria-current="cell.formattedDate===today?'date':undefined" :aria-label="`${cell.formattedDate}${dateAnnotation(cell.formattedDate).full?`，${dateAnnotation(cell.formattedDate).full}`:''}，${count(cell.formattedDate).pending} 件待完成，${count(cell.formattedDate).done} 件已完成`" @click.stop="emit('select',cell.formattedDate)">
          <span class="month-day-heading"><span class="month-day-number">{{cell.date.getDate()}}</span><span v-if="dateAnnotation(cell.formattedDate).label" class="month-day-lunar" :class="{'is-festival':dateAnnotation(cell.formattedDate).festival}" :title="dateAnnotation(cell.formattedDate).full" :aria-label="dateAnnotation(cell.formattedDate).full">{{dateAnnotation(cell.formattedDate).label}}</span></span>
          <span class="month-day-tasks">
            <span v-for="task in dayTasks(cell.formattedDate).slice(0,2)" :key="task.id" class="month-task" :class="task.status==='done'?'done':'pending'" :title="`${task.title}（${task.status==='done'?'已完成':'未完成'}）${isDateRange(task)?` · ${task.startOn}—${task.dueOn}`:''}`"><i aria-hidden="true"></i><span class="month-task-title">{{isDateRange(task)?'↔ ':''}}{{task.title}}</span></span>
            <span v-if="dayTasks(cell.formattedDate).length>2" class="month-task-more">还有 {{dayTasks(cell.formattedDate).length-2}} 项</span>
          </span>
        </button>
      </template>
    </Calendar>
    <p class="month-calendar-note"><span class="month-count pending"><i aria-hidden="true"></i>未完成</span><span class="month-count done"><i aria-hidden="true"></i>已完成</span><span>↔ 为同一件跨天任务，完成一次即可。未安排任务不显示。</span><span>节日名称仅作参考，不代表放假或调休。</span></p>
  </section>
</template>
