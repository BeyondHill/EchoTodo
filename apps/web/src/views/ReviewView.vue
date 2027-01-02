<script setup lang="ts">
import { computed, onUnmounted, ref, shallowRef, watch } from 'vue';
import { useRouter } from 'vue-router';
import { dailyReview, shiftDay } from '../domain/planner.ts';
import { scheduleTask } from '../domain/taskActions.ts';
import { dailyHabitSummary } from '../domain/habits.ts';
import { echoMilestones, monthlyEchoSummary, weeklyEchoTrend } from '../domain/echoes.ts';
import type { EchoMilestone } from '../domain/echoes.ts';
import { exportEchoCardPng } from '../domain/echoCard.ts';
import { hallEchoMilestones } from '../domain/journal.ts';
import type { Task } from '../domain/model.ts';
import { focusSummary } from '../domain/pomodoro.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import { useHabitHall } from '../state/useHabitHall.ts';
import { useJournal } from '../state/useJournal.ts';
import { useTheme } from '../state/useTheme.ts';
import TaskForm from '../components/TaskForm.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const router=useRouter();
const store=useWorkspace();
const account=useAccount();
const focus=usePomodoro();
const habitHall=useHabitHall();
const journal=useJournal();
const { tx, categoryLabelsMap }=useWorkspaceI18n();
const { resolved: resolvedTheme }=useTheme();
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
const milestones=computed(()=>[
  ...echoMilestones(store.state),
  ...hallEchoMilestones(habitHall.myItems),
]);
const groups=computed(()=>[
  {name:tx('当天完成','Completed','この日に完了','당일 완료'),items:review.value.completed,empty:tx('当天还没有完成记录。','No completed tasks on this day.','完了記録はまだありません。','완료된 기록이 없습니다.')},
  {name:tx('仍未完成','Still Pending','未完了の予定','아직 남은 할 일'),items:review.value.pending,empty:tx('当天计划中没有待办事项。','No unfinished tasks scheduled for this day.','未完了の予定はありません。','남은 예정 할 일이 없습니다.')},
  {name:tx('次日计划','Next Day’s Plan','翌日の予定','다음 날 계획'),items:review.value.tomorrow,empty:tx('次日还没有安排。','Nothing scheduled for the next day yet.','翌日の予定はまだありません。','다음 날 예정된 할 일이 없습니다.')},
]);
const projects=computed(()=>new Map(store.state.projects.map(p=>[p.id,p.title])));
const editing=shallowRef<Task>();
const adding=ref(false);
async function deferPendingToTomorrow(items:Task[]) {
  if(store.saving || !items.length)return;
  const ids=new Set(items.map(t=>t.id));
  try {
    await store.mutate(state=>{
      let nextState=state;
      for(const id of ids) {
        const cur=nextState.tasks.find(t=>t.id===id);
        if(!cur || cur.status==='done')continue;
        nextState=scheduleTask(nextState,id,next.value);
      }
      return nextState;
    });
    store.notice=tx(`已顺延到 ${next.value.slice(5)}`, `Deferred to ${next.value.slice(5)}`, `${next.value.slice(5)} へ順延しました`, `${next.value.slice(5)}로 순연됨`);
  } catch { /* store retains visible error */ }
}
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
let cloudNoteTimer: ReturnType<typeof setTimeout>|undefined;
let pendingCloudNote: { day: string; text: string } | null = null;
function flushPendingCloudNote() {
  if (!pendingCloudNote) return;
  const { day: targetDay, text } = pendingCloudNote;
  pendingCloudNote = null;
  clearTimeout(cloudNoteTimer);
  cloudNoteTimer = undefined;
  if (!account.user) return;
  void journal.saveCloudReviewNote(targetDay, text).then(() => {
    if (day.value === targetDay) message.value = tx('已保存到云端', 'Saved to cloud', 'クラウドに保存済み', '클라우드에 저장됨');
  }).catch(() => {
    if (day.value === targetDay) message.value = tx('已保存在本机，云端同步稍后重试', 'Saved locally; cloud sync will retry later', '端末に保存済み（クラウド同期は後で再試行）', '기기에 저장됨 (클라우드 동기화는 잠시 후 재시도)');
  });
}
onUnmounted(() => { flushPendingCloudNote(); });
watch([noteKey, ()=>journal.cloudReviewNotes[day.value]],([key, cloudVal])=>{
  flushPendingCloudNote();
  message.value='';unavailable.value=false;
  if(account.user && typeof cloudVal==='string') {
    note.value=cloudVal;
    return;
  }
  try {note.value=localStorage.getItem(key) ?? '';}
  catch {unavailable.value=true;message.value=tx('无法读取，请检查浏览器存储权限', 'Unable to read storage — check browser permissions', 'ブラウザの保存権限を確認してください', '읽을 수 없습니다. 브라우저 저장소 권한을 확인해 주세요');}
},{immediate:true,flush:'sync'});
function saveNote() {
  try {
    if(note.value) localStorage.setItem(noteKey.value,note.value);
    else localStorage.removeItem(noteKey.value);
    message.value=account.user?tx('已保存，正在同步云端…', 'Saved · Syncing to cloud…', '保存済み・クラウド同期中…', '저장됨 · 클라우드 동기화 중…'):tx('已保存在此浏览器', 'Saved in this browser', 'このブラウザに保存済み', '이 브라우저에 저장됨');
  } catch {message.value=tx('未能保存，请先复制文字并检查浏览器存储', 'Could not save — please copy your text and check browser storage', '保存できませんでした。テキストをコピーして保存設定を確認してください', '저장하지 못했습니다. 텍스트를 먼저 복사한 뒤 브라우저 저장소를 확인해 주세요');}
  if(account.user) {
    pendingCloudNote = { day: day.value, text: note.value };
    clearTimeout(cloudNoteTimer);
    cloudNoteTimer = setTimeout(() => { flushPendingCloudNote(); }, 500);
  }
}
function exportTrendCard() {
  const dark = resolvedTheme.value === 'dark';
  const stamp = tx('回响', 'ECHO', '回響', '울림');
  const signature = tx('念念不忘，必有回响 · EchoTodo 回响', 'Every action leaves an echo · EchoTodo', '日々の歩みに、やさしい響きを · EchoTodo', '작은 실천마다 따뜻한 울림이 · EchoTodo');
  if(trendSpan.value==='week') {
    exportEchoCardPng({
      badge: tx('近 7 天回响', '7-Day Echoes', '直近7日間の響き', '최근 7일의 울림'),
      title: tx(`这一周，完成了 ${weekly.value.totalCompleted} 件实事`, `Completed ${weekly.value.totalCompleted} tasks this week`, `この1週間で ${weekly.value.totalCompleted} 件を達成`, `이번 주 ${weekly.value.totalCompleted}개의 할 일 완료`),
      subtitle: note.value.trim() || tx('一步一步记下，逐件完成，时间终会给你回响。', 'Write it down and finish step by step — time always leaves an echo.', 'ひとつずつ書き留めて進めた日々は、確かな響きになります。', '하나씩 적고 차근차근 완성한 시간은 언제나 따뜻한 울림으로 남습니다.'),
      metrics: [
        { label: tx('完成任务', 'Completed', '完了タスク', '완료 할 일'), value: tx(`${weekly.value.totalCompleted} 件`, `${weekly.value.totalCompleted}`, `${weekly.value.totalCompleted} 件`, `${weekly.value.totalCompleted}개`) },
        { label: tx('推进天数', 'Active Days', '前進した日', '실천한 날'), value: tx(`${weekly.value.activeDays} / 7 天`, `${weekly.value.activeDays} / 7d`, `${weekly.value.activeDays} / 7 日`, `${weekly.value.activeDays} / 7일`) },
        { label: tx('累计专注', 'Focus Time', '累計集中', '누적 집중'), value: tx(`${weekly.value.totalFocusMinutes} 分钟`, `${weekly.value.totalFocusMinutes} min`, `${weekly.value.totalFocusMinutes} 分`, `${weekly.value.totalFocusMinutes}분`) },
      ],
      footerDate: `${weekly.value.days[0]?.day ?? day.value} ~ ${day.value}`,
      fileName: `echotodo-week-${day.value}.png`,
      dark,
      stamp,
      signature,
    });
  } else {
    exportEchoCardPng({
      badge: tx(`月度回响 · ${monthly.value.month}`, `Monthly Echoes · ${monthly.value.month}`, `月間の響き · ${monthly.value.month}`, `월간 울림 · ${monthly.value.month}`),
      title: tx(`本月共完成 ${monthly.value.totalCompleted} 件事项`, `Completed ${monthly.value.totalCompleted} tasks this month`, `今月は合計 ${monthly.value.totalCompleted} 件を達成`, `이번 달 총 ${monthly.value.totalCompleted}개 완료`),
      subtitle: note.value.trim() || tx('把大目标拆成每天能完成的小步骤，就会看见远方。', 'Break big goals into calm daily steps and watch the horizon open.', '大きな目標も日々の小さな一歩に分ければ、遠くまで届きます。', '큰 목표를 매일 실천할 작은 걸음으로 나누면 멀리 나아갈 수 있습니다.'),
      metrics: [
        { label: tx('本月完成', 'Monthly Done', '今月の完了', '이번 달 완료'), value: tx(`${monthly.value.totalCompleted} 件`, `${monthly.value.totalCompleted}`, `${monthly.value.totalCompleted} 件`, `${monthly.value.totalCompleted}개`) },
        { label: tx('推进天数', 'Active Days', '前進した日', '실천한 날'), value: tx(`${monthly.value.activeDays} 天`, `${monthly.value.activeDays}d`, `${monthly.value.activeDays} 日`, `${monthly.value.activeDays}일`) },
        { label: tx('成果纪念', 'Milestones', '達成記念', '달성 기념'), value: tx(`${monthly.value.milestonesCount} 项`, `${monthly.value.milestonesCount}`, `${monthly.value.milestonesCount} 件`, `${monthly.value.milestonesCount}건`) },
        { label: tx('累计专注', 'Focus Time', '累計集中', '누적 집중'), value: tx(`${monthly.value.totalFocusMinutes} 分钟`, `${monthly.value.totalFocusMinutes} min`, `${monthly.value.totalFocusMinutes} 分`, `${monthly.value.totalFocusMinutes}분`) },
      ],
      footerDate: monthly.value.month,
      fileName: `echotodo-month-${monthly.value.month}.png`,
      dark,
      stamp,
      signature,
    });
  }
}
function exportMilestoneCard(item:EchoMilestone) {
  const badge = item.kind==='project'
    ? tx('项目竣工回响', 'Project Milestone', 'プロジェクト完了記念', '프로젝트 완료 울림')
    : item.kind==='habit'
      ? tx('习惯坚持回响', 'Habit Milestone', '習慣達成記念', '습관 실천 울림')
      : item.kind==='reward'
        ? tx('心愿兑现回响', 'Wish Redeemed', 'ご褒美交換記念', '소원 달성 울림')
        : tx('阶段成果回响', 'Stage Milestone', 'フェーズ完了記念', '단계 완료 울림');
  const metrics = item.kind==='habit'
    ? [
        { label: tx('累计坚持', 'Total Days', '累計達成', '누적 실천'), value: tx(`${item.completedCount} 天`, `${item.completedCount}d`, `${item.completedCount} 日`, `${item.completedCount}일`) },
        ...(item.spanDays ? [{ label: tx('跨越天数', 'Span', '期間', '기간'), value: tx(`${item.spanDays} 天`, `${item.spanDays}d`, `${item.spanDays} 日`, `${item.spanDays}일`) }] : []),
      ]
    : item.kind==='reward'
      ? [
          { label: tx('达成目标', 'Goal', '達成目標', '달성 목표'), value: item.projectTitle || tx('心愿达成', 'Wish Met', '目標達成', '소원 달성') },
          { label: tx('兑现日期', 'Redeemed On', '交換日', '교환 날짜'), value: item.achievedOn || day.value },
        ]
      : [
          { label: tx('完成事项', 'Completed', '完了項目', '완료 항목'), value: tx(`${item.completedCount} 件`, `${item.completedCount}`, `${item.completedCount} 件`, `${item.completedCount}개`) },
          ...(item.spanDays ? [{ label: tx('历时天数', 'Duration', '所要日数', '소요 일수'), value: tx(`${item.spanDays} 天`, `${item.spanDays}d`, `${item.spanDays} 日`, `${item.spanDays}일`) }] : []),
        ];
  exportEchoCardPng({
    badge,
    title: item.title,
    subtitle: item.note || tx('每一件认真完成的事，都是写给未来的回响。', 'Every task finished with care is an echo sent to the future.', '丁寧に取り組んだひとつひとつが、未来への響きになります。', '정성껏 마무리한 모든 일은 미래로 보내는 따뜻한 울림입니다.'),
    metrics,
    footerDate: item.achievedOn || day.value,
    fileName: `echotodo-milestone-${item.id}.png`,
    dark: resolvedTheme.value === 'dark',
    stamp: tx('回响', 'ECHO', '回響', '울림'),
    signature: tx('念念不忘，必有回响 · EchoTodo 回响', 'Every action leaves an echo · EchoTodo', '日々の歩みに、やさしい響きを · EchoTodo', '작은 실천마다 따뜻한 울림이 · EchoTodo'),
  });
}
</script>

<template>
  <div class="sketch-workspace review-page">
    <header class="page-heading">
      <div><p class="eyebrow">{{day}} · {{day===focus.today?tx('今天','Today','今日','오늘'):tx('往日','Archive','過去の記録','지난 기록')}}</p><h1>{{tx('每日回顾','Daily Review','毎日の振り返り','일일 회고')}}</h1></div>
      <div class="review-days">
        <button class="icon-button" :aria-label="tx('前一天','Previous day','前日','이전 날')" :disabled="day==='0001-01-01'" @click="selected=shiftDay(day,-1)">‹</button>
        <button class="text-button" :disabled="day===focus.today" @click="selected=''">{{tx('回到今天','Today','今日へ戻る','오늘로 이동')}}</button>
        <button class="icon-button" :aria-label="tx('后一天','Next day','翌日','다음 날')" :disabled="day>=focus.today" @click="selected=next===focus.today?'':next">›</button>
      </div>
    </header>
    <div class="review-stats">
      <div><small>{{tx('实际完成','Completed','完了数','실제 완료')}}</small><span><b>{{review.completed.length}}</b></span></div>
      <div><small>{{tx('计划中待办','Pending','未完了','남은 할 일')}}</small><span><b>{{review.pending.length}}</b></span></div>
      <div v-if="habitSummary.total"><small>{{tx('当天打卡','Habits','習慣チェック','당일 습관')}}</small><span><b>{{habitSummary.checked}}</b> / {{habitSummary.total}}</span></div>
      <div><small>{{account.user?tx('累计专注','Focus Time','集中時間','누적 집중'):tx('本机专注','Local Focus','集中時間','기기 집중')}}</small><span v-if="focus.ready && !focus.error"><b>{{summary.minutes}}</b> {{tx('分钟','min','分','분')}} · {{summary.rounds}} {{tx('轮','rounds','回','회')}}</span><span v-else>—</span></div>
    </div>
    <div class="review-body">
      <div>
        <p class="muted">{{tx('按实际完成日期统计。待办和次日计划随当前安排更新，点击任务可编辑。','Counted by actual completion date. Click any task to edit or defer.','完了日ベースで集計されます。タスクをクリックすると編集できます。','실제 완료 날짜 기준입니다. 항목을 클릭해 수정하거나 다음 날로 순연할 수 있습니다.')}}</p>
        <section v-for="(group,i) in groups" :key="group.name" class="review-group">
          <header><h2>{{group.name}} <small>{{group.items.length}}</small></h2>
            <button v-if="i===1 && group.items.length" type="button" class="text-button" :disabled="store.saving" @click="deferPendingToTomorrow(group.items)">↪ {{tx(`全部顺延到 ${next.slice(5)}`,`Roll all to ${next.slice(5)}`,`すべて ${next.slice(5)} へ順延`,`모두 ${next.slice(5)}로 순연`)}}</button>
            <button v-if="i===2" class="text-button" @click="adding=true">＋ {{tx(`安排到 ${next.slice(5)}`,`Add for ${next.slice(5)}`,`${next.slice(5)} に追加`,`${next.slice(5)}에 추가`)}}</button>
          </header>
          <div v-for="task in group.items" :key="task.id" class="review-row-wrap">
            <button type="button" class="review-row" @click="editing=task">
              <span :class="{'review-check':!i}" aria-hidden="true">{{!i?'✓':'○'}}</span>
              <span>{{task.title}}<small v-if="i && task.nextStep">{{task.nextStep}}</small></span>
              <small>{{projects.get(task.projectId || '') || tx('个人待办','Personal','個人','개인')}} ›</small>
            </button>
            <button v-if="i===1 && task.status!=='done'" type="button" class="review-defer-one" :disabled="store.saving" @click="deferPendingToTomorrow([task])">{{tx('顺延次日 →','Defer →','翌日へ →','다음 날로 →')}}</button>
          </div>
          <p v-if="!group.items.length" class="muted">{{group.empty}}</p>
        </section>
      </div>
      <aside class="review-note stationery-card">
        <label class="field"><span>✦ {{tx('留给明天的一句话','A One-Line Note for Tomorrow','明日の自分へ残すひとこと','내일의 나에게 남기는 한 문장')}}</span>
          <textarea v-model="note" rows="5" maxlength="2000" :placeholder="tx('今天有什么收获？明天想从哪件小事开始？\n写下后，明天会在「今天」顶图化作昨日回响…','What went well today? What small step comes first tomorrow?\nResurfaces tomorrow morning on your Today banner as Yesterday’s Echo…','今日できたことや、明日最初に手をつける小さな一歩を1行だけ。\n翌朝の「今日」画面に『昨日の響き』として届きます…','오늘 어떤 수확이 있었나요? 내일 가장 먼저 시작할 작은 일은 무엇인가요?\n내일 아침 오늘 배너에 「어제의 울림」으로 떠오릅니다…')" :disabled="unavailable" @input="saveNote"></textarea>
        </label>
        <small role="status">{{message || (note.trim()?tx('✦ 已保存 · 次日化作昨日回响','✦ Saved · Will greet you tomorrow as Yesterday’s Echo','✦ 保存済み · 翌朝「昨日の響き」になります','✦ 저장됨 · 내일 아침 어제의 울림으로 표시됩니다'):(account.user?tx('直接书写 · 自动同步云端','Type directly · Auto-syncs to cloud','入力すると自動でクラウド保存','입력 즉시 클라우드 자동 동기화'):tx('直接书写 · 自动保存到本机','Type directly · Auto-saved locally','入力すると自動でこの端末に保存','입력 즉시 이 기기에 자동 저장')))}}</small>
      </aside>
    </div>

    <section class="echo-panel" aria-labelledby="echo-trend-heading">
      <header class="echo-panel-head">
        <div>
          <p class="eyebrow">{{tx('念念不忘，必有回响','EVERY ACTION LEAVES AN ECHO','日々の歩みに、やさしい響きを','작은 실천마다 따뜻한 울림이')}}</p>
          <h2 id="echo-trend-heading">{{tx('周 / 月回顾趋势','Weekly & Monthly Trends','週・月の振り返りトレンド','주간 / 월간 회고 추이')}}</h2>
        </div>
        <div class="echo-head-actions">
          <button type="button" class="text-button" @click="exportTrendCard">{{tx('保存纪念卡 PNG','Export Echo Card PNG','記念カードPNGを保存','기념 카드 PNG 저장')}}</button>
          <div class="echo-tabs" role="tablist" aria-label="Span">
            <button type="button" role="tab" :aria-selected="trendSpan==='week'" :class="{active:trendSpan==='week'}" @click="trendSpan='week'">{{tx('近 7 天','Last 7 Days','直近7日間','최근 7일')}}</button>
            <button type="button" role="tab" :aria-selected="trendSpan==='month'" :class="{active:trendSpan==='month'}" @click="trendSpan='month'">{{tx(`本月（${monthly.month}）`,`Month (${monthly.month})`,`今月 (${monthly.month})`,`이번 달 (${monthly.month})`)}}</button>
          </div>
        </div>
      </header>

      <div v-if="trendSpan==='week'" class="echo-trend-body">
        <div class="echo-kpi-row">
          <div><small>{{tx('近 7 天完成','7-Day Completed','7日間の完了','7일간 완료')}}</small><strong>{{weekly.totalCompleted}}</strong></div>
          <div><small>{{tx('有推进的天数','Active Days','前進した日数','실천한 날')}}</small><strong>{{weekly.activeDays}} / 7</strong></div>
          <div><small>{{tx('专注时长','Focus Time','集中時間','집중 시간')}}</small><strong>{{weekly.totalFocusMinutes}} {{tx('分钟','m','分','분')}}</strong></div>
        </div>
        <div class="echo-bars" role="list" :aria-label="tx('近七日完成趋势', '7-day completion trend', '直近7日間の完了トレンド', '최근 7일 완료 추이')">
          <button
            v-for="point in weekly.days"
            :key="point.day"
            type="button"
            class="echo-bar-item"
            :class="{'is-selected':point.day===day}"
            :title="tx(`${point.day}：完成 ${point.completedCount} 件，专注 ${point.focusMinutes} 分钟`, `${point.day}: ${point.completedCount} completed, ${point.focusMinutes}m focus`, `${point.day}：完了 ${point.completedCount} 件・集中 ${point.focusMinutes} 分`, `${point.day}: 완료 ${point.completedCount}개 · 집중 ${point.focusMinutes}분`)"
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
        <p class="muted echo-hint">{{tx('点击任意一天可查看当天完成与待办详情；不以连续打卡惩罚。','Click any bar to inspect that day — no streak penalties.', '任意の日をクリックして詳細を表示。連続記録による罰則はありません。','원하는 날짜를 클릭해 상세 기록을 확인하세요. 연속 달성 강요가 없습니다.')}}</p>
      </div>

      <div v-else class="echo-trend-body">
        <div class="echo-kpi-row">
          <div><small>{{tx('本月完成','Monthly Done','今月の完了','이번 달 완료')}}</small><strong>{{monthly.totalCompleted}}</strong></div>
          <div><small>{{tx('推进天数','Active Days','前進した日数','실천한 날')}}</small><strong>{{monthly.activeDays}}</strong></div>
          <div><small>{{tx('达成成果纪念','Milestones','達成マイルストーン','달성 기념')}}</small><strong>{{monthly.milestonesCount}}</strong></div>
          <div><small>{{tx('专注时长','Focus Time','集中時間','집중 시간')}}</small><strong>{{monthly.totalFocusMinutes}} {{tx('分钟','m','分','분')}}</strong></div>
        </div>
        <div class="echo-categories">
          <div v-for="item in monthly.byCategory" :key="item.category" class="echo-cat-row">
            <span>{{categoryLabelsMap[item.category]}}</span>
            <div class="echo-cat-track">
              <div class="echo-cat-fill" :style="{width:`${monthly.totalCompleted ? Math.round(item.count / monthly.totalCompleted * 100) : 0}%`}"></div>
            </div>
            <small>{{item.count}}</small>
          </div>
        </div>
      </div>
    </section>

    <section class="echo-panel" aria-labelledby="echo-milestones-heading">
      <header class="echo-panel-head">
        <div>
          <p class="eyebrow">{{tx('项目、阶段、习惯与心愿成果','MILESTONES & REWARDS','プロジェクト・習慣・ご褒美の記録','프로젝트·습관·소원 달성 기록')}}</p>
          <h2 id="echo-milestones-heading">{{tx('回响纪念册','Echo Milestones','響きの記念帳','울림 기념첩')}} <small>{{milestones.length}}</small></h2>
        </div>
      </header>
      <div v-if="milestones.length" class="echo-milestone-grid">
        <div
          v-for="item in milestones"
          :key="`${item.kind}-${item.id}`"
          class="echo-milestone-card"
          role="button"
          tabindex="0"
          @click="openMilestone(item)"
          @keydown.enter.prevent="openMilestone(item)"
        >
          <div class="echo-milestone-top">
            <span class="echo-badge" :class="item.kind">{{item.kind==='project'?tx('项目回响','Project','プロジェクト','프로젝트'):item.kind==='habit'?tx('习惯回响','Habit','習慣','습관'):item.kind==='reward'?tx('心愿回响','Reward','ご褒美','보상'):tx('阶段回响','Milestone','フェーズ','단계')}}</span>
            <div class="echo-milestone-right">
              <small>{{item.achievedOn || tx('已达成','Achieved','達成','달성')}}</small>
              <button type="button" class="card-save-btn" :title="tx('保存纪念卡 PNG','Save PNG','PNG保存','PNG 저장')" @click.stop="exportMilestoneCard(item)">PNG</button>
            </div>
          </div>
          <strong>{{item.title}}</strong>
          <p class="muted">
            <template v-if="item.kind==='habit'">
              {{tx(`累计打卡 ${item.completedCount} 天`,`${item.completedCount} total days`,`累計 ${item.completedCount} 日達成`,`누적 ${item.completedCount}일 인증`)}}
            </template>
            <template v-else-if="item.kind==='reward'">
              {{item.projectTitle || ''}} <template v-if="item.note"> · {{item.note}}</template>
            </template>
            <template v-else>
              {{tx(`完成 ${item.completedCount} 件事项`,`${item.completedCount} tasks completed`,`${item.completedCount} 件完了`,`${item.completedCount}개 완료`)}}
              <template v-if="item.kind==='stage' && item.projectTitle"> · {{item.projectTitle}}</template>
            </template>
          </p>
        </div>
      </div>
      <p v-else class="muted">{{tx('念念不忘，必有回响。完成一个跨天总任务、项目，累计打卡达到 7 / 21 / 50 / 100 天，或兑现心愿奖励后，这里会为你留下温暖的成果纪念。','Finish a project or milestone, reach 7 / 21 / 50 / 100 cumulative habit check-ins, or redeem a wish reward to collect warm Echo Cards here.','プロジェクト完了や累計 7 / 21 / 50 / 100 日の習慣達成、ご褒美の交換がここに記念カードとして残ります。','프로젝트나 단계를 마치고 습관 7 / 21 / 50 / 100일을 채우거나 소원 보상을 달성하면 이곳에 따뜻한 기념 카드가 남습니다.')}}</p>
    </section>

    <TaskForm v-if="adding || editing" :task="editing" :scheduled-on="next" :projects="store.state.projects" @close="close" @saved="close"/>
    <BottomHorizonScene scene="review" position="center 46%" :height="220"/>
  </div>
</template>

<style scoped>
.review-page{max-width:1040px;margin-inline:auto}
.review-row-wrap{display:flex;align-items:center;gap:8px}
.review-row-wrap .review-row{flex:1;min-width:0}
.review-defer-one{flex:none;border:1px solid var(--line);background:var(--surface);color:var(--accent);border-radius:999px;padding:2px 9px;font-size:11.5px;cursor:pointer}
.review-defer-one:hover:not(:disabled){background:var(--accent-soft);border-color:var(--accent)}
.stationery-card{background:color-mix(in srgb,var(--butter,#ffe59e) 12%,var(--surface));border:1px solid var(--line);border-radius:14px;padding:16px 18px}
.stationery-card textarea{background:repeating-linear-gradient(transparent,transparent 27px,color-mix(in srgb,var(--line) 68%,transparent) 27px 28px);line-height:28px;border:none;padding:2px 4px;box-shadow:none;resize:vertical}
.stationery-card textarea:focus{outline:none}
.echo-panel{margin-top:24px;padding:20px;background:var(--surface);border:1px solid var(--line);border-radius:12px 16px 11px 15px;box-shadow:var(--shadow)}
.echo-panel-head{display:flex;align-items:flex-end;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:16px}
.echo-panel-head h2{margin:4px 0 0;font-family:var(--font-journal);font-size:20px}
.echo-panel-head h2 small{font-size:13px;color:var(--muted);font-weight:400;margin-left:4px}
.echo-head-actions{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
.echo-milestone-right{display:flex;align-items:center;gap:8px}
.card-save-btn{border:1px solid var(--line);background:var(--surface);color:var(--accent);font:inherit;font-size:11px;padding:2px 8px;border-radius:999px;cursor:pointer}
.card-save-btn:hover{border-color:var(--accent);background:var(--accent-soft)}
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
