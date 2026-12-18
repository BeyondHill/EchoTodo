<script setup lang="ts">
import { computed, ref, shallowRef, watch } from 'vue';
import { useRouter } from 'vue-router';
import { dailyReview, shiftDay } from '../domain/planner.ts';
import { dailyHabitSummary } from '../domain/habits.ts';
import { echoMilestones, monthlyEchoSummary, weeklyEchoTrend } from '../domain/echoes.ts';
import type { EchoMilestone } from '../domain/echoes.ts';
import type { Task } from '../domain/model.ts';
import { focusSummary } from '../domain/pomodoro.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import TaskForm from '../components/TaskForm.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';

const router=useRouter();
const store=useWorkspace();
const account=useAccount();
const focus=usePomodoro();
const selected=ref('');
const trendSpan=ref<'week'|'month'>('week');
const day=computed(()=>selected.value || focus.today);
const next=computed(()=>shiftDay(day.value,1));
const review=computed(()=>dailyReview(store.state.tasks,day.value));
const habitSummary=computed(()=>dailyHabitSummary(store.state,day.value));
const summary=computed(()=>focusSummary(focus.state.records,day.value));
const focusRecords=computed(()=>focus.ready && !focus.error ? focus.state.records : []);
const weekly=computed(()=>weeklyEchoTrend(store.state.tasks,focusRecords.value,day.value));
const monthly=computed(()=>monthlyEchoSummary(store.state,focusRecords.value,day.value));
const milestones=computed(()=>echoMilestones(store.state));
const groups=computed(()=>[
  {name:'当天完成',items:review.value.completed,empty:'当天还没有完成记录。'},
  {name:'仍未完成',items:review.value.pending,empty:'当天计划中没有待办事项。'},
  {name:'次日计划',items:review.value.tomorrow,empty:'次日还没有安排。'},
]);
const projects=computed(()=>new Map(store.state.projects.map(p=>[p.id,p.title])));
const editing=shallowRef<Task>();
const adding=ref(false);
function close() {editing.value=undefined;adding.value=false;}
function selectTrendDay(targetDay:string) {selected.value=targetDay===focus.today?'':targetDay;}
function openMilestone(item:EchoMilestone) {
  if(item.kind==='habit') {
    void router.push('/habits');
    return;
  }
  if(item.kind==='reward') {
    if(item.projectId) {
      void router.push(`/projects/${encodeURIComponent(item.projectId)}`);
    } else {
      void router.push({path:'/habits',query:{tab:'rewards'}});
    }
    return;
  }
  if(item.kind==='project' && item.projectId) {
    void router.push(`/projects/${encodeURIComponent(item.projectId)}`);
    return;
  }
  const found=store.state.tasks.find(t=>t.id===item.id);
  if(found) editing.value=found;
}

const noteKey=computed(()=>JSON.stringify(['echotodo-review-v1',import.meta.env.VITE_API_BASE_URL || '/api/v1',account.user?.id ?? null,day.value]));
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
      <div v-if="habitSummary.total"><small>当天打卡</small><span><b>{{habitSummary.checked}}</b> / {{habitSummary.total}} 项</span></div>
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

    <section class="echo-panel" aria-labelledby="echo-trend-heading">
      <header class="echo-panel-head">
        <div>
          <p class="eyebrow">念念不忘，必有回响</p>
          <h2 id="echo-trend-heading">周 / 月回顾趋势</h2>
        </div>
        <div class="echo-tabs" role="tablist" aria-label="回顾周期">
          <button type="button" role="tab" :aria-selected="trendSpan==='week'" :class="{active:trendSpan==='week'}" @click="trendSpan='week'">近 7 天</button>
          <button type="button" role="tab" :aria-selected="trendSpan==='month'" :class="{active:trendSpan==='month'}" @click="trendSpan='month'">本月（{{monthly.month}}）</button>
        </div>
      </header>

      <div v-if="trendSpan==='week'" class="echo-trend-body">
        <div class="echo-kpi-row">
          <div><small>近 7 天完成</small><strong>{{weekly.totalCompleted}} 件</strong></div>
          <div><small>有推进的天数</small><strong>{{weekly.activeDays}} / 7 天</strong></div>
          <div><small>本机专注</small><strong>{{weekly.totalFocusMinutes}} 分钟</strong></div>
        </div>
        <div class="echo-bars" role="list" aria-label="近七日完成趋势">
          <button
            v-for="point in weekly.days"
            :key="point.day"
            type="button"
            class="echo-bar-item"
            :class="{'is-selected':point.day===day}"
            :title="`${point.day}：完成 ${point.completedCount} 件，专注 ${point.focusMinutes} 分钟`"
            @click="selectTrendDay(point.day)"
          >
            <span class="echo-bar-count">{{point.completedCount || ''}}</span>
            <span class="echo-bar-track">
              <span
                class="echo-bar-fill"
                :style="{height:`${weekly.maxCompleted ? Math.max(point.completedCount ? 14 : 4, Math.round(point.completedCount / weekly.maxCompleted * 100)) : 4}%`}"
              ></span>
            </span>
            <span class="echo-bar-day">{{point.label}}</span>
          </button>
        </div>
        <p class="muted echo-hint">点击任意一天可查看当天完成与待办详情；不以连续打卡惩罚。</p>
      </div>

      <div v-else class="echo-trend-body">
        <div class="echo-kpi-row">
          <div><small>本月完成</small><strong>{{monthly.totalCompleted}} 件</strong></div>
          <div><small>推进天数</small><strong>{{monthly.activeDays}} 天</strong></div>
          <div><small>达成成果纪念</small><strong>{{monthly.milestonesCount}} 项</strong></div>
          <div><small>本机专注</small><strong>{{monthly.totalFocusMinutes}} 分钟</strong></div>
        </div>
        <div class="echo-categories">
          <div v-for="item in monthly.byCategory" :key="item.category" class="echo-cat-row">
            <span>{{item.label}}</span>
            <div class="echo-cat-track">
              <div class="echo-cat-fill" :style="{width:`${monthly.totalCompleted ? Math.round(item.count / monthly.totalCompleted * 100) : 0}%`}"></div>
            </div>
            <small>{{item.count}} 件</small>
          </div>
        </div>
      </div>
    </section>

    <section class="echo-panel" aria-labelledby="echo-milestones-heading">
      <header class="echo-panel-head">
        <div>
          <p class="eyebrow">项目、阶段、习惯与心愿成果</p>
          <h2 id="echo-milestones-heading">回响纪念册 <small>{{milestones.length}}</small></h2>
        </div>
      </header>
      <div v-if="milestones.length" class="echo-milestone-grid">
        <button
          v-for="item in milestones"
          :key="`${item.kind}-${item.id}`"
          type="button"
          class="echo-milestone-card"
          @click="openMilestone(item)"
        >
          <div class="echo-milestone-top">
            <span class="echo-badge" :class="item.kind">{{item.kind==='project'?'项目回响':item.kind==='habit'?'习惯回响':item.kind==='reward'?'心愿回响':'阶段回响'}}</span>
            <small>{{item.achievedOn || '已达成'}}</small>
          </div>
          <strong>{{item.title}}</strong>
          <p class="muted">
            <template v-if="item.kind==='habit'">
              累计打卡 {{item.completedCount}} 天
              <template v-if="item.spanDays"> · 跨越 {{item.spanDays}} 天</template>
            </template>
            <template v-else-if="item.kind==='reward'">
              来自「{{item.projectTitle || '已达成目标'}}」
              <template v-if="item.note"> · {{item.note}}</template>
            </template>
            <template v-else>
              完成 {{item.completedCount}} 件事项
              <template v-if="item.spanDays"> · 历时 {{item.spanDays}} 天</template>
              <template v-if="item.kind==='stage' && item.projectTitle"> · {{item.projectTitle}}</template>
            </template>
          </p>
        </button>
      </div>
      <p v-else class="muted">念念不忘，必有回响。完成一个跨天总任务、项目，累计打卡达到 7 / 21 / 50 / 100 天，或兑现心愿奖励后，这里会为你留下温暖的成果纪念。</p>
    </section>

    <TaskForm v-if="adding || editing" :task="editing" :scheduled-on="next" :projects="store.state.projects" @close="close" @saved="close"/>
    <BottomHorizonScene scene="review" position="center 46%" :height="220"/>
  </div>
</template>

<style scoped>
.echo-panel{margin-top:24px;padding:20px;background:var(--surface);border:1px solid var(--line);border-radius:12px 16px 11px 15px;box-shadow:var(--shadow)}
.echo-panel-head{display:flex;align-items:flex-end;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:16px}
.echo-panel-head h2{margin:4px 0 0;font-family:var(--font-journal);font-size:20px}
.echo-panel-head h2 small{font-size:13px;color:var(--muted);font-weight:400;margin-left:4px}
.echo-tabs{display:inline-flex;gap:4px;padding:3px;border-radius:9px;background:var(--page);border:1px solid var(--line)}
.echo-tabs button{border:0;background:transparent;color:var(--muted);font:inherit;font-size:12px;padding:6px 12px;border-radius:7px;cursor:pointer}
.echo-tabs button.active{background:var(--accent-soft);color:var(--accent);font-weight:600}
.echo-kpi-row{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:12px;margin-bottom:16px}
.echo-kpi-row>div{padding:12px 14px;border-radius:10px;background:var(--page);border:1px solid var(--line)}
.echo-kpi-row small{display:block;font-size:12px;color:var(--muted);margin-bottom:4px}
.echo-kpi-row strong{font-size:18px;font-variant-numeric:tabular-nums}
.echo-bars{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:8px;align-items:end;padding:8px 4px 4px}
.echo-bar-item{display:flex;flex-direction:column;align-items:center;gap:6px;border:1px solid transparent;background:transparent;padding:6px 4px;border-radius:9px;cursor:pointer;color:var(--ink);font:inherit}
.echo-bar-item:hover{background:var(--page)}
.echo-bar-item.is-selected{background:var(--accent-soft);border-color:color-mix(in srgb,var(--accent) 40%,transparent)}
.echo-bar-count{font-size:11px;min-height:14px;color:var(--muted);font-variant-numeric:tabular-nums}
.echo-bar-track{width:22px;height:78px;border-radius:6px;background:var(--page);display:flex;align-items:flex-end;overflow:hidden;border:1px solid var(--line)}
.echo-bar-fill{width:100%;border-radius:5px 5px 0 0;background:var(--accent);transition:height .2s ease}
.echo-bar-day{font-size:11px;color:var(--muted);font-variant-numeric:tabular-nums}
.echo-hint{margin:10px 0 0;font-size:12px}
.echo-categories{display:grid;gap:10px}
.echo-cat-row{display:grid;grid-template-columns:46px minmax(0,1fr) 48px;align-items:center;gap:10px;font-size:13px}
.echo-cat-row small{text-align:right;color:var(--muted);font-variant-numeric:tabular-nums}
.echo-cat-track{height:9px;border-radius:999px;background:var(--page);overflow:hidden;border:1px solid var(--line)}
.echo-cat-fill{height:100%;background:var(--accent);border-radius:999px}
.echo-milestone-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:12px}
.echo-milestone-card{text-align:left;padding:14px 16px;border-radius:10px 14px 11px 12px;border:1px solid var(--line);background:var(--page);cursor:pointer;color:var(--ink);font:inherit;display:grid;gap:6px;transition:border-color .15s ease,transform .15s ease}
.echo-milestone-card:hover{border-color:var(--accent)}
.echo-milestone-top{display:flex;align-items:center;justify-content:space-between;gap:8px}
.echo-milestone-top small{color:var(--muted);font-size:11px;font-variant-numeric:tabular-nums}
.echo-badge{font-size:11px;padding:2px 8px;border-radius:999px;background:var(--accent-soft);color:var(--accent);font-weight:600}
.echo-badge.stage{background:color-mix(in srgb,#ba862d 15%,transparent);color:color-mix(in srgb,#ba862d 75%,var(--ink))}
.echo-badge.habit{background:color-mix(in srgb,#4d7c60 15%,transparent);color:color-mix(in srgb,#4d7c60 80%,var(--ink))}
.echo-badge.reward{background:color-mix(in srgb,#c58a24 18%,transparent);color:color-mix(in srgb,#9d6a14 82%,var(--ink))}
.echo-milestone-card strong{font-size:15px;line-height:1.4}
.echo-milestone-card p{margin:0;font-size:12px}
</style>
