<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { Button, Dialog, InputNumber, RadioGroup } from 'tdesign-vue-next';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import type { FocusMode } from '../domain/pomodoro.ts';
import { setTaskCompletion } from '../domain/tasks.ts';
import { categoryLabels } from '../domain/activity.ts';
import { activeFocusSelection } from '../domain/pomodoro.ts';
import SelectField from '../components/SelectField.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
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
const statusLabel=computed(()=>{
  if(session.value?.status==='completed' && session.value.mode===mode.value) return '本轮已结束';
  if(session.value?.status==='paused') return '已暂停';
  if(!active.value) return mode.value==='break'?'准备休息':'准备开始';
  if(mode.value==='break') return '休息中';
  return session.value?.taskCategory==='entertainment'?'娱乐计时中':'专注中';
});
const dialAngle=computed(()=>mode.value==='countup'?(focus.elapsed%60000)*.006:progress.value*3.6);
async function run(action:()=>Promise<void>) {localError.value='';try{await action();}catch(e){localError.value=e instanceof Error?e.message:'操作未保存，请重试';}}
async function start() {
  const task=(mode.value==='focus' || mode.value==='countup') && selectedTask.value?eligibleTasks.value.find(task=>task.id===selectedTask.value):null;
  if((mode.value==='focus' || mode.value==='countup') && selectedTask.value && !task){localError.value='所选任务已完成或不存在，请重新选择。';return;}
  await run(()=>focus.start(mode.value,task?{id:task.id,title:task.title,category:task.category}:null));
}
const recordsOnStop=computed(()=>session.value?.mode==='countup' || session.value?.taskCategory==='entertainment');
async function finish() {await run(()=>recordsOnStop.value?focus.stop():focus.reset());if(!focus.error)ending.value=false;}
function changeMode(value:unknown) {if(active.value || (value!=='focus' && value!=='break' && value!=='countup'))return;mode.value=value;}
const presets=computed(()=>mode.value==='break'?[5,10,15]:[15,25,45,60]);
const activePreset=computed(()=>mode.value==='break'?focus.state.settings.breakMinutes:focus.state.settings.focusMinutes);
async function pickPreset(mins:number) {
  if(disabled.value || active.value)return;
  if(mode.value==='break') {
    breakMinutes.value=mins;
    await run(()=>focus.configure({focusMinutes:focus.state.settings.focusMinutes,breakMinutes:mins}));
  } else {
    focusMinutes.value=mins;
    await run(()=>focus.configure({focusMinutes:mins,breakMinutes:focus.state.settings.breakMinutes}));
  }
}
const completedLinkedTask=computed(()=>{
  if(!session.value || session.value.status!=='completed' || session.value.mode!=='focus' || !session.value.taskId)return null;
  const t=workspace.state.tasks.find(item=>item.id===session.value?.taskId);
  return t && t.status!=='done' ? t : null;
});
async function completeLinkedAfterFocus() {
  const t=completedLinkedTask.value;
  if(!t || workspace.saving)return;
  try {
    await workspace.mutate(s=>setTaskCompletion(s,t.id,true,new Date().toISOString()));
    workspace.notice=`已完成「${t.title}」`;
  } catch { /* workspace retains visible error */ }
}
async function startBreakAfterFocus() {
  if(disabled.value || active.value)return;
  mode.value='break';
  await run(()=>focus.start('break',null));
}
async function saveSettings() {await run(()=>focus.configure({focusMinutes:focusMinutes.value,breakMinutes:breakMinutes.value}));}
function clockTime(value:number) {return new Date(value).toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit'});}
function durationLabel(value:number) {
  const seconds=Math.floor(value/1000);
  return seconds<60?`${seconds} 秒`:`${Math.floor(seconds/60)} 分钟${seconds%60?` ${seconds%60} 秒`:''}`;
}
</script>
<template>
  <div class="sketch-workspace focus-page">
    <header class="page-heading">
      <h1>番茄钟</h1>
      <RouterLink to="/today" class="text-button focus-return">
        <svg aria-hidden="true" viewBox="0 0 24 24"><path d="M20 12H4m6-6-6 6 6 6"/></svg>
        回到清单
      </RouterLink>
    </header>
    <div class="focus-layout">
      <section class="focus-paper" aria-label="专注计时">
        <RadioGroup :value="mode" :options="[{label:'倒计时',value:'focus'},{label:'正计时',value:'countup'},{label:'短休息',value:'break'}]" theme="button" variant="default-filled" :disabled="disabled || active" @change="changeMode"/>
        <div v-if="!active && mode!=='countup'" class="focus-preset-row" role="group" aria-label="快捷时长">
          <button v-for="mins in presets" :key="mins" type="button" class="focus-preset-pill" :class="{active:activePreset===mins}" :disabled="disabled" @click="pickPreset(mins)">{{mins}} 分钟</button>
        </div>
        <div class="focus-task-field">
          <SelectField v-if="!active && mode!=='break'" v-model="selectedTask" label="这轮准备做什么" :options="taskOptions" :disabled="disabled" filterable/>
          <div v-else class="focus-current-task">
            <span>{{mode==='break'?'短休息':'当前任务'}}</span>
            <strong>{{mode==='break'?'喝口水，活动一下':session?.taskTitle||'独立专注'}}</strong>
          </div>
        </div>
        <div class="focus-dial" :class="{'is-rest':mode==='break','is-running':session?.status==='running'}"
          role="timer" :aria-label="`${mode==='countup'?'已计时':'剩余'} ${displayTime}`" aria-live="off">
          <svg aria-hidden="true" class="focus-ring" viewBox="0 0 320 320">
            <g class="focus-pencil-outline">
              <path d="M164 5C79 2 8 67 5 156 2 244 70 317 160 315c83 1 154-66 155-154C317 67 242 2 149 5"/>
              <path d="M36 64Q79 3 158 7M288 250c-23 36-73 66-123 63M7 177c.5 23 11 57 27 74" opacity=".45"/>
            </g>
            <circle cx="160" cy="160" r="148" class="focus-ring-track"/>
            <circle v-if="progress>0" cx="160" cy="160" r="148" class="focus-ring-value"
              pathLength="100" :stroke-dasharray="progress+' 100'" transform="rotate(-90 160 160)"/>
            <line v-for="n in 60" :key="n" x1="160" y1="26" x2="160" :y2="n%5===0?34:30"
              :transform="'rotate('+n*6+' 160 160)'" :class="n%5===0?'focus-ring-hour':'focus-ring-tick'"/>
            <circle cx="160" cy="12" r="6" class="focus-ring-marker" :transform="'rotate('+dialAngle+' 160 160)'"/>
          </svg>
          <div class="focus-dial-content">
            <svg class="focus-sketch" aria-hidden="true" viewBox="0 0 68 54">
              <g v-if="mode==='break'">
                <path class="sketch-shadow" d="M9 43q15-3 46 0l-6 3-37 .6 10 2 22-.3"/>
                <path d="M47 23c17-6 16 13-.8 12" class="sketch-line"/>
                <path class="sketch-cup" d="M13 19.5q16-4 36-1-1 22-11 24.5l-13 .4Q15 42 13 19.5Z"/>
                <path class="sketch-line" d="M13 19.5q0 19 11 24 7 1 15-.5c7-3 9-17 10-25q-22-3-36 1.5Zm.3.2q18 5 34.7-.8M19 26l4 9m-1-7 2 5"/>
                <path class="sketch-steam" d="M24 12c3-4-5-4 0-9m7 10c5-5-4-6 2-11m5 10c3-3-3-3 1-7"/>
              </g>
              <g v-else>
                <path class="sketch-shadow" d="M12 45q14 3 44-1l-34 4 26-.2-16 2"/>
                <path class="sketch-tomato" d="M34 14C19 8 8 21 13 34q6 16 24 11c11 2 21-8 19-20-2-10-12-14-22-11Z"/>
                <path class="sketch-shade" d="M12 28c4 13 24 17 35 8q7-6 8-13c3 13-6 24-18 22Q13 49 12 28Z"/>
                <path class="sketch-line" d="M34 14C19 8 8 22 13 34q6 16 23 11c11 2 22-8 20-20-2-10-13-15-22-11Z"/>
                <path class="sketch-line" d="M34 15Q34 11 37 5m-4 7-9-4 4 6-9 2 10 1-3 6 8-5 6 4-1-5 9-1-10-3 5-4-7 2" />
                <path class="sketch-hatch" d="M37 41l3-2m1 2 5-4m-1 3 5-5m-2 4 3-3M9 28q-1 5 3 11M55 18q4 5 3.6 9"/>
                <path class="sketch-highlight" d="M18 27q.3-3 3-5m-3.2 9v.5"/>
              </g>
            </svg>
            <span class="focus-time" :class="{'long-time':displayTime.length>6}">{{displayTime}}</span>
            <p class="focus-status">{{statusLabel}}</p>
            <p class="focus-duration">{{mode==='countup'?'已累计':mode==='break'?'休息 '+focus.state.settings.breakMinutes+' 分钟':'专注 '+focus.state.settings.focusMinutes+' 分钟'}}</p>
          </div>
        </div>
        <div class="focus-controls">
          <Button v-if="!active" theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="start">
            <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M6 3.5 16.5 10 6 16.5Z"/></svg>
            {{mode==='break'?'开始休息':mode==='countup'?'开始正计时':'开始专注'}}
          </Button>
          <Button v-else theme="primary" size="large" :loading="focus.saving" :disabled="disabled" @click="run(session?.status==='running'?()=>focus.pause():()=>focus.resume())">
            <svg viewBox="0 0 20 20" aria-hidden="true">
              <path v-if="session?.status==='running'" d="M5 4h3v12H5zm7 0h3v12h-3Z"/>
              <path v-else d="M6 3.5 16.5 10 6 16.5Z"/>
            </svg>
            {{session?.status==='running'?'暂停':mode==='break'?'继续休息':mode==='countup'?'继续正计时':'继续专注'}}
          </Button>
          <Button v-if="active" variant="outline" size="large" :disabled="disabled" @click="ending=true">结束这一轮</Button>
          <Button v-else-if="session" variant="outline" size="large" :disabled="disabled" @click="run(()=>focus.reset())">重置</Button>
        </div>
        <div v-if="!active && session?.status==='completed' && session.mode==='focus'" class="focus-after-card" role="status">
          <span class="focus-after-title">✦ 本轮专注已完成</span>
          <button v-if="completedLinkedTask" type="button" class="button" :disabled="workspace.saving" @click="completeLinkedAfterFocus">✓ 顺手完成「{{completedLinkedTask.title}}」</button>
          <button type="button" class="button secondary" :disabled="disabled" @click="startBreakAfterFocus">☕ 休息 {{focus.state.settings.breakMinutes}} 分钟</button>
        </div>
        <p class="focus-save-note" :class="{'is-empty':!focus.notice && !localError}" :role="localError?'alert':focus.notice?'status':undefined">{{localError || focus.notice || ' '}}</p>
        <p class="focus-footnote">切换页面可继续计时，刷新后自动恢复。关闭网页或休眠可能错过提醒。</p>
      </section>
      <aside class="focus-side">
        <section class="focus-summary-paper" aria-label="今日计时统计">
          <h2>今天的计时</h2>
          <div class="focus-statistics">
            <div><strong>{{focus.summary.rounds}}<small> 轮</small></strong><span>计时记录</span></div>
            <div><strong>{{focus.summary.minutes}}<small> 分钟</small></strong><span>累计时长</span></div>
          </div>
        </section>
        <section class="focus-settings-paper">
          <h2>时长设置</h2>
          <form ref="settingsForm" @submit.prevent="saveSettings">
            <div><label for="focus-minutes">专注（分钟）</label><InputNumber v-model="focusMinutes" :min="1" :max="180" :decimal-places="0" :disabled="disabled || active" theme="column"/></div>
            <div><label for="break-minutes">休息（分钟）</label><InputNumber v-model="breakMinutes" :min="1" :max="60" :decimal-places="0" :disabled="disabled || active" theme="column"/></div>
            <Button type="submit" variant="outline" :disabled="disabled || active" :loading="focus.saving">保存时长</Button>
          </form>
          <p>{{active?'结束当前计时后可调整。':'保存后下一轮生效，需手动开始。'}}</p>
        </section>
        <section class="focus-summary-paper entertainment-budget" aria-label="今日娱乐时间">
          <header><h2>今天的娱乐时间</h2><RouterLink to="/settings" class="text-button" aria-label="调整娱乐预算">调整预算</RouterLink></header>
          <p class="budget-number"><strong>{{entertainmentUsed}}</strong> / {{entertainmentBudget}} 分钟</p>
          <div class="progress-track" role="progressbar" aria-label="今日娱乐时间使用情况" :aria-valuenow="Math.min(100,entertainmentBudget?focus.entertainment.usedMs/focus.entertainment.budgetMs*100:0)" aria-valuemin="0" aria-valuemax="100">
            <div :style="{width:`${entertainmentBudget?Math.min(100,focus.entertainment.usedMs/focus.entertainment.budgetMs*100):0}%`}"></div>
          </div>
          <p>{{entertainmentMessage}}</p>
          <p>包含当前计时，暂停时不累计。不会监控或关闭游戏。</p>
        </section>
      </aside>
    </div>
    <section class="focus-records" aria-label="今日专注记录"><div class="section-heading"><h2>今日记录</h2><span class="muted">{{focus.today}}</span></div><p v-if="!focus.todayRecords.length" class="muted">还没有完成的专注轮次，先从一件小事开始。</p><ol v-else><li v-for="record in focus.todayRecords" :key="record.id"><span class="focus-record-check" aria-hidden="true">✓</span><span class="focus-record-title">{{record.taskTitle}}</span><span>{{durationLabel(record.durationMs)}}</span><time :datetime="new Date(record.completedAt).toISOString()">{{clockTime(record.completedAt)}}</time></li></ol><p class="focus-footnote">倒计时到时、正计时结束时记录时长，娱乐提前结束也记入实际时长。暂停不计时，任务需手动勾选完成。</p></section>
    <Dialog v-model:visible="ending" header="结束这一轮？" :confirm-btn="{content:recordsOnStop?'结束并记录':'结束计时',loading:focus.saving,disabled:focus.loading}" cancel-btn="继续这一轮" :close-on-overlay-click="false" @confirm="finish"><p>{{recordsOnStop?'这次会记录实际计时时长，任务状态保持不变。':'中途结束不会计入完成轮数，任务状态保持不变。'}}</p></Dialog>
    <BottomHorizonScene scene="focus" position="center 50%" :height="220"/>
  </div>
</template>
<style scoped>
.focus-page .page-heading,.focus-page .focus-layout,.focus-page .focus-records{max-width:1040px;margin-inline:auto}
.focus-page .page-heading{margin:12px auto 14px}
.focus-page .focus-paper{padding:18px 22px 16px}
.focus-page .focus-task-field{margin-top:12px;min-height:54px}
.focus-page .focus-dial{width:clamp(210px,27vh,244px);margin:10px auto 12px}
.focus-page .focus-records{margin-top:14px;padding:14px 18px;background:color-mix(in srgb,var(--surface) 88%,transparent);backdrop-filter:blur(4px)}
.focus-preset-row{display:flex;flex-wrap:wrap;justify-content:center;gap:8px;margin-top:10px}
.focus-preset-pill{padding:3px 11px;border-radius:999px;border:1px solid var(--line);background:var(--page);color:var(--muted);font-size:12px;font-weight:500;cursor:pointer;transition:background .15s,border-color .15s,color .15s}
.focus-preset-pill.active{background:color-mix(in srgb,var(--accent) 15%,var(--surface));border-color:color-mix(in srgb,var(--accent) 48%,var(--line));color:var(--accent);font-weight:600}
.focus-after-card{margin-top:14px;padding:10px 14px;border-radius:12px;border:1px solid color-mix(in srgb,var(--warm,#b87d1c) 35%,var(--line));background:color-mix(in srgb,var(--butter,#ffe59e) 26%,var(--surface));display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:10px}
.focus-after-title{font-size:12.5px;font-weight:600;color:var(--ink)}
</style>
