<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { Button, Dialog, InputNumber, RadioGroup } from 'tdesign-vue-next';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import type { FocusMode } from '../domain/pomodoro.ts';
import { categoryLabels } from '../domain/activity.ts';
import { activeFocusSelection } from '../domain/pomodoro.ts';
import SelectField from '../components/SelectField.vue';
import PetCompanion from '../components/PetCompanion.vue';
const workspace=useWorkspace();
const focus=usePomodoro();
const route=useRoute();
const mode=ref<FocusMode>('focus');
const selectedTask=ref('');
const focusMinutes=ref(25);
const breakMinutes=ref(5);
const ending=ref(false);
const localError=ref('');
const settingsForm=ref<HTMLFormElement>();
onMounted(()=>{
  const inputs=settingsForm.value?.querySelectorAll('input');
  if(inputs?.[0]){inputs[0].id='focus-minutes';inputs[0].setAttribute('aria-label','专注时长（分钟）');}
  if(inputs?.[1]){inputs[1].id='break-minutes';inputs[1].setAttribute('aria-label','休息时长（分钟）');}
});
const session=computed(()=>focus.state.session);
const active=computed(()=>!!session.value && session.value.status!=='completed');
const disabled=computed(()=>!focus.ready || focus.loading || focus.saving);
const eligibleTasks=computed(()=>workspace.state.tasks.filter(task=>task.status!=='done' && !workspace.state.tasks.some(child=>child.parentId===task.id)));
const taskOptions=computed(()=>[{value:'',label:'不关联任务 · 独立专注'},...eligibleTasks.value.map(task=>({value:task.id,label:`${task.title} · ${categoryLabels[task.category || 'work']}`}))]);
const entertainmentBudget=computed(()=>workspace.state.settings.dailyEntertainmentMinutes);
const entertainmentUsed=computed(()=>Math.floor(focus.entertainment.usedMs/60000));
const entertainmentRemaining=computed(()=>Math.ceil(focus.entertainment.remainingMs/60000));
const entertainmentMessage=computed(()=>focus.entertainment.level==='reached'
  ? focus.needsEntertainmentConfirmation?'已经达到今日预算，继续娱乐需主动确认。':session.value?.taskCategory==='entertainment' && active.value?'你已主动选择继续，时间仍会如实记录。':'今日已达到预算，新一轮娱乐会提醒你确认。'
  :`剩余约 ${entertainmentRemaining.value} 分钟${focus.entertainment.level==='near'?'，已接近预算，准备收尾吧。':'。'}`);
watch(()=>[focus.state.settings.focusMinutes,focus.state.settings.breakMinutes],()=>{focusMinutes.value=focus.state.settings.focusMinutes;breakMinutes.value=focus.state.settings.breakMinutes;},{immediate:true});
watch([()=>session.value?.status,()=>session.value?.mode,()=>session.value?.taskId],()=>{
  const selection=activeFocusSelection(session.value);
  if(selection){mode.value=selection.mode;selectedTask.value=selection.taskId;}
},{immediate:true});
watch(()=>route.query.task,value=>{
  localError.value='';
  if(typeof value!=='string')return;
  if(active.value && session.value?.taskId!==value){localError.value='当前已有计时，请先结束这一轮再切换任务。';return;}
  if(eligibleTasks.value.some(task=>task.id===value)){selectedTask.value=value;if(!active.value)mode.value='focus';}
  else localError.value='这个任务已完成或暂时找不到，可选择其他任务或独立专注。';
},{immediate:true});
const displayTime=computed(()=>{
  if(session.value && (active.value || session.value.mode===mode.value))return focus.timeLabel;
  const minutes=mode.value==='focus'?focus.state.settings.focusMinutes:focus.state.settings.breakMinutes;
  if(mode.value==='countup')return '00:00';
  return `${String(minutes).padStart(2,'0')}:00`;
});
const progress=computed(()=>!session.value || session.value.mode==='countup' || session.value.mode!==mode.value?0:Math.min(100,Math.max(0,(1-focus.remaining/session.value.durationMs)*100)));
const statusLabel=computed(()=>session.value?.status==='completed' && session.value.mode===mode.value?'这一轮已结束':session.value?.status==='paused'?'已暂停，准备好再继续':active.value?mode.value==='break'?'离开屏幕，歇一会儿':session.value?.taskCategory==='entertainment'?'享受这段娱乐时间，记得按时收尾':'只做眼前这一件事':'准备好了，就开始吧');
async function run(action:()=>Promise<void>) {localError.value='';try{await action();}catch(e){localError.value=e instanceof Error?e.message:'操作未保存，请重试';}}
async function start() {
  const task=(mode.value==='focus' || mode.value==='countup') && selectedTask.value?eligibleTasks.value.find(task=>task.id===selectedTask.value):null;
  if((mode.value==='focus' || mode.value==='countup') && selectedTask.value && !task){localError.value='所选任务已完成或不存在，请重新选择。';return;}
  await run(()=>focus.start(mode.value,task?{id:task.id,title:task.title,category:task.category}:null));
}
const recordsOnStop=computed(()=>session.value?.mode==='countup' || session.value?.taskCategory==='entertainment');
async function finish() {await run(()=>recordsOnStop.value?focus.stop():focus.reset());if(!focus.error)ending.value=false;}
function changeMode(value:unknown) {if(active.value || (value!=='focus' && value!=='break' && value!=='countup'))return;mode.value=value;}
async function saveSettings() {await run(()=>focus.configure({focusMinutes:focusMinutes.value,breakMinutes:breakMinutes.value}));}
function clockTime(value:number) {return new Date(value).toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit'});}
function durationLabel(value:number) {
  const seconds=Math.floor(value/1000);
  return seconds<60?`${seconds} 秒`:`${Math.floor(seconds/60)} 分钟${seconds%60?` ${seconds%60} 秒`:''}`;
}
</script>
<template>
  <div class="sketch-workspace focus-page">
    <header class="page-heading"><div><p class="eyebrow">给事情留一段专心的时间</p><h1>番茄钟</h1><p class="muted">计时帮你开始，任务是否完成仍由你决定。</p></div><RouterLink to="/today" class="text-button">回到清单 →</RouterLink></header>
    <div class="focus-layout">
      <section class="focus-paper" aria-label="专注计时">
        <RadioGroup :value="mode" :options="[{label:'倒计时',value:'focus'},{label:'正计时',value:'countup'},{label:'短休息',value:'break'}]" theme="button" variant="default-filled" :disabled="disabled || active" @change="changeMode"/>
        <div class="focus-task-field"><SelectField v-if="!active && (mode==='focus' || mode==='countup')" v-model="selectedTask" label="这轮准备做什么" :options="taskOptions" :disabled="disabled" filterable/><div v-else class="focus-current-task"><span>{{mode==='break'?'留一点空白':'正在做的事'}}</span><strong>{{mode==='break'?'喝口水，活动一下':session?.taskTitle||'独立专注'}}</strong></div></div>
        <div class="focus-dial" :class="{'is-rest':mode==='break'}" :style="{'--focus-progress':`${progress}%`}" role="timer" :aria-label="`${mode==='countup'?'已计时':'剩余'} ${displayTime}`" aria-live="off"><div><span class="focus-time">{{displayTime}}</span><p>{{statusLabel}}</p></div></div>
        <div class="focus-controls">
          <Button v-if="!active" theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="start">{{mode==='break'?'开始休息':mode==='countup'?'开始正计时':'开始专注'}}</Button>
          <Button v-else theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="run(session?.status==='running'?()=>focus.pause():()=>focus.resume())">{{session?.status==='running'?'暂停':mode==='break'?'继续休息':mode==='countup'?'继续正计时':'继续专注'}}</Button>
          <Button v-if="active" variant="outline" size="large" :disabled="disabled" @click="ending=true">结束这一轮</Button>
          <Button v-else-if="session" variant="outline" size="large" :disabled="disabled" @click="run(()=>focus.reset())">重置</Button>
        </div>
        <p class="focus-save-note" :class="{'is-empty':!focus.notice && !localError}" :role="localError?'alert':focus.notice?'status':undefined">{{localError || focus.notice || ' '}}</p>
        <p class="focus-footnote">切换页面继续计时，刷新可恢复。关闭网页、休眠时不保证准时提醒。</p>
      </section>
      <aside class="focus-side">
        <PetCompanion/>
        <section class="focus-summary-paper" aria-label="今日计时统计"><h2>今天的计时</h2><div class="focus-statistics"><div><strong>{{focus.summary.rounds}}</strong><span>计时记录</span></div><div><strong>{{focus.summary.minutes}}<small> 分钟</small></strong><span>累计时长</span></div></div><p>倒计时到时、正计时结束后计入记录；娱乐提前结束也记录实际时长。</p></section>
        <section class="focus-summary-paper entertainment-budget" aria-label="今日娱乐时间"><h2>今天的娱乐时间</h2><p class="budget-number"><strong>{{entertainmentUsed}}</strong> / {{entertainmentBudget}} 分钟</p><div class="progress-track" role="progressbar" aria-label="今日娱乐时间使用情况" :aria-valuenow="Math.min(100,entertainmentBudget?focus.entertainment.usedMs/focus.entertainment.budgetMs*100:0)" aria-valuemin="0" aria-valuemax="100"><div :style="{width:`${entertainmentBudget?Math.min(100,focus.entertainment.usedMs/focus.entertainment.budgetMs*100):0}%`}"></div></div><p>{{entertainmentMessage}}</p><p>包含正在计时的时间，暂停不累计；不会监控或关闭游戏。</p><RouterLink to="/settings" class="text-button">调整娱乐预算 →</RouterLink></section>
        <section class="focus-settings-paper"><h2>自己的节奏</h2><form ref="settingsForm" @submit.prevent="saveSettings"><label for="focus-minutes">专注时长（分钟）</label><InputNumber v-model="focusMinutes" :min="1" :max="180" :decimal-places="0" :disabled="disabled || active" theme="column"/><label for="break-minutes">休息时长（分钟）</label><InputNumber v-model="breakMinutes" :min="1" :max="60" :decimal-places="0" :disabled="disabled || active" theme="column"/><Button type="submit" variant="outline" :disabled="disabled || active" :loading="focus.saving">保存时长</Button></form><p>{{active?'本轮进行中，结束后可调整时长。':'下一轮使用保存的时长，不会自动连开。'}}</p></section>
      </aside>
    </div>
    <section class="focus-records" aria-label="今日专注记录"><div class="section-heading"><h2>今日记录</h2><span class="muted">{{focus.today}}</span></div><p v-if="!focus.todayRecords.length" class="muted">还没有完成的专注轮次，先从一件小事开始。</p><ol v-else><li v-for="record in focus.todayRecords" :key="record.id"><span class="focus-record-check" aria-hidden="true">✓</span><span class="focus-record-title">{{record.taskTitle}}</span><span>{{durationLabel(record.durationMs)}}</span><time :datetime="new Date(record.completedAt).toISOString()">{{clockTime(record.completedAt)}}</time></li></ol><p class="focus-footnote">计时不代表持续投入，也不会自动勾选任务。正计时暂停期间不累计时长。</p></section>
    <Dialog v-model:visible="ending" header="结束这一轮？" :confirm-btn="{content:recordsOnStop?'结束并记录':'结束计时',loading:focus.saving,disabled:focus.loading}" cancel-btn="继续这一轮" :close-on-overlay-click="false" @confirm="finish"><p>{{recordsOnStop?'这次会记录实际计时时长，任务状态保持不变。':'中途结束不会计入完成轮数，任务状态保持不变。'}}</p></Dialog>
  </div>
</template>
