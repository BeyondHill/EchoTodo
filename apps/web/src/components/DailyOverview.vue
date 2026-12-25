<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { monthGrid } from '../domain/navigation.ts';
import { scheduledTaskCounts } from '../domain/views.ts';
import { calendarFestival, lunarDateLabel, shiftCalendarMonth } from '../domain/dates.ts';
import UiIcon from './UiIcon.vue';
import type { Project, Task } from '../domain/model.ts';
import { focusSummary } from '../domain/pomodoro.ts';
import { usePomodoro } from '../state/usePomodoro.ts';

const props=defineProps<{
  day:string; today:string; complete:number; total:number; inboxCount:number;
  projects:Project[]; tasks:Task[]; saving:boolean;
}>();
defineEmits<{newProject:[];select:[day:string]}>();
const month=ref(props.day);
watch(()=>props.day,day=>month.value=day);
const days=computed(()=>monthGrid(month.value));
const windowCounts=computed(()=>scheduledTaskCounts(props.tasks,{from:days.value[0],through:days.value[days.value.length-1]}));
const monthTitle=computed(()=>new Date(month.value+'T12:00:00').toLocaleDateString('zh-CN',{year:'numeric',month:'long'}));
const selectedLunarSummary=computed(()=>{
  const lunar=lunarDateLabel(props.day);
  const festival=calendarFestival(props.day);
  return [lunar?`农历${lunar.full}`:'',festival ?? ''].filter(Boolean).join(' · ');
});
function daySubLabel(date:string):{text:string;festival:boolean;first:boolean} {
  const festival=calendarFestival(date);
  if(festival) return {text:festival,festival:true,first:false};
  const lunar=lunarDateLabel(date);
  if(!lunar) return {text:'',festival:false,first:false};
  return {text:lunar.label,festival:false,first:lunar.full.endsWith('初一')};
}
const focus=usePomodoro();
const summary=computed(()=>focusSummary(focus.state.records,props.day));
const percent=computed(()=>props.total?Math.round(props.complete/props.total*100):0);
const projectsWithProgress=computed(()=>{
  const parents=new Set(props.tasks.map(t=>t.parentId).filter(Boolean));
  const progress=new Map<string,{done:number;total:number}>();
  for(const task of props.tasks) {
    if(!task.projectId || parents.has(task.id))continue;
    const counts=progress.get(task.projectId)??{done:0,total:0};
    counts.total++;
    if(task.status==='done')counts.done++;
    progress.set(task.projectId,counts);
  }
  return props.projects.map(project=>({...project,...(progress.get(project.id)??{done:0,total:0})}));
});
</script>

<template>
  <aside class="agenda-rail" aria-label="当天概况">
    <section class="progress-card">
      <div class="day-summary-top">
        <div><h2>{{day===today?'今日进度':'当天进度'}}</h2><p><strong>{{complete}}</strong> / {{total}} 已完成</p></div>
        <svg class="postmark" viewBox="0 0 96 32" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.5">
          <path d="M1 8q12-7 24 0t24 0 24 0 22 0M1 16q12-7 24 0t24 0 24 0 22 0M1 24q12-7 24 0t24 0 24 0 22 0"/>
        </svg>
        <div class="day-ring" role="progressbar" aria-label="任务完成比例" :aria-valuenow="percent" aria-valuemin="0" aria-valuemax="100">
          <svg viewBox="0 0 80 80" aria-hidden="true">
            <path class="ring-guide" d="M73 40C72 61 58 74 39 74 21 73 6 59 7 40 7 21 22 6 41 7 60 7 74 21 73 40Z"/>
            <path class="ring-sketch" d="M75 37C74 13 45 0 25 10 5 20-2 50 16 66 33 82 66 74 73 53m-5 8 6 6m-12 0 3 7"/>
            <path v-if="percent" class="ring-value" d="M73 40C72 61 58 74 39 74 21 73 6 59 7 40 7 21 22 6 41 7 60 7 74 21 73 40Z" pathLength="100" :stroke-dasharray="percent+' 100'"/>
          </svg><strong>{{percent}}%</strong>
        </div>
      </div>
      <RouterLink to="/focus" class="rail-stat"><UiIcon name="focus"/>专注时长<strong>{{focus.ready && !focus.error ? summary.minutes+' 分钟' : '—'}}</strong><UiIcon name="right"/></RouterLink>
      <RouterLink to="/inbox" class="rail-stat"><UiIcon name="inbox"/>待安排<strong>{{inboxCount}} 件</strong><UiIcon name="right"/></RouterLink>
    </section>
    <section class="mini-calendar" aria-label="迷你月历">
      <header>
        <div class="mini-cal-title">
          <RouterLink :to="{path:'/future',query:{layout:'month',date:month}}">{{monthTitle}}</RouterLink>
          <small v-if="selectedLunarSummary" class="mini-cal-lunar">{{selectedLunarSummary}}</small>
        </div>
        <button aria-label="查看上个月" class="plain-icon" @click="month=shiftCalendarMonth(month,-1)"><UiIcon name="left"/></button>
        <button aria-label="查看下个月" class="plain-icon" @click="month=shiftCalendarMonth(month,1)"><UiIcon name="right"/></button>
      </header>
      <div class="month-grid">
        <span v-for="name in '一二三四五六日'" :key="name">{{name}}</span>
        <button v-for="date in days" :key="date" :aria-label="'查看 '+date+(daySubLabel(date).text?' '+daySubLabel(date).text:'')" :disabled="saving"
          :class="{outside:date.slice(0,7)!==month.slice(0,7),planned:!!windowCounts[date]}"
          :aria-pressed="date===day" :aria-current="date===today?'date':undefined"
          @click="month=date;$emit('select',date)">
          <b class="mini-day-num">{{Number(date.slice(-2))}}</b>
          <em v-if="daySubLabel(date).text" class="mini-day-lunar" :class="{'is-festival':daySubLabel(date).festival,'is-first':daySubLabel(date).first}">{{daySubLabel(date).text}}</em>
        </button>
      </div>
    </section>
    <section class="agenda-projects">
      <header><h2>进行中的项目</h2><button class="plain-icon" title="新建项目" aria-label="添加项目" :disabled="saving" @click="$emit('newProject')"><UiIcon name="plus"/></button></header>
      <RouterLink v-for="project in projectsWithProgress" :key="project.id" :to="'/projects/'+encodeURIComponent(project.id)" class="daily-project-item" :title="project.title">
        <span class="truncate">{{project.title}}</span>
        <small>{{project.done}} / {{project.total}}</small>
        <progress :value="project.done" :max="project.total || 1" :aria-label="project.title+'进度'"></progress>
      </RouterLink>
      <p v-if="!projects.length" class="muted">暂无进行中的项目</p>
    </section>
  </aside>
</template>
