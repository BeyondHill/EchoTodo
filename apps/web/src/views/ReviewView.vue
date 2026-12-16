<script setup lang="ts">
import { computed, ref, shallowRef, watch } from 'vue';
import { dailyReview, shiftDay } from '../domain/planner.ts';
import type { Task } from '../domain/model.ts';
import { focusSummary } from '../domain/pomodoro.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import TaskForm from '../components/TaskForm.vue';

const store=useWorkspace();
const account=useAccount();
const focus=usePomodoro();
const selected=ref('');
const day=computed(()=>selected.value || focus.today);
const next=computed(()=>shiftDay(day.value,1));
const review=computed(()=>dailyReview(store.state.tasks,day.value));
const summary=computed(()=>focusSummary(focus.state.records,day.value));
const groups=computed(()=>[
  {name:'当天完成',items:review.value.completed,empty:'当天还没有完成记录。'},
  {name:'仍未完成',items:review.value.pending,empty:'当天计划中没有待办事项。'},
  {name:'次日计划',items:review.value.tomorrow,empty:'次日还没有安排。'},
]);
const projects=computed(()=>new Map(store.state.projects.map(p=>[p.id,p.title])));
const editing=shallowRef<Task>();
const adding=ref(false);
function close() {editing.value=undefined;adding.value=false;}

const noteKey=computed(()=>JSON.stringify(['taskloom-review-v1',import.meta.env.VITE_API_BASE_URL || '/api/v1',account.user?.id ?? null,day.value]));
const note=ref('');
const message=ref('');
const unavailable=ref(false);
watch(noteKey,key=>{
  note.value='';message.value='';unavailable.value=false;
  try {note.value=localStorage.getItem(key) ?? '';}
  catch {unavailable.value=true;message.value='无法读取，请检查浏览器存储权限';}
},{immediate:true,flush:'sync'});
function saveNote() {
  try {
    if(note.value) localStorage.setItem(noteKey.value,note.value);
    else localStorage.removeItem(noteKey.value);
    message.value='已保存在此浏览器';
  } catch {message.value='未能保存，请先复制文字并检查浏览器存储';}
}
</script>

<template>
  <div class="sketch-workspace review-page">
    <header class="page-heading">
      <div><p class="eyebrow">{{day}} · {{day===focus.today?'今天':'往日'}}</p><h1>每日回顾</h1></div>
      <div class="review-days">
        <button class="icon-button" aria-label="前一天" :disabled="day==='0001-01-01'" @click="selected=shiftDay(day,-1)">‹</button>
        <button class="text-button" :disabled="day===focus.today" @click="selected=''">回到今天</button>
        <button class="icon-button" aria-label="后一天" :disabled="day>=focus.today" @click="selected=next===focus.today?'':next">›</button>
      </div>
    </header>
    <div class="review-stats">
      <div><small>实际完成</small><span><b>{{review.completed.length}}</b> 件</span></div>
      <div><small>计划中待办</small><span><b>{{review.pending.length}}</b> 件</span></div>
      <div><small>本机专注</small><span v-if="focus.ready && !focus.error"><b>{{summary.minutes}}</b> 分钟 · {{summary.rounds}} 轮</span><span v-else>—</span></div>
    </div>
    <div class="review-body">
      <div>
        <p class="muted">按实际完成日期统计。待办和次日计划随当前安排更新，点击任务可编辑。</p>
        <section v-for="(group,i) in groups" :key="group.name" class="review-group">
          <header><h2>{{group.name}} <small>{{group.items.length}}</small></h2>
            <button v-if="i===2" class="text-button" @click="adding=true">＋ 安排到 {{next.slice(5)}}</button>
          </header>
          <button v-for="task in group.items" :key="task.id" class="review-row" @click="editing=task">
            <span :class="{'review-check':!i}" aria-hidden="true">{{!i?'✓':'○'}}</span>
            <span>{{task.title}}<small v-if="i && task.nextStep">{{task.nextStep}}</small></span>
            <small>{{projects.get(task.projectId || '') || '个人待办'}} ›</small>
          </button>
          <p v-if="!group.items.length" class="muted">{{group.empty}}</p>
        </section>
      </div>
      <aside class="review-note">
        <label class="field"><span>留给明天的一句话</span>
          <textarea v-model="note" rows="5" maxlength="500" placeholder="今天有什么收获？明天从哪里开始？" :disabled="unavailable" @input="saveNote"></textarea>
        </label>
        <small role="status">{{message || '自动保存到此浏览器，不随账号同步'}}</small>
      </aside>
    </div>
    <TaskForm v-if="adding || editing" :task="editing" :scheduled-on="next" :projects="store.state.projects" @close="close" @saved="close"/>
  </div>
</template>
