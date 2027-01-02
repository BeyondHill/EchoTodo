<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import UiIcon from '../components/UiIcon.vue';
import QuietLandscape from '../components/QuietLandscape.vue';
import PaperLetter from '../components/PaperLetter.vue';
import { useTheme } from '../state/useTheme.ts';
import { swipeDirection } from '../domain/navigation.ts';
import { Button, Input, InputNumber } from 'tdesign-vue-next';
import type { InputProps } from 'tdesign-vue-next';
import { useWorkspace } from '../state/useWorkspace.ts';
import { localDate, selectTasks, selectTaskOverview, groupDailyTasks, scheduledTaskCounts } from '../domain/views.ts';
import type { TaskQuadrant, OverviewRange, OverviewStatus } from '../domain/views.ts';
import type { Task, Project, Habit, Reward, TaskStatus } from '../domain/model.ts';
import { createTask, upsertTask, setTaskCompletion, taskProjectIssue, updateProject } from '../domain/tasks.ts';
import { checkInHabit } from '../domain/habits.ts';
import { featuredProjectReward } from '../domain/rewards.ts';
import { projectColorHex, projectHealthSummary } from '../domain/projects.ts';
import { exportEchoCardPng } from '../domain/echoCard.ts';
import { scheduleTask, setTaskActivity, moveTaskToQuadrant } from '../domain/taskActions.ts';
import { calendarFestival, calendarWeek, lunarDateLabel, quickDate, resolveSelectedDay } from '../domain/dates.ts';
import { shiftDay } from '../domain/planner.ts';
import TaskForm from '../components/TaskForm.vue';
import TaskList from '../components/TaskList.vue';
import ProjectKanban from '../components/ProjectKanban.vue';
import ProjectRoadmap from '../components/ProjectRoadmap.vue';
import TodayHabitsStrip from '../components/TodayHabitsStrip.vue';
import TodayTeamTasksStrip from '../components/TodayTeamTasksStrip.vue';
import RewardBanner from '../components/RewardBanner.vue';
import RewardDialog from '../components/RewardDialog.vue';
import RedeemRewardDialog from '../components/RedeemRewardDialog.vue';
import ProjectPanel from '../components/ProjectPanel.vue';
import InviteCollaborateDialog from '../components/InviteCollaborateDialog.vue';
import { useTeams } from '../state/useTeams.ts';
import { useHabitHall } from '../state/useHabitHall.ts';
import { useJournal } from '../state/useJournal.ts';
import { useAccount } from '../state/useAccount.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import type { MyTeamTaskItem } from '../domain/teams.ts';
import type { PublicHabitSummary } from '../domain/hall.ts';
import DailyOverview from '../components/DailyOverview.vue';
import MonthCalendar from '../components/MonthCalendar.vue';
import TaskQuadrants from '../components/TaskQuadrants.vue';
import SelectField from '../components/SelectField.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import type { HorizonSceneName } from '../components/BottomHorizonScene.vue';
import AnimatedSprout from '../components/AnimatedSprout.vue';
import LanguageSwitcher from '../components/LanguageSwitcher.vue';
import { updateEntertainmentBudget } from '../domain/activity.ts';
import AccountPanel from '../components/AccountPanel.vue';
import { parseMultilingualQuickInput } from '../i18n/core.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const route = useRoute();
const router = useRouter();
const store = useWorkspace();
const teamsStore = useTeams();
const hallStore = useHabitHall();
const journalStore = useJournal();
const accountStore = useAccount();
const focusStore = usePomodoro();
const {
  tx,
  showLunar,
  setLunarPref,
  shortWeekdays,
  projectStatusMap,
  fmtMonthDay,
  fmtWeekdayLong,
} = useWorkspaceI18n();
const {mode,choose,temporary,scene,chooseScene,previewing,resolved:resolvedTheme}=useTheme();
const modeOptions=computed(()=>[
  {value:'system',label:tx('跟随系统','System','システム連動','시스템 설정')},
  {value:'light',label:tx('浅色','Light','ライト','라이트')},
  {value:'dark',label:tx('深色','Dark','ダーク','다크')},
] as const);
const now = ref(new Date());
let clock: ReturnType<typeof setInterval>;
onMounted(()=>{ clock=setInterval(()=>now.value=new Date(),30000); });
onUnmounted(()=>clearInterval(clock));
const today = computed(()=>localDate(now.value));
const tomorrow = computed(()=>quickDate(1,'','',now.value)!);
const view = computed(()=>String(route.params.view || 'project'));
const overviewRange=computed<OverviewRange>(()=>['three-days','week','month'].includes(String(route.query.range))?route.query.range as OverviewRange:'all');
const overviewStatus=computed<OverviewStatus>(()=>['done','all'].includes(String(route.query.status))?route.query.status as OverviewStatus:'pending');
const overviewProject=computed(()=>typeof route.query.project==='string' && (route.query.project==='none' || store.state.projects.some(p=>p.id===route.query.project))?route.query.project:'all');
const overviewProjectOptions=computed(()=>[{value:'all',label:tx('全部项目','All Projects','すべてのプロジェクト','전체 프로젝트')},{value:'none',label:tx('个人待办','Personal','個人タスク','개인 할 일')},...store.state.projects.map(p=>({value:p.id,label:p.title+(p.status==='archived'?tx('（已归档）',' (Archived)','（アーカイブ）',' (보관됨)'):'')}))]);
const overview=computed(()=>selectTaskOverview(store.state.tasks,today.value,{range:overviewRange.value,status:overviewStatus.value,projectId:overviewProject.value==='all'?undefined:overviewProject.value==='none'?null:overviewProject.value}));
const overviewAll=computed(()=>selectTaskOverview(store.state.tasks,today.value,{range:overviewRange.value,status:'all',projectId:overviewProject.value==='all'?undefined:overviewProject.value==='none'?null:overviewProject.value}));
const overviewPendingCount=computed(()=>overviewAll.value.tasks.filter(t=>t.status!=='done').length);
const overviewDoingCount=computed(()=>overviewAll.value.tasks.filter(t=>t.status==='doing').length);
const overviewDoneTasks=computed(()=>overviewAll.value.tasks.filter(t=>t.status==='done'));
const allDoneExpanded=ref(false);
const projectDoneExpanded=ref(false);
const collapsedDaily=ref<Record<string,boolean>>({done:true});
function toggleDailyGroup(id:string) {
  collapsedDaily.value={...collapsedDaily.value,[id]:!collapsedDaily.value[id]};
}
watch([overviewRange,overviewStatus,overviewProject],()=>{allDoneExpanded.value=false;});
watch(()=>route.params.id,()=>{projectDoneExpanded.value=false;});
function changeOverviewFilter(key:'range'|'status'|'project',value:string) {
  const defaults={range:'all',status:'pending',project:'all'};
  void router.replace({path:route.path,query:{...route.query,[key]:value===defaults[key]?undefined:value}});
}
function showAllPending() {
  void router.replace({path:route.path,query:{...route.query,range:undefined,status:undefined}});
}
const isMonth = computed(()=>view.value==='future' && route.query.layout==='month');
const isKanban = computed(()=>view.value==='project' && route.query.layout==='kanban');
const isRoadmap = computed(()=>view.value==='project' && route.query.layout==='roadmap');
const isQuadrants = computed(()=>route.query.layout==='quadrants');
const activeLayout = computed(()=>isMonth.value?'month':isKanban.value?'kanban':isRoadmap.value?'roadmap':isQuadrants.value?'quadrants':'list');
const layoutOptions = computed(()=>view.value==='project'
  ? [{label:tx('清单','List','リスト','리스트'),value:'list'},{label:tx('看板','Kanban','カンバン','칸반'),value:'kanban'},{label:tx('路线图','Roadmap','ロードマップ','로드맵'),value:'roadmap'},{label:tx('四象限','Matrix','4象限','4사분면'),value:'quadrants'}]
  : [{label:tx('清单','List','リスト','리스트'),value:'list'},{label:tx('四象限','Matrix','4象限','4사분면'),value:'quadrants'},...(view.value==='future'?[{label:tx('月历','Month','カレンダー','월간 달력'),value:'month'}]:[])]);
let weekTouch:Touch|undefined;
function shiftWeek(offset:number) {
  if(store.saving) return;
  const day=quickDate(offset*7,'0001-01-01','9999-12-31',dayDate.value);
  if(day) selectDay(day);
}
function finishWeek(event:TouchEvent) {
  const start=weekTouch, end=event.changedTouches[0];
  weekTouch=undefined;
  if(!start || !end || start.identifier!==end.identifier) return;
  const direction=swipeDirection(end.clientX-start.clientX,end.clientY-start.clientY);
  if(direction) shiftWeek(direction==='left'?1:-1);
}
const selectedOn = computed(()=>resolveSelectedDay(route.query.date,today.value));
watch(selectedOn,()=>{collapsedDaily.value={done:true};});
const isToday = computed(()=>selectedOn.value===today.value);
const dayDate = computed(()=>view.value==='today' ? new Date(`${selectedOn.value}T12:00:00`) : now.value);
const dayLabel = computed(()=>fmtMonthDay(dayDate.value));
const dayLunarLabel = computed(()=>{
  if (!showLunar.value) return '';
  const lunar = lunarDateLabel(selectedOn.value);
  const festival = calendarFestival(selectedOn.value);
  return [lunar ? `农历${lunar.full}` : '', festival ?? ''].filter(Boolean).join(' · ');
});
const yesterdayEcho = computed(()=>{
  const prev = shiftDay(selectedOn.value, -1);
  const cloud = journalStore.cloudReviewNotes[prev];
  if (accountStore.user && typeof cloud === 'string' && cloud.trim()) return cloud.trim();
  try {
    const key = JSON.stringify(['echotodo-review-v1', import.meta.env.VITE_API_BASE_URL || '/api/v1', accountStore.user?.id ?? null, prev]);
    return (localStorage.getItem(key) ?? '').trim();
  } catch { return ''; }
});
const todaySuggestions = computed(()=>{
  if (view.value !== 'today' || tasks.value.length > 0) return [];
  const inbox = selectTasks(store.state.tasks, 'inbox', today.value);
  if (inbox.length >= 3) return inbox.slice(0, 3);
  const seen = new Set(inbox.map(t => t.id));
  const parents = new Set(store.state.tasks.map(t => t.parentId).filter(Boolean));
  const activeIds = new Set(activeProjects.value.map(p => p.id));
  const extra = store.state.tasks.filter(t => t.status !== 'done' && !parents.has(t.id) && !seen.has(t.id) && t.scheduledOn !== selectedOn.value && !!t.projectId && activeIds.has(t.projectId));
  return [...inbox, ...extra].slice(0, 3);
});
async function scheduleToSelectedDay(task:Task) {
  try {
    await store.mutate(s => scheduleTask(s, task.id, selectedOn.value));
    store.notice = isToday.value ? tx('已安排到今天', 'Scheduled for Today', '今日に予定しました', '오늘로 배정됨') : tx(`已安排到 ${selectedOn.value}`, `Scheduled for ${selectedOn.value}`, `${selectedOn.value} に予定しました`, `${selectedOn.value}로 배정됨`);
  } catch { /* store keeps visible error */ }
}
function selectDay(date:string) {void router.replace({path:'/today',query:{...(date===today.value?{}:{date}),...(isQuadrants.value?{layout:'quadrants'}:{})}});}
function selectCalendarDay(date:string) {void router.replace({path:'/future',query:{layout:'month',date}});}
function changeTaskLayout(value:unknown) {
  void router.replace({path:route.path,query:{...route.query,layout:value==='list'?undefined:String(value),...(value==='month'?{date:selectedOn.value}:{})}});
}
const project = computed(()=>store.state.projects.find(p=>p.id===route.params.id));
const projectReward = computed(()=>project.value ? featuredProjectReward(store.state,project.value.id) : null);
const projectIssue = computed(()=>view.value==='project' ? taskProjectIssue(project.value,'todo') : '');
const titles = computed<Record<string,string>>(()=>({
  today:tx('今天','Today','今日','오늘'),
  all:tx('全部任务','All Tasks','すべてのタスク','전체 할 일'),
  future:tx('未来安排','Upcoming','今後の予定','다가오는 일정'),
  inbox:tx('待安排','Inbox','未定ボックス','대기함'),
  done:tx('已完成','Completed','完了済み','완료됨'),
  settings:tx('设置','Settings','設定','설정'),
}));
const title = computed(()=>view.value==='project' ? project.value?.title ?? tx('这个项目暂时找不到','Project not found','プロジェクトが見つかりません','프로젝트를 찾을 수 없습니다') : view.value==='today' && !isToday.value ? dayLabel.value : titles.value[view.value]);
const headerSubtitle = computed<Record<string,string>>(()=>({
  all:tx('跨日期与项目总览全局事项，按轻重缓急逐件推进。','See tasks across dates and projects, advancing step by step.','日付やプロジェクトを横断して全体を把握し、順に進めます。','날짜와 프로젝트를 아울러 전체 할 일을 한눈에 정리합니다.'),
  future:tx('提前安放接下来的日程与跨天计划，心里不慌。','Lay out upcoming schedules and multi-day spans calmly.','これからの予定や複数日の計画を落ち着いて配置します。','다가오는 일정과 기간 할 일을 미리 여유 있게 배치하세요.'),
  inbox:tx('先把脑海里的念头记下来，不必急着立刻排期。','Capture thoughts first — no rush to pick a date right away.','思いついたことをまず書き留め、日付はあとでゆっくり決めます。','떠오르는 생각을 먼저 적어 두고 일정은 나중에 천천히 정하세요.'),
  done:tx('回看每一次认真落地的足迹，也可随时撤回。','Look back on every finished step, or reopen anytime.','これまでに積み上げた完了記録を振り返ります。','차근차근 완성한 발자국을 돌아보고 언제든 되돌릴 수 있습니다.'),
  settings:tx('管理界面语言、云端账号、工作区数据、外观与温和娱乐预算。','Manage language, cloud account, backups, appearance, and gentle leisure budget.','表示言語・クラウド同期・外観・娯楽時間目安を管理します。','표시 언어, 클라우드 계정, 백업, 테마 및 여가 시간 예산을 관리합니다.'),
}));
const caption = computed<Record<string,string>>(()=>({
  today:'',
  all:tx('跨日期、跨项目查看任务，默认显示未完成事项。','Browse tasks across dates and projects (pending shown by default).','未完了タスクを中心に、日付・プロジェクト横断で表示します。','날짜·프로젝트별 할 일을 모아 보며 기본으로 미완료 항목을 표시합니다.'),
  future:tx('查看之后安排的任务，以及尚未结束的日期范围任务。','Upcoming scheduled tasks and active multi-day spans.','明日以降の予定と進行中の期間タスクを表示します。','앞으로 예정된 할 일과 진행 중인 기간 할 일을 확인합니다.'),
  inbox:tx('尚未设置单日安排或日期范围的任务。','Tasks without a scheduled date yet.','まだ日付が決まっていないタスクです。','아직 날짜가 지정되지 않은 할 일입니다.'),
  done:tx('查看完成记录，也可以撤回完成。','Completed history — click checkbox to reopen.','完了した記録です。チェックを外すと未完了に戻せます。','완료된 기록이며 언제든 다시 열 수 있습니다.'),
  settings:'',
}));
const tasks = computed(()=>view.value==='all'?overview.value.tasks:view.value==='project' ? store.state.tasks.filter(t=>t.projectId===project.value?.id) : view.value==='settings' ? [] : selectTasks(store.state.tasks,isMonth.value?'today':view.value as 'today'|'future'|'inbox'|'done',view.value==='today'||isMonth.value?selectedOn.value:today.value));
const overdue = computed(()=>selectTasks(store.state.tasks,'overdue',today.value));
const quadrantTasks = computed(()=>view.value==='today' && isToday.value ? [...tasks.value,...overdue.value] : tasks.value);
const dailyGroups = computed(()=>{
  const {doing,priority,todo,done}=groupDailyTasks(tasks.value);
  return [
    {id:'doing',label:tx('正在进行','In Progress','進行中','진행 중'),items:doing},
    {id:'priority',label:isToday.value?tx('今日重点','Today’s Focus','今日の重点','오늘의 중요'):tx('当天重点','Day’s Focus','この日の重点','이 날의 중요'),items:priority},
    {id:'todo',label:isToday.value?tx('今日待办','Today’s Tasks','今日のタスク','오늘 할 일'):tx('当天待办','Scheduled Tasks','この日のタスク','예정된 할 일'),items:todo},
    {id:'overdue',label:tx('此前未完成','Earlier Unfinished','これまでの未完了','이전 미완료 항목'),items:isToday.value?overdue.value:[]},
    {id:'done',label:tx('已完成','Completed','完了済み','완료됨'),items:done},
  ].filter(group=>group.items.length);
});
const complete = computed(()=>tasks.value.filter(t=>t.status==='done').length);
const inboxCount = computed(()=>selectTasks(store.state.tasks,'inbox',today.value).length);
const activeProjects = computed(()=>store.state.projects.filter(p=>p.status==='active'));
const projectProgress=computed(()=>{
  const parents=new Set(tasks.value.map(t=>t.parentId));
  const leaves=tasks.value.filter(t=>!parents.has(t.id));
  return {total:leaves.length,done:leaves.filter(t=>t.status==='done').length};
});
const projectPendingTasks=computed(()=>view.value==='project'?tasks.value.filter(t=>t.status!=='done'):[]);
const projectDoneTasks=computed(()=>view.value==='project'?tasks.value.filter(t=>t.status==='done'):[]);
async function markProjectCompleted() {
  if(!project.value || store.saving)return;
  const current=project.value;
  try {
    await store.mutate(s=>updateProject(s,{...current,status:'completed'}));
    store.notice=tx('项目已标记结项', 'Project marked completed', 'プロジェクトを完了にしました', '프로젝트 완료로 표시됨');
  } catch { /* store retains visible error */ }
}
const projectHealth=computed(()=>{
  if(!project.value)return null;
  const records=focusStore.ready && !focusStore.error ? focusStore.state.records : [];
  return projectHealthSummary(store.state,project.value,today.value,records);
});
const projectAccent=computed(()=>projectColorHex(project.value?.color));
const projectNotesDraft=ref('');
watch(project,p=>{projectNotesDraft.value=p?.notes ?? '';},{immediate:true});
async function saveProjectNotes() {
  if(!project.value || store.saving)return;
  const current=project.value;
  try {
    await store.mutate(s=>updateProject(s,{...current,notes:projectNotesDraft.value}));
    store.notice=tx('项目备忘已保存', 'Project notes saved', 'プロジェクトメモを保存しました', '프로젝트 메모 저장됨');
  } catch { /* store retains visible error */ }
}
async function moveProjectTaskStatus(task:Task,status:TaskStatus) {
  if(store.saving || task.status===status)return;
  try {
    if(status==='done') {
      await store.mutate(s=>setTaskCompletion(s,task.id,true,new Date().toISOString()));
    } else if(task.status==='done') {
      await store.mutate(s=>{
        let next=setTaskCompletion(s,task.id,false,new Date().toISOString());
        if(status==='doing') next=setTaskActivity(next,task.id,'doing');
        return next;
      });
    } else {
      await store.mutate(s=>setTaskActivity(s,task.id,status));
    }
  } catch { /* store retains visible error */ }
}
async function addProjectStage(stageTitle:string) {
  if(!project.value || store.saving || projectIssue.value)return;
  try {
    const stage=createTask({title:stageTitle,kind:'stage',projectId:project.value.id});
    await store.mutate(s=>upsertTask(s,stage));
  } catch { /* store retains visible error */ }
}
async function addStageStep(stage:Task,stepTitle:string) {
  if(!project.value || store.saving || projectIssue.value)return;
  try {
    const step=createTask({title:stepTitle,kind:'task',projectId:project.value.id,parentId:stage.id,category:stage.category});
    await store.mutate(s=>upsertTask(s,step));
  } catch { /* store retains visible error */ }
}
function exportProjectEchoCard() {
  if(!project.value || !projectHealth.value)return;
  const p=project.value;
  const h=projectHealth.value;
  const statusMap={
    active:tx('进行中', 'Active', '進行中', '진행 중'),
    paused:tx('暂歇', 'Paused', '休止中', '잠시 멈춤'),
    completed:tx('已圆满结项', 'Completed', '完了', '완료됨'),
    archived:tx('已归档', 'Archived', 'アーカイブ', '보관됨'),
  };
  exportEchoCardPng({
    badge:tx(`项目回响 · ${statusMap[p.status]}`, `Project Echo · ${statusMap[p.status]}`, `プロジェクト · ${statusMap[p.status]}`, `프로젝트 울림 · ${statusMap[p.status]}`),
    title:p.title,
    subtitle:p.notes?.trim() || p.description?.trim() || tx('把大目标拆成小步骤，一步一步听见回响。', 'Break big goals into calm steps, and hear every echo along the way.', '大きな目標を小さな一歩に分けて、着実に響きを重ねる。', '큰 목표를 작은 걸음으로 나누어 차근차근 울림을 만들어 갑니다.'),
    metrics:[
      {label:tx('任务完成', 'Tasks Done', '完了タスク', '완료 할 일'),value:`${h.done} / ${h.total}`},
      {label:tx('完成阶段', 'Stages Done', '完了フェーズ', '완료 단계'),value:`${h.stagesDone} / ${h.stagesTotal}`},
      {label:tx('累计专注', 'Focus Time', '累計集中', '누적 집중'),value:tx(`${h.focusMinutes} 分钟`, `${h.focusMinutes} min`, `${h.focusMinutes} 分`, `${h.focusMinutes}분`)},
    ],
    footerDate:p.dueOn ? tx(`目标截止 ${p.dueOn} · 记录于 ${today.value}`, `Target ${p.dueOn} · Logged ${today.value}`, `目標期限 ${p.dueOn} · 記録 ${today.value}`, `목표 마감 ${p.dueOn} · 기록일 ${today.value}`) : today.value,
    fileName:`echotodo-project-${today.value}.png`,
    dark:resolvedTheme.value==='dark',
    stamp:tx('回响', 'ECHO', '回響', '울림'),
    signature:tx('念念不忘，必有回响 · EchoTodo 回响', 'Every action leaves an echo · EchoTodo', '日々の歩みに、やさしい響きを · EchoTodo', '작은 실천마다 따뜻한 울림이 · EchoTodo'),
  });
}
const weekdays = computed(()=>calendarWeek(dayDate.value).map((item, idx) => ({
  ...item,
  label: shortWeekdays.value[idx] ?? item.label,
})));
const weekCounts=computed(()=>scheduledTaskCounts(store.state.tasks,{
  from:weekdays.value[0].date,through:weekdays.value[6].date,
}));
const taskForm = ref(false);
const editedTask = ref<Task>();
const parentTask = ref<Task>();
const projectForm = ref(false);
const editedProject = ref<Project>();
const collabDialog = ref(false);
const rewardForm = ref(false);
const editedReward = ref<Reward|null>(null);
const redeemingReward = ref<Reward|null>(null);
const quickTitle = ref('');
const quickError = ref('');
const quickFocused = ref(false);
const quickDayOverride = ref<string|null>(null);
const quickImportant = ref(false);
const quickProjectOverride = ref<string>('');
const quickIgnoreDateShorthand = ref(false);
const quickIgnoreImportantShorthand = ref(false);
watch(quickTitle, val => {
  if (!val) {
    quickIgnoreDateShorthand.value = false;
    quickIgnoreImportantShorthand.value = false;
  }
});
const parsedQuick = computed(() =>
  parseMultilingualQuickInput(quickTitle.value, today.value, shiftDay, {
    ignoreImportant: quickIgnoreImportantShorthand.value || quickImportant.value,
    ignoreDate: quickIgnoreDateShorthand.value || quickDayOverride.value !== null,
  }),
);
const effectiveQuickDay = computed<string|null>(() => {
  if (quickDayOverride.value === '__inbox__') return null;
  if (quickDayOverride.value) return quickDayOverride.value;
  if (parsedQuick.value.detectedDay) return parsedQuick.value.detectedDay;
  return view.value === 'today' ? selectedOn.value : null;
});
const effectiveQuickImportant = computed(() => quickImportant.value || parsedQuick.value.detectedImportant);
const selectableQuickProjects = computed(() => store.state.projects.filter(p => p.status !== 'archived' && p.status !== 'completed'));
const showQuickPills = computed(() => !projectIssue.value && (
  quickFocused.value ||
  !!quickTitle.value.trim() ||
  quickDayOverride.value !== null ||
  quickImportant.value ||
  !!quickProjectOverride.value
));
const entertainmentBudget = ref(90);
const entertainmentInput=ref<HTMLElement>();
watch(entertainmentInput,host=>{
  const input=host?.querySelector('input');
  if(input){input.id='entertainment-minutes';input.setAttribute('aria-label',tx('每日娱乐预算（分钟）','Daily leisure budget (minutes)','娯楽時間目安（分）','일일 여가 예산(분)'));}
},{flush:'post'});
watch(()=>store.state.settings.dailyEntertainmentMinutes,value=>{entertainmentBudget.value=value;},{immediate:true});
const quickEnter:InputProps['onEnter']=(_, {e})=>{
  if(e.isComposing)return;
  e.preventDefault();
  void quickAdd();
};
function openTask(task?:Task,parent?:Task) { editedTask.value=task; parentTask.value=parent; taskForm.value=true; }
function openProject(item?:Project) { editedProject.value=item; projectForm.value=true; }
function openProjectReward(reward?:Reward) { editedReward.value=reward??null; rewardForm.value=true; }
async function quickAdd() {
  if (store.saving || projectIssue.value) return;
  quickError.value='';
  try {
    const raw = quickTitle.value.trim();
    if (!raw) return;
    const titleToSave = parsedQuick.value.cleanTitle || raw;
    const projId = view.value === 'project'
      ? (project.value?.id ?? null)
      : (quickProjectOverride.value && store.state.projects.some(p => p.id === quickProjectOverride.value)
        ? quickProjectOverride.value
        : null);
    const task = createTask({
      title: titleToSave,
      projectId: projId,
      scheduledOn: effectiveQuickDay.value,
      important: effectiveQuickImportant.value,
    });
    await store.mutate(s => upsertTask(s, task));
    quickTitle.value = '';
    quickDayOverride.value = null;
    quickImportant.value = false;
    quickProjectOverride.value = '';
    quickIgnoreDateShorthand.value = false;
    quickIgnoreImportantShorthand.value = false;
  }
  catch(e) {quickError.value=e instanceof Error ? e.message : tx('未能保存', 'Could not save', '保存できませんでした', '저장하지 못했습니다');}
}
async function rescheduleAllOverdue(items:Task[], toInbox=false) {
  if (store.saving || !items.length) return;
  const ids = new Set(items.map(t => t.id));
  try {
    await store.mutate(state => {
      let next = state;
      for (const id of ids) {
        const cur = next.tasks.find(t => t.id === id);
        if (!cur || cur.status === 'done') continue;
        next = toInbox
          ? upsertTask(next, { ...cur, scheduledOn: null, startOn: null, dueOn: null })
          : scheduleTask(next, id, selectedOn.value);
      }
      return next;
    });
    store.notice = toInbox
      ? tx('已将此前未完成事项放回待安排', 'Returned earlier unfinished tasks to Inbox', '未完了タスクを未定ボックスに戻しました', '이전 미완료 항목을 대기함으로 되돌렸습니다')
      : isToday.value
        ? tx(`已将 ${items.length} 件未完成事项顺延到今天`, `Moved ${items.length} unfinished tasks to Today`, `未完了 ${items.length} 件を今日へ順延しました`, `미완료 ${items.length}개를 오늘로 순연했습니다`)
        : tx(`已将 ${items.length} 件未完成事项顺延到当天`, `Moved ${items.length} unfinished tasks to selected day`, `未完了 ${items.length} 件をこの日へ移動しました`, `미완료 ${items.length}개를 선택한 날짜로 이동했습니다`);
  } catch { /* store retains visible error */ }
}
async function toggle(task:Task) {
  try {await store.mutate(s=>setTaskCompletion(s,task.id,task.status!=='done',new Date().toISOString()));} catch { /* store retains visible error */ }
}
async function checkInTodayHabit(habit:Habit) {
  try {await store.mutate(s=>checkInHabit(s,habit.id,today.value,today.value));} catch { /* store retains visible error */ }
}
async function checkInTodayHallHabit(item:PublicHabitSummary) {
  await hallStore.checkIn(item.id,today.value);
}
async function toggleMyTeamTask(item:MyTeamTaskItem) {
  await teamsStore.updateTask(item.teamId,item.task.id,{status:item.task.status==='done'?'todo':'done'},today.value);
}
async function schedule(task:Task,offset:0|1) {
  try {
    await store.mutate(s=>scheduleTask(s,task.id,quickDate(offset)!));
    store.notice=offset===0?tx('已安排到今天', 'Scheduled for Today', '今日に予定しました', '오늘로 배정됨'):tx('已安排到明天', 'Scheduled for Tomorrow', '明日に予定しました', '내일로 배정됨');
  } catch { /* Failed persistence leaves the original task in place and shows store.error. */ }
}
async function togglePriority(task:Task) {
  if(store.saving)return;
  try {
    await store.mutate(state=>{
      const current=state.tasks.find(t=>t.id===task.id);
      if(!current || current.status==='done')throw new Error(tx('任务已更新，请重新查看清单', 'Task was updated — please refresh your list', 'タスクが更新されました。リストを確認してください', '할 일이 업데이트되었습니다. 목록을 다시 확인해 주세요'));
      return upsertTask(state,{...current,important:!task.important});
    });
  } catch { /* The workspace shows save errors and keeps the last saved order. */ }
}
async function activity(task:Task) {
  try {await store.mutate(s=>setTaskActivity(s,task.id,task.status==='doing'?'todo':'doing'));}
  catch { /* store retains visible error */ }
}
async function moveToQuadrant(task:Task,quadrant:TaskQuadrant) {
  if(store.saving)return;
  try {
    await store.mutate(state=>moveTaskToQuadrant(state,task.id,quadrant));
    store.notice=store.mode==='cloud'?tx('已移动并保存到云端', 'Moved & saved to cloud', '移動してクラウドに保存しました', '이동 후 클라우드에 저장됨'):tx('已移动并保存在此浏览器', 'Moved & saved locally', '移動してこの端末に保存しました', '이동 후 이 브라우저에 저장됨');
  } catch { /* Failed persistence leaves the task in its original quadrant and shows store.error. */ }
}
async function toggleMotion(event:Event) {
  const value=(event.target as HTMLInputElement).checked;
  try {await store.mutate(s=>({...s,settings:{...s.settings,reduceMotion:value}}));}
  catch { (event.target as HTMLInputElement).checked=store.state.settings.reduceMotion; }
}
async function saveEntertainmentBudget() {
  if(store.saving)return;
  try {await store.mutate(s=>updateEntertainmentBudget(s,entertainmentBudget.value));}
  catch { /* Store keeps the visible error and preserves the previous setting. */ }
}
async function projectSaved(id:string) {projectForm.value=false; await router.push(`/projects/${id}`);}
const viewScene = computed<HorizonSceneName>(() => {
  if (view.value === 'future') return 'lists';
  if (view.value === 'inbox') return 'inbox';
  if (view.value === 'done') return 'done';
  if (view.value === 'project') return 'projects';
  return 'all';
});
const viewScenePosition = computed(() => {
  if (view.value === 'future') return 'center 42%';
  if (view.value === 'inbox') return 'center 38%';
  if (view.value === 'done') return 'center 32%';
  if (view.value === 'project') return 'center 34%';
  return 'center 35%';
});
</script>

<template>
  <div class="sketch-workspace" :class="{'daily-page':view==='today','project-page':view==='project','overview-page':view==='all','priority-page':isQuadrants}">
  <div :class="{'day-layout':view==='today' && !isQuadrants}">
  <section class="workspace-main">
    <header class="page-heading" :class="{'journal-masthead':view!=='today'}">
      <div class="masthead-copy">
        <h1><span v-if="view==='today'" class="journal-title">{{title}}</span><template v-else>{{isMonth?tx('月历','Calendar','月間カレンダー','월간 달력'):title}}</template>
          <span v-if="view==='today'" class="day-label">{{isToday ? dayLabel + ' ' : ''}}{{fmtWeekdayLong(dayDate)}}<template v-if="dayLunarLabel"> · {{dayLunarLabel}}</template></span>
          <svg v-if="view==='today' && isToday" aria-hidden="true" class="sun-doodle" viewBox="0 0 82 50" stroke="currentColor" stroke-linejoin="round" stroke-linecap="round" stroke-width="1.9" fill="none">
            <path fill="#ffcf60" stroke="none" d="M25 31C18 9 51 2 54 22c4 20-25 25-29 9Z"/>
            <path d="M36 11c-17 2-18 25-3 29 21 6 28-25 7-29l-6 1M20 15l-5-4m14-4-1-5m12 4 1-5m10 9 4-5m2 13 7-3M17 25l-9-1m12 11-6 3m14 4-2 5"/>
            <path d="M33 23v2m10-3v2m-8 6q4 3 7-1" stroke="#514133"/>
            <path fill="var(--surface)" d="M41 42c-2-5 2-10 8-9 3-13 20-11 20 0 9-1 11 10 4 10-10 0-20 1-32-1Z"/>
            <path d="M58 29q4-2 7 2m-16 15h12" stroke-width="1.2"/>
          </svg>
        </h1>
        <p v-if="view==='project'" class="muted masthead-sub">{{project?.description || tx('把阶段与任务拆细，按自己的节奏稳步推进。','Break milestones into clear steps and move at your own calm pace.','フェーズとステップを細かく分け、自分のペースで着実に進めます。','단계와 할 일을 잘게 나누어 나만의 속도로 차분히 완성하세요.')}}</p>
        <p v-else-if="view!=='today' && headerSubtitle[view]" class="muted masthead-sub">{{headerSubtitle[view]}}</p>
      </div>
      <svg v-if="view!=='today'" class="masthead-postmark" viewBox="0 0 88 46" fill="none" stroke="currentColor" stroke-width="1.25" stroke-linecap="round" aria-hidden="true">
        <path d="M4 16q12-4 24 0t24 0M4 23q12-4 24 0t24 0M4 30q12-4 24 0t24 0"/>
        <circle cx="67" cy="23" r="15"/><circle cx="67" cy="23" r="11.5"/>
        <path d="M67 28v-9m0 3c-5-4-5-6-2-6m2 5c5-4 5-6 2-6"/>
      </svg>
      <div class="heading-actions">
        <button v-if="view==='today' && !isToday" type="button" class="text-button" @click="selectDay(today)">{{tx('回到今天','Back to Today','今日へ戻る','오늘로 이동')}}</button>
        <button v-if="view==='project' && project && !projectReward && project.status!=='archived'" class="button secondary" :disabled="store.saving" @click="openProjectReward()">🎁 {{tx('设完工奖励','Set Reward','達成ご褒美を設定','완료 보상 설정')}}</button>
        <button v-if="view==='project' && project" class="button secondary" :disabled="store.saving" @click="collabDialog=true">👥 {{tx('邀请协作','Collaborate','メンバー招待','협업 초대')}}</button>
        <button v-if="view==='project' && project" class="button secondary" @click="openProject(project)">{{tx('项目设置','Project Settings','プロジェクト設定','프로젝트 설정')}}</button>
        <button v-if="view!=='settings'" class="button create-task" :aria-label="tx('添加任务','Add Task','タスクを追加','할 일 추가')" :disabled="store.saving || (view==='project' && !project) || !!projectIssue" @click="openTask()">
          <UiIcon name="plus"/><span>{{tx('添加任务','Add Task','タスクを追加','할 일 추가')}}</span>
        </button>
        <RouterLink v-if="view==='today' && yesterdayEcho" to="/review" class="coast-echo-pill" :title="`${tx('昨日回响','Yesterday’s Echo','昨日の響き','어제의 울림')}：${yesterdayEcho}`">
          <span>✦ {{tx('昨日回响','Yesterday’s Echo','昨日の響き','어제의 울림')}}：{{yesterdayEcho}}</span>
        </RouterLink>
      </div>
    </header>
  <template v-if="view==='settings'">
    <nav class="mobile-shortcuts" :aria-label="tx('更多功能','More sections','メニュー','더보기')">
      <RouterLink to="/all"><UiIcon name="list"/>{{tx('全部任务','All Tasks','すべてのタスク','전체 할 일')}}</RouterLink>
      <RouterLink to="/inbox"><UiIcon name="inbox"/>{{tx('待安排','Inbox','未定','대기함')}} {{inboxCount || ''}}</RouterLink>
      <RouterLink to="/projects"><UiIcon name="projects"/>{{tx('我的项目','Projects','プロジェクト','프로젝트')}}</RouterLink>
      <RouterLink to="/habits"><UiIcon name="done"/>{{tx('打卡','Habits','習慣','습관')}}</RouterLink>
      <RouterLink to="/teams"><UiIcon name="team"/>{{tx('小队','Squads','小隊','소대')}}</RouterLink>
      <RouterLink to="/review"><UiIcon name="review"/>{{tx('每日回顾','Review','振り返り','일일 회고')}}</RouterLink>
    </nav>
    <section class="surface settings-panel">
      <h2>{{tx('语言与日历偏好','Language & Calendar','表示言語とカレンダー','언어 및 달력 설정')}}</h2>
      <p class="muted mt-3">{{tx('切换界面显示语言（中 / EN / 日本語 / 한국어），支持四语自然口令快记。','Switch interface language immediately. Quick-capture supports Chinese, English, Japanese, and Korean date shorthand.','表示言語を即座に切り替えます。4言語の日付ショートカット入力に対応しています。','인터페이스 언어를 즉시 전환합니다. 한·영·일·중 4개 국어 날짜 단축 입력을 모두 지원합니다.')}}</p>
      <div class="mt-4">
        <LanguageSwitcher mode="pills" show-auto />
      </div>
      <label class="flex items-center gap-3 mt-5">
        <input type="checkbox" :checked="showLunar" @change="setLunarPref(($event.target as HTMLInputElement).checked)">
        {{tx('在今天页与月历中显示中国农历与传统节气','Show Chinese Lunar Calendar & traditional festivals','旧暦（中国農暦）と伝統行事をカレンダーに表示する','오늘 화면과 달력에 음력 및 전통 명절 표시')}}
      </label>
    </section>
    <AccountPanel/>
    <section class="surface settings-panel"><h2>{{tx('外观与动画','Appearance & Motion','外観とアニメーション','테마 및 애니메이션')}}</h2>
      <div class="switch-row scene-options" role="group" :aria-label="tx('主题风格','Visual Style','テーマスタイル','테마 스타일')">
        <button type="button" :aria-pressed="scene==='coast'" @click="chooseScene('coast')">{{tx('海风来信','Coastal Breeze','海辺の手帳','해변의 편지')}}</button>
        <button type="button" :aria-pressed="scene==='sketch'" @click="chooseScene('sketch')">{{tx('手绘手帐','Paper & Pencil','紙と鉛筆','손그림 노트')}}</button>
      </div>
      <p v-if="previewing" class="muted mt-3">{{tx('正在预览，点击上方风格即可设为默认。','Previewing — click a style above to save as default.','プレビュー中です。クリックすると保存されます。','미리보기 중입니다. 위 스타일을 클릭하면 기본값으로 저장됩니다.')}}</p>
      <div class="switch-row" role="group" :aria-label="tx('外观','Color Mode','カラーモード','색상 모드')">
        <button v-for="option in modeOptions" :key="option.value" :aria-pressed="mode===option.value" @click="choose(option.value)">{{option.label}}</button>
      </div>
      <p v-if="temporary" class="muted">{{tx('浏览器存储不可用，主题仅对本次打开有效。','Browser storage unavailable; theme applies to this session only.','ブラウザ保存が利用できないため、今回のセッションのみ有効です。','브라우저 저장소를 사용할 수 없어 이번 세션에만 적용됩니다.')}}</p>
      <label class="flex items-center gap-3 mt-5"><input type="checkbox" :checked="store.state.settings.reduceMotion" :disabled="store.saving" @change="toggleMotion">{{tx('减少非必要动画','Reduce non-essential motion','視差・アニメーションを減らす','불필요한 애니메이션 줄이기')}}</label><p class="muted mt-3">{{tx('同时遵循浏览器的减少动态效果设置。','Also respects your OS prefers-reduced-motion setting.','OSの「視差効果を減らす」設定も自動的に尊重されます。','운영체제의 동작 줄이기 설정도 함께 따릅니다.')}}</p></section>
    <section class="surface settings-panel"><h2>{{tx('每日娱乐预算','Daily Leisure Budget','1日の娯楽時間目安','일일 여가 시간 예산')}}</h2><p class="muted mt-3">{{tx('工作、学习、生活和娱乐都可以安排。这里的预算只用于提醒，不会监控或阻止游戏。','Plan work, study, life, and leisure guilt-free. This budget only gives gentle reminders and never monitors apps or blocks games.','仕事・学習・暮らし・娯楽をバランスよく。アプリ監視や強制ブロックは行わず、優しい目安としてお知らせします。','업무·학습·일상·여가를 균형 있게 계획하세요. 화면이나 게임을 절대 감시하거나 차단하지 않고 부드럽게 알려줍니다.')}}</p><div ref="entertainmentInput" class="settings-number-row"><label for="entertainment-minutes" class="sr-only">{{tx('每日娱乐预算（分钟）','Daily leisure budget (minutes)','娯楽時間目安（分）','일일 여가 예산(분)')}}</label><InputNumber v-model="entertainmentBudget" :min="0" :max="720" :decimal-places="0" :disabled="store.saving" theme="column"/><span>{{tx('分钟 / 天','min / day','分 / 日','분 / 일')}}</span><Button variant="outline" :disabled="store.saving" :loading="store.saving" @click="saveEntertainmentBudget">{{tx('保存预算','Save Budget','目安を保存','예산 저장')}}</Button></div><p class="muted mt-3">{{tx('0 表示不预留娱乐时间，仍可主动确认继续计时。','0 reserves 0 minutes; you can still confirm to continue timing anytime.','0に設定しても、確認のうえ計測を続けることができます。','0으로 설정해도 필요할 때 직접 확인 후 타이머를 이어갈 수 있습니다.')}}</p></section>
    <section class="surface settings-panel"><h2>{{tx('工作区数据','Workspace Data','ワークスペースデータ','워크스페이스 데이터')}}</h2><p class="muted mt-4">{{tx(`目前有 ${store.state.projects.length} 个项目、${store.state.tasks.length} 件任务。未登录保存在本机，登录后自动保存到当前账号的云端工作区。`,`Currently holding ${store.state.projects.length} projects and ${store.state.tasks.length} tasks. Saved locally when signed out, and synced to cloud when signed in.`,`現在 ${store.state.projects.length} 件のプロジェクトと ${store.state.tasks.length} 件のタスクがあります。未ログイン時は端末保存、ログイン時はクラウド同期されます。`,`현재 프로젝트 ${store.state.projects.length}개, 할 일 ${store.state.tasks.length}개가 있습니다. 비로그인 시 기기에 저장되며 로그인 시 클라우드와 동기화됩니다.`)}}</p><p class="preview-note mt-4">{{tx('可在上方账号区域自由导出或导入 JSON 备份。','Export or import standard JSON backups anytime in the Account card above.','上のアカウント欄からいつでもJSONバックアップを出力・復元できます。','위 계정 영역에서 언제든 JSON 백업 파일을 내보내거나 가져올 수 있습니다.')}}</p></section>
    <section class="surface settings-panel"><h2>{{tx('项目与归档','Projects & Archive','プロジェクト管理','프로젝트 및 보관함')}}</h2><div class="mt-4 space-y-2"><div v-for="p in store.state.projects" :key="p.id" class="flex justify-between gap-4 items-center"><RouterLink :to="`/projects/${p.id}`" class="text-button">{{p.title}}</RouterLink><button class="button secondary" @click="openProject(p)">{{projectStatusMap[p.status]}} · {{tx('管理','Manage','管理','관리')}}</button></div><p v-if="!store.state.projects.length" class="muted">{{tx('还没有项目。不需要建项目，也能直接记录任务。','No projects yet. You can jot down tasks directly without creating a project.','プロジェクトはまだありません。プロジェクトなしでもタスクを記録できます。','아직 프로젝트가 없습니다. 프로젝트 없이도 바로 할 일을 기록할 수 있습니다.')}}</p></div><button class="button mt-5" @click="openProject()">＋ {{tx('新建项目','New Project','新規プロジェクト','새 프로젝트')}}</button></section>
  </template>
  <template v-else>
    <section v-if="view==='project' && project && projectHealth" class="project-journal project-overview-strip" :style="{'--proj-accent':projectAccent}" :aria-label="tx('项目概况', 'Project overview', 'プロジェクト概要', '프로젝트 요약')">
      <div class="proj-ov-top">
        <span class="project-status-mark">{{projectStatusMap[project.status]}}</span>
        <span>{{tx(`${projectHealth.done} / ${projectHealth.total} 件完成`, `${projectHealth.done} / ${projectHealth.total} done`, `${projectHealth.done} / ${projectHealth.total} 完了`, `${projectHealth.done} / ${projectHealth.total} 완료`)}}</span>
        <span v-if="projectHealth.stagesTotal" class="muted">{{tx(`${projectHealth.stagesDone}/${projectHealth.stagesTotal} 阶段`, `${projectHealth.stagesDone}/${projectHealth.stagesTotal} stages`, `${projectHealth.stagesDone}/${projectHealth.stagesTotal} 段階`, `${projectHealth.stagesDone}/${projectHealth.stagesTotal} 단계`)}}</span>
        <span v-if="projectHealth.focusMinutes" class="muted">{{tx(`专注 ${projectHealth.focusMinutes} 分钟`, `${projectHealth.focusMinutes}m focus`, `集中 ${projectHealth.focusMinutes}分`, `집중 ${projectHealth.focusMinutes}분`)}}</span>
        <span v-if="projectHealth.overdue" class="proj-ov-warn">{{tx(`${projectHealth.overdue} 逾期`, `${projectHealth.overdue} overdue`, `${projectHealth.overdue} 超過`, `${projectHealth.overdue} 지연`)}}</span>
        <span v-else-if="projectHealth.dueThisWeek" class="muted">{{tx(`本周到期 ${projectHealth.dueThisWeek}`, `${projectHealth.dueThisWeek} due this week`, `今週期限 ${projectHealth.dueThisWeek}`, `이번 주 마감 ${projectHealth.dueThisWeek}`)}}</span>
        <span v-if="project.startOn || project.dueOn" class="muted">{{project.startOn ?? tx('未定', 'TBD', '未定', '미정')}} → {{project.dueOn ?? tx('未定', 'TBD', '未定', '미정')}}</span>
        <span v-if="projectHealth.daysRemaining!==null && project.status!=='completed' && project.status!=='archived'" :class="projectHealth.daysRemaining<0?'proj-ov-warn':'muted'">
          {{projectHealth.daysRemaining<0?tx(`已逾期 ${Math.abs(projectHealth.daysRemaining)} 天`, `${Math.abs(projectHealth.daysRemaining)}d overdue`, `${Math.abs(projectHealth.daysRemaining)}日超過`, `${Math.abs(projectHealth.daysRemaining)}일 지남`):projectHealth.daysRemaining===0?tx('今天截止', 'Due today', '今日期限', '오늘 마감'):tx(`剩 ${projectHealth.daysRemaining} 天`, `${projectHealth.daysRemaining}d left`, `残り${projectHealth.daysRemaining}日`, `${projectHealth.daysRemaining}일 남음`)}}
        </span>
        <button type="button" class="text-button proj-card-export" @click="exportProjectEchoCard">{{tx('生成纪念卡 PNG', 'Export Echo Card PNG', '記念カードPNGを保存', '기념 카드 PNG 저장')}}</button>
      </div>
      <progress :max="projectHealth.total || 1" :value="projectHealth.done" :aria-label="tx('项目任务完成进度', 'Project completion progress', 'プロジェクト進捗', '프로젝트 완료 진행률')"></progress>
    </section>
    <div v-if="view==='project' && project && projectReward" class="mb-4">
      <RewardBanner
        :reward="projectReward"
        :state="store.state"
        :saving="store.saving"
        editable
        @redeem="redeemingReward=$event"
        @edit="openProjectReward($event)"
      />
    </div>
    <section v-if="view==='today'" class="day-week" :aria-label="tx('本周日期', 'This week', '今週の日付', '이번 주 날짜')"
      @touchstart.passive="weekTouch=$event.touches.length===1?$event.touches[0]:undefined" @touchcancel="weekTouch=undefined" @touchend.passive="finishWeek">
      <button class="plain-icon week-step" :aria-label="tx('上一周', 'Previous week', '前の週', '이전 주')" @click="shiftWeek(-1)"><UiIcon name="left"/></button>
      <button v-for="day in weekdays" :key="day.date" type="button" class="date-button"
        :aria-label="day.date+(day.date===today?tx('，今天', ', Today', '（今日）', ', 오늘'):'')" :title="weekCounts[day.date] ? tx(`${weekCounts[day.date].pending} 件待完成，${weekCounts[day.date].done} 件已完成`, `${weekCounts[day.date].pending} pending, ${weekCounts[day.date].done} done`, `未完了 ${weekCounts[day.date].pending} 件・完了 ${weekCounts[day.date].done} 件`, `미완료 ${weekCounts[day.date].pending}개 · 완료 ${weekCounts[day.date].done}개`) : undefined"
        :aria-pressed="day.date===selectedOn" :aria-current="day.date===today?'date':undefined" :disabled="store.saving" @click="selectDay(day.date)">
        <span>{{day.label}}</span><strong>{{day.day}}</strong><i v-if="weekCounts[day.date]" :class="{'all-done':!weekCounts[day.date].pending}" aria-hidden="true"></i>
      </button>
      <button class="plain-icon week-step" :aria-label="tx('下一周', 'Next week', '次の週', '다음 주')" @click="shiftWeek(1)"><UiIcon name="right"/></button>
    </section>
    <div v-if="view==='today'" class="mobile-progress">
      <progress :max="tasks.length || 1" :value="complete" :aria-label="tx('任务完成进度', 'Task completion progress', 'タスク達成率', '할 일 완료 진행률')"></progress>
      <span>{{tx(`${complete} / ${tasks.length} 已完成`, `${complete} / ${tasks.length} done`, `${complete} / ${tasks.length} 完了`, `${complete} / ${tasks.length} 완료`)}}</span>
    </div>
    <TodayHabitsStrip
      v-if="view==='today' && isToday"
      :habits="store.state.habits ?? []"
      :hall-habits="hallStore.myItems"
      :day="today"
      :saving="store.saving || hallStore.busy"
      @checkin="checkInTodayHabit"
      @checkin-hall="checkInTodayHallHabit"
    />
    <TodayTeamTasksStrip
      v-if="view==='today' && isToday"
      :items="teamsStore.myTasks"
      :busy="teamsStore.busy"
      @toggle="toggleMyTeamTask"
    />
    <section v-if="view==='all'" class="overview-filters" aria-label="Filters">
      <div class="overview-summary-strip" role="group" aria-label="Task counts">
        <button type="button" class="overview-stat-chip" :class="{active:overviewStatus==='pending'}" :disabled="store.saving" @click="changeOverviewFilter('status','pending')"><i class="stat-dot is-pending" aria-hidden="true"></i>{{tx('待办','Pending','未完了','미완료')}} {{overviewPendingCount}}</button>
        <button v-if="overviewDoingCount" type="button" class="overview-stat-chip" :disabled="store.saving" @click="changeOverviewFilter('status','pending')"><i class="stat-dot is-doing" aria-hidden="true"></i>{{tx('进行中','In Progress','進行中','진행 중')}} {{overviewDoingCount}}</button>
        <RouterLink to="/inbox" class="overview-stat-chip"><i class="stat-dot is-inbox" aria-hidden="true"></i>{{tx('待安排','Inbox','未定','대기함')}} {{overview.inboxCount}}</RouterLink>
        <button type="button" class="overview-stat-chip" :class="{active:overviewStatus==='done'}" :disabled="store.saving" @click="changeOverviewFilter('status','done')"><i class="stat-dot is-done" aria-hidden="true"></i>{{tx('已完成','Completed','完了','완료')}} {{overviewDoneTasks.length}}</button>
      </div>
      <div class="overview-filter-fields">
        <SelectField :model-value="overviewRange" :label="tx('时间范围','Date Range','期間','기간')" :options="[{value:'all',label:tx('全部时间','All Dates','全期間','전체 기간')},{value:'three-days',label:tx('三日内','Next 3 Days','3日以内','3일 이내')},{value:'week',label:tx('本周','This Week','今週','이번 주')},{value:'month',label:tx('本月','This Month','今月','이번 달')}]" :disabled="store.saving" @update:model-value="changeOverviewFilter('range',$event)"/>
        <SelectField :model-value="overviewStatus" :label="tx('任务状态','Status','状態','상태')" :options="[{value:'pending',label:tx('未完成','Pending','未完了','미완료')},{value:'done',label:tx('已完成','Completed','完了','완료')},{value:'all',label:tx('全部状态','All','すべて','전체')}]" :disabled="store.saving" @update:model-value="changeOverviewFilter('status',$event)"/>
        <SelectField :model-value="overviewProject" :label="tx('所属项目','Project','プロジェクト','프로젝트')" :options="overviewProjectOptions" filterable :disabled="store.saving" @update:model-value="changeOverviewFilter('project',$event)"/>
      </div>
      <p class="overview-range-note muted">{{overviewRange==='all'?tx('包含所有安排日期、此前未完成和待安排事项。','Includes all scheduled dates, overdue items, and inbox tasks.','すべての予定日、期限切れ、未定ボックスのタスクを含みます。','모든 예정일, 지난 미완료 및 대기함 할 일을 포함합니다.'):`${overview.from} – ${overview.through}`}}</p>
      <div v-if="overviewRange!=='all' && (overview.overdueCount || overview.inboxCount)" class="overview-attention" role="status">
        <span>{{tx(`当前项目范围还有 ${overview.overdueCount} 件此前未完成、${overview.inboxCount} 件待安排事项，部分可能不在所选日期内。`,`${overview.overdueCount} earlier unfinished and ${overview.inboxCount} inbox tasks exist outside this date window.`,`選択期間外に未完了 ${overview.overdueCount} 件・未定 ${overview.inboxCount} 件があります。`,`선택 기간 외에 미완료 ${overview.overdueCount}개, 대기함 ${overview.inboxCount}개가 더 있습니다.`)}}</span>
        <button type="button" class="text-button" :disabled="store.saving" @click="showAllPending">{{tx('查看全部未完成','Show all pending','すべての未完了を表示','전체 미완료 보기')}}</button>
      </div>
    </section>
    <div class="list-controls">
      <div class="switch-row" role="group" aria-label="Task layout">
        <button v-for="option in layoutOptions" :key="option.value" :aria-pressed="option.value===activeLayout" :disabled="store.saving" @click="changeTaskLayout(option.value)">
          <UiIcon :name="option.value==='list'?'list':option.value==='month'?'calendar':option.value==='roadmap'?'next':option.value==='kanban'?'projects':'grid'"/>{{option.label}}
        </button>
      </div>
      <RouterLink v-if="view==='today'" :to="{path:'/future',query:{layout:'month',date:selectedOn}}" class="calendar-link">
        <UiIcon name="calendar"/>{{tx('查看月历','Monthly Calendar','月間カレンダー','월간 달력')}}
      </RouterLink>
      <span v-else-if="view!=='project' && !isMonth" class="muted">{{caption[view]}}</span>
    </div>
    <template v-if="isMonth">
      <MonthCalendar :tasks="store.state.tasks" :selected-on="selectedOn" :today="today" :disabled="store.saving" @select="selectCalendarDay"/>
      <section class="month-selected-tasks" aria-label="Selected day tasks">
        <div class="section-heading"><h2>{{tx(`${selectedOn} 的安排`,`Schedule for ${selectedOn}`,`${selectedOn} の予定`,`${selectedOn} 일정`)}}</h2><span class="muted">{{tx(`已完成 ${complete} / ${tasks.length}`,`${complete} / ${tasks.length} done`,`${complete} / ${tasks.length} 完了`,`${complete} / ${tasks.length} 완료`)}}</span></div>
        <div class="surface task-surface"><TaskList v-if="tasks.length" :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/><div v-else class="empty-state"><h3>{{tx('这天还没有任务','No tasks scheduled on this day','この日の予定はまだありません','이 날은 예정된 할 일이 없습니다')}}</h3><p>{{tx(`添加任务后，会安排到 ${selectedOn}。`,`New tasks will be scheduled for ${selectedOn}.`,`追加したタスクは ${selectedOn} に設定されます。`,`새 할 일을 추가하면 ${selectedOn}에 배정됩니다.`)}}</p></div></div>
        <Button class="mt-4" theme="primary" :disabled="store.saving" @click="openTask()">＋ {{tx('添加到当天','Add to This Day','この日に追加','이 날짜에 추가')}}</Button>
      </section>
    </template>
    <div v-else class="workspace-columns task-workspace">
      <section class="tasks-column">
        <div v-if="projectIssue" class="form-error mb-4" role="status"><p>{{tx('这个项目已完成。要继续添加任务，请先在项目设置中将状态改为“进行中”。','This project is marked completed. Reopen it in Project Settings to add more tasks.','このプロジェクトは完了済みです。タスクを追加するには設定から「進行中」に戻してください。','완료된 프로젝트입니다. 새 할 일을 추가하려면 프로젝트 설정에서 진행 중으로 변경해 주세요.')}}</p><button type="button" class="text-button mt-2" :disabled="store.saving" @click="openProject(project)">{{tx('项目设置 · 恢复项目','Project Settings · Reopen','プロジェクト設定を開く','프로젝트 설정 · 다시 열기')}}</button></div>
        <form class="quick-capture-components fast-entry" novalidate @submit.prevent="quickAdd" @focusin="quickFocused=true" @focusout="quickFocused=false">
          <svg class="entry-pencil" viewBox="0 0 26 26" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true">
            <path d="m3 22 2-7L17 3q2-2 5 1t0 5L10 21Z" fill="var(--marker)"/>
            <path d="m5 15 5 6m5-16 5 6M4 20l2 2M9 16l8-8M12 23q6-2 11-1"/>
          </svg><label class="quick-capture-field"><span class="sr-only">{{tx('快速记下一个想法','Quickly jot a task','タスクを素早く追加','빠르게 할 일 적기')}}</span><Input v-model="quickTitle" :placeholder="view==='today'?(isToday?tx('快速添加任务（支持输入“明天 …”或末尾加 !）','Quick add task (try “tomorrow …” or end with !)','タスクを追加（「明日 …」や末尾の ! に対応）','빠른 할 일 추가 (“내일 …” 또는 끝에 ! 입력 지원)'):tx(`${dayLabel}要做什么？`,`What’s planned for ${dayLabel}?`,`${dayLabel} の予定を追加…`,`${dayLabel}에 무엇을 할까요?`)):tx('记一件事，稍后安排（支持输入“今天 / 明天 …”直接排期）','Jot a task for Inbox (or type “today / tomorrow …” to schedule)','思いついたことをメモ（「今日 / 明日 …」で日付指定も可）','할 일을 적어 두세요 (“오늘 / 내일 …”로 바로 배정 가능)')" :maxlength="200" :disabled="store.saving || !!projectIssue" :status="quickError?'error':'default'" clearable size="large" autocomplete="off" @change="quickError=''" @enter="quickEnter"/></label>
          <button type="submit" class="enter-task" :aria-label="effectiveQuickDay===today?tx('加入今天','Add to Today','今日に追加','오늘에 추가'):effectiveQuickDay?tx('加入所选日期','Add to selected date','指定日に追加','선택 날짜에 추가'):tx('收进待安排','Save to Inbox','未定ボックスに追加','대기함에 저장')" :disabled="store.saving || !!projectIssue || !quickTitle.trim()">
            <UiIcon name="enter"/>
          </button>
        </form>
        <div class="collapse-panel quick-pills-collapse" :class="{'is-open':showQuickPills}" :aria-hidden="!showQuickPills" @mousedown.prevent>
          <div class="collapse-panel-inner">
            <div class="quick-pills-strip" role="toolbar" aria-label="Quick attributes">
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===today && (quickDayOverride===today || parsedQuick.detectedDay===today)}" :disabled="store.saving" @click="quickDayOverride=quickDayOverride===today?null:today">☀ {{tx('今天','Today','今日','오늘')}}</button>
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===tomorrow}" :disabled="store.saving" @click="quickDayOverride=effectiveQuickDay===tomorrow?'__inbox__':tomorrow">📅 {{tx('明天','Tomorrow','明日','내일')}}</button>
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===null && quickDayOverride==='__inbox__'}" :disabled="store.saving" @click="quickDayOverride=quickDayOverride==='__inbox__'?null:'__inbox__'">📥 {{tx('待安排','Inbox','未定','대기함')}}</button>
              <span v-if="parsedQuick.detectedDayToken && quickDayOverride===null" class="quick-detected-chip">
                {{tx('已识别','Detected','認識','인식됨')}}: {{parsedQuick.detectedDayToken}}
                <button type="button" aria-label="Clear date shorthand" @click="quickIgnoreDateShorthand=true">×</button>
              </span>
              <button type="button" class="quick-pill is-star" :class="{active:effectiveQuickImportant}" :disabled="store.saving" @click="parsedQuick.detectedImportant && !quickImportant ? (quickIgnoreImportantShorthand=true) : (quickImportant=!quickImportant)">★ {{tx('重要','Priority','重要','중요')}}</button>
              <select v-if="view!=='project' && selectableQuickProjects.length" v-model="quickProjectOverride" class="quick-project-select" :aria-label="tx('归属项目','Project','プロジェクト','프로젝트')" :disabled="store.saving">
                <option value="">📁 {{tx('个人待办','Personal','個人タスク','개인 할 일')}}</option>
                <option v-for="p in selectableQuickProjects" :key="p.id" :value="p.id">{{p.title}}</option>
              </select>
            </div>
          </div>
        </div>
        <p v-if="quickError" class="form-error mt-2" role="alert">{{quickError}}</p>
        <div v-if="view!=='today' || isQuadrants" class="section-heading"><h2>{{view==='all'?tx('筛选结果','Filtered Tasks','絞り込み結果','필터 결과'):view==='project'?tx('项目任务','Project Tasks','プロジェクトのタスク','프로젝트 할 일'):view==='today'?(isToday?tx('今日待办','Today’s Tasks','今日のタスク','오늘 할 일'):tx('当天待办','Scheduled Tasks','この日のタスク','예정된 할 일')):view==='future'?tx('未来安排','Upcoming','今後の予定','다가오는 일정'):view==='inbox'?tx('待安排的事','Inbox Tasks','未定のタスク','대기 중인 할 일'):tx('完成记录','Completed Tasks','完了記録','완료 기록')}}</h2><span class="muted text-sm">{{view==='today'?tx(`已完成 ${complete} / ${tasks.length}`,`${complete} / ${tasks.length} done`,`${complete} / ${tasks.length} 完了`,`${complete} / ${tasks.length} 완료`):tx(`${tasks.length} 件事`,`${tasks.length} tasks`,`${tasks.length} 件`,`${tasks.length}개`)}}</span></div>
        <p v-if="isQuadrants && view==='today' && isToday && overdue.length" class="quadrant-scope-note muted">{{tx(`四象限同时包含 ${overdue.length} 件此前未完成事项，安排日期保持不变。`,`Matrix also includes ${overdue.length} earlier unfinished tasks.`, `4象限にはこれまでの未完了タスク ${overdue.length} 件も含まれます。`,`4사분면에 이전 미완료 항목 ${overdue.length}개가 함께 표시됩니다.`)}}</p>
        <TaskQuadrants v-if="isQuadrants" :tasks="quadrantTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @move="moveToQuadrant" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
        <ProjectKanban v-else-if="isKanban && project" :project-id="project.id" :state="store.state" :today="today" :saving="store.saving" @move-status="moveProjectTaskStatus" @edit="openTask" @quick-add="()=>openTask()"/>
        <ProjectRoadmap v-else-if="isRoadmap && project" :project="project" :state="store.state" :today="today" :saving="store.saving" :disabled="!!projectIssue" @toggle="toggle" @edit="openTask" @add-stage="addProjectStage" @add-step="addStageStep"/>
        <div v-else-if="view==='today'" :key="selectedOn" class="day-plan">
          <div v-if="!tasks.length" class="plan-empty">
            <PaperLetter v-if="scene==='coast'"/>
            <QuietLandscape v-else/>
            <h2>{{isToday?tx('今天还没有安排','Nothing scheduled for today yet','今日の予定はまだありません','오늘 예정된 할 일이 없습니다'):tx('这天还没有安排','Nothing scheduled on this day','この日の予定はまだありません','이 날은 예정된 할 일이 없습니다')}}</h2>
            <p v-if="!todaySuggestions.length">{{tx('记下一件想做的事，或从','Jot down a task above, or pick from ','上の入力欄から追加するか、','위 입력창에 적어 보거나 ')}}<RouterLink to="/inbox" class="text-button">{{tx('待安排','Inbox','未定ボックス','대기함')}}</RouterLink>{{tx('中挑选。','.',' から選べます。','에서 골라 보세요.')}}</p>
            <template v-else>
              <p>{{isToday?tx('可以直接挑一件加入今天，或在上方快速记下新事。','Pick an item below for Today, or jot something new above.','下から選んで今日に追加するか、上から新しい予定を書き留めましょう。','아래에서 골라 오늘에 추가하거나 위에서 새 할 일을 적어 보세요.'):tx('可以直接挑一件加入当天，或在上方快速记下新事。','Pick an item for this day, or jot something new above.','この日に追加するタスクを選べます。','이 날짜에 추가할 항목을 골라 보세요.')}}</p>
              <ul class="today-suggestions" aria-label="Suggested tasks">
                <li v-for="item in todaySuggestions" :key="item.id">
                  <div class="today-suggestion-copy">
                    <strong>{{item.title}}</strong>
                    <small v-if="item.projectId && store.state.projects.find(p=>p.id===item.projectId)">{{store.state.projects.find(p=>p.id===item.projectId)?.title}}</small>
                  </div>
                  <button type="button" class="button secondary today-pick-btn" :disabled="store.saving" @click="scheduleToSelectedDay(item)">{{isToday?tx('加入今天','Add to Today','今日に追加','오늘에 추가'):tx('加入当天','Schedule','この日に追加','이 날에 추가')}}</button>
                </li>
              </ul>
              <RouterLink to="/inbox" class="text-button mt-2">{{tx('查看全部待安排 →','View all in Inbox →','未定ボックスをすべて見る →','대기함 전체 보기 →')}}</RouterLink>
            </template>
          </div>
          <section v-for="group in dailyGroups" :key="group.id" :class="['day-group','day-'+group.id,{'is-open':!collapsedDaily[group.id]}]">
            <div class="group-header-bar">
              <button type="button" class="group-collapse-trigger" :aria-expanded="!collapsedDaily[group.id]" @click="toggleDailyGroup(group.id)">
                <UiIcon :name="group.id==='priority'?'star':group.id==='doing'?'play':group.id==='done'?'done':group.id==='overdue'?'clock':'list'"/><span>{{group.label}}</span><small>{{group.items.length}}</small><UiIcon name="down" class="collapse-chevron"/>
              </button>
              <div v-if="group.id==='overdue'" class="overdue-batch-actions">
                <button type="button" class="overdue-batch-btn is-primary" :disabled="store.saving" @click="rescheduleAllOverdue(group.items,false)">☀ {{isToday?tx('全部顺延到今天','Move all to Today','すべて今日へ順延','모두 오늘로 순연'):tx('全部移到当天','Move all here','すべてこの日へ','모두 이 날로 이동')}}</button>
                <button type="button" class="overdue-batch-btn" :disabled="store.saving" @click="rescheduleAllOverdue(group.items,true)">{{tx('放回待安排','Return to Inbox','未定に戻す','대기함으로 이동')}}</button>
              </div>
            </div>
            <div class="collapse-panel" :class="{'is-open':!collapsedDaily[group.id]}" :aria-hidden="!!collapsedDaily[group.id]">
              <div class="collapse-panel-inner">
                <TaskList daily :tasks="group.items" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow"
                  @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @priority="togglePriority" @child="task=>openTask(undefined,task)"/>
              </div>
            </div>
          </section>
        </div>
        <div v-else-if="view==='all' && overviewStatus==='pending'" class="all-overview-body">
          <div v-if="tasks.length" class="surface task-surface">
            <TaskList :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
          </div>
          <div v-else-if="overviewDoneTasks.length" class="surface all-cleared-card">
            <AnimatedSprout :size="84"/>
            <div class="all-cleared-copy">
              <h3>{{tx('手头待办已全部清空','All pending tasks cleared!','未完了のタスクはすべて片付きました','진행 중인 할 일을 모두 마쳤어요')}}</h3>
              <p class="muted">{{tx(`当前范围已累计完成 ${overviewDoneTasks.length} 件事。念念不忘，必有回响，可以记下新目标，或随时展开下方回看记录。`,`You’ve completed ${overviewDoneTasks.length} tasks here. Add a fresh goal or expand your completed footprint below.`,`これまでに ${overviewDoneTasks.length} 件を完了しました。新しい目標を追加するか、下から完了履歴を振り返れます。`,`현재 범위에서 총 ${overviewDoneTasks.length}개를 완료했습니다. 새 목표를 적거나 아래에서 완료 기록을 펼쳐 보세요.`)}}</p>
              <div class="all-cleared-actions">
                <button type="button" class="button" :disabled="store.saving" @click="openTask()"><UiIcon name="plus"/>{{tx('记一件新事','New Task','新しいタスク','새 할 일 추가')}}</button>
                <button type="button" class="button secondary" @click="allDoneExpanded=!allDoneExpanded">{{allDoneExpanded?tx('收起已完成','Hide Completed','完了を閉じる','완료 항목 접기'):tx(`查看已完成 (${overviewDoneTasks.length})`,`View Completed (${overviewDoneTasks.length})`,`完了を表示 (${overviewDoneTasks.length})`,`완료 항목 보기 (${overviewDoneTasks.length})`)}}</button>
                <RouterLink to="/projects" class="button secondary">{{tx('项目管理','Projects','プロジェクト','프로젝트 관리')}}</RouterLink>
              </div>
            </div>
          </div>
          <div v-else class="surface task-surface">
            <div class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>{{tx('这里还没有任务','No tasks here yet','まだタスクがありません','아직 등록된 할 일이 없습니다')}}</h3><p>{{tx('一件一件记下，逐件完成。','Write it down, finish one by one.','書き留めて、ひとつずつ。','하나씩 적고, 차근차근 완성하기.')}}</p><button class="button secondary mt-3" :disabled="store.saving" @click="openTask()">{{tx('添加任务','Add Task','タスクを追加','할 일 추가')}}</button></div>
          </div>
          <section v-if="overviewDoneTasks.length" class="day-group day-done all-done-group" :class="{'is-open':allDoneExpanded}">
            <button type="button" class="group-collapse-trigger all-done-trigger" :aria-expanded="allDoneExpanded" @click="allDoneExpanded=!allDoneExpanded">
              <UiIcon name="done"/><span>{{tx('已完成','Completed','完了済み','완료됨')}}</span><small>{{overviewDoneTasks.length}}</small><span class="collapse-hint">{{allDoneExpanded?tx('收起','Collapse','閉じる','접기'):tx('点击展开','Expand','クリックして展開','클릭하여 펼치기')}}</span><UiIcon name="down" class="collapse-chevron"/>
            </button>
            <div class="collapse-panel" :class="{'is-open':allDoneExpanded}" :aria-hidden="!allDoneExpanded">
              <div class="collapse-panel-inner">
                <TaskList :tasks="overviewDoneTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
              </div>
            </div>
          </section>
        </div>
        <div v-else-if="view==='project' && project" class="all-overview-body">
          <div v-if="projectPendingTasks.length" class="surface task-surface">
            <TaskList :tasks="projectPendingTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
          </div>
          <div v-else-if="projectDoneTasks.length" class="surface all-cleared-card">
            <AnimatedSprout :size="82"/>
            <div class="all-cleared-copy">
              <h3>{{project.status==='completed'?tx('这个项目已圆满结项','Project completed!','このプロジェクトは完了しました','이 프로젝트는 성공적으로 마무리되었습니다'):tx('本项目任务已全部完成','All tasks in this project are done!','プロジェクト内のタスクがすべて完了しました','프로젝트의 모든 할 일을 완료했습니다')}}</h3>
              <p class="muted">{{tx(`共完成 ${projectDoneTasks.length} 件事。`,`Completed ${projectDoneTasks.length} tasks in total.`,`合計 ${projectDoneTasks.length} 件のタスクを完了しました。`,`총 ${projectDoneTasks.length}개의 할 일을 마쳤습니다.`)}}</p>
              <div class="all-cleared-actions">
                <button v-if="project.status!=='completed' && project.status!=='archived'" type="button" class="button" :disabled="store.saving" @click="markProjectCompleted">{{tx('标记项目结项','Mark Project Completed','プロジェクトを完了にする','프로젝트 완료로 표시')}}</button>
                <button type="button" class="button secondary" @click="projectDoneExpanded=!projectDoneExpanded">{{projectDoneExpanded?tx('收起已完成','Hide Completed','完了を閉じる','완료 항목 접기'):tx(`查看已完成 (${projectDoneTasks.length})`,`View Completed (${projectDoneTasks.length})`,`完了を表示 (${projectDoneTasks.length})`,`완료 항목 보기 (${projectDoneTasks.length})`)}}</button>
                <button v-if="project.status!=='completed'" type="button" class="button secondary" :disabled="store.saving || !!projectIssue" @click="openTask()"><UiIcon name="plus"/>{{tx('添加新任务','Add New Task','新しいタスク','새 할 일 추가')}}</button>
              </div>
            </div>
          </div>
          <div v-else class="surface task-surface">
            <div class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>{{tx('这里还没有任务','No tasks here yet','まだタスクがありません','아직 등록된 할 일이 없습니다')}}</h3><p>{{tx('一件一件记下，逐件完成。','Write it down, finish one by one.','書き留めて、ひとつずつ。','하나씩 적고, 차근차근 완성하기.')}}</p><button class="button secondary mt-3" :disabled="store.saving || !!projectIssue" @click="openTask()">{{tx('添加任务','Add Task','タスクを追加','할 일 추가')}}</button></div>
          </div>
          <section v-if="projectDoneTasks.length" class="day-group day-done all-done-group" :class="{'is-open':projectDoneExpanded}">
            <button type="button" class="group-collapse-trigger all-done-trigger" :aria-expanded="projectDoneExpanded" @click="projectDoneExpanded=!projectDoneExpanded">
              <UiIcon name="done"/><span>{{tx('已完成','Completed','完了済み','완료됨')}}</span><small>{{projectDoneTasks.length}}</small><span class="collapse-hint">{{projectDoneExpanded?tx('收起','Collapse','閉じる','접기'):tx('点击展开','Expand','クリックして展開','클릭하여 펼치기')}}</span><UiIcon name="down" class="collapse-chevron"/>
            </button>
            <div class="collapse-panel" :class="{'is-open':projectDoneExpanded}" :aria-hidden="!projectDoneExpanded">
              <div class="collapse-panel-inner">
                <TaskList :tasks="projectDoneTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
              </div>
            </div>
          </section>
        </div>
        <div v-else class="surface task-surface"><TaskList v-if="tasks.length" :inbox="view==='inbox'" :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/><div v-else class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>{{view==='done'?tx('这里还没有完成记录','No completed tasks yet','まだ完了記録がありません','아직 완료된 기록이 없습니다'):tx('这里还没有任务','No tasks here yet','まだタスクがありません','아직 등록된 할 일이 없습니다')}}</h3><p>{{tx('一件一件记下，逐件完成。','Write it down, finish one by one.','書き留めて、ひとつずつ。','하나씩 적고, 차근차근 완성하기.')}}</p><button v-if="view!=='done'" class="button secondary mt-3" :disabled="store.saving || !!projectIssue || (view==='project'&&!project)" @click="openTask()">{{tx('添加任务','Add Task','タスクを追加','할 일 추가')}}</button></div></div>
        <section v-if="view==='project' && project" class="surface project-notes-panel" aria-label="Project notes">
          <div class="project-notes-head">
            <h3>{{tx('项目备忘 & 结项复盘','Project Notes & Retrospective','プロジェクトメモ・振り返り','프로젝트 메모 & 회고')}}</h3>
            <button type="button" class="button secondary" :disabled="store.saving || projectNotesDraft===(project.notes ?? '')" @click="saveProjectNotes">{{tx('保存备忘','Save Notes','メモを保存','메모 저장')}}</button>
          </div>
          <textarea v-model="projectNotesDraft" rows="3" maxlength="10000" :placeholder="tx('记录项目背景、阶段总结、参考资料或结项心得…','Jot down project context, links, milestone notes, or retrospective takeaways…','背景や参考リンク、フェーズのまとめ、完了後の振り返りを記録…','프로젝트 배경, 참고 링크, 단계별 정리나 회고를 적어 두세요…')" :disabled="store.saving"></textarea>
        </section>
        <div v-if="view!=='today'" class="below-list"><span>{{tx('快速记录的任务默认进入待安排。','Quick-added tasks land in Inbox unless a date is specified.','日付を指定しないメモは未定ボックスに入ります。','날짜를 지정하지 않은 빠른 메모는 대기함으로 들어갑니다.')}}</span><button class="text-button" @click="openProject()">＋ {{tx('新建项目','New Project','新規プロジェクト','새 프로젝트')}}</button></div>
      </section>
    </div>
  </template>
  </section>
  <DailyOverview v-if="view==='today' && !isQuadrants" :day="selectedOn" :today="today" :total="tasks.length" :complete="complete"
    :inbox-count="inboxCount" :projects="activeProjects" :tasks="store.state.tasks" :saving="store.saving"
    @select="selectDay" @new-project="openProject()"/>
  </div>
  <BottomHorizonScene v-if="view!=='today' && view!=='settings'" :scene="viewScene" :position="viewScenePosition" :height="225"/>
  </div>
  <TaskForm v-if="taskForm" :task="editedTask" :parent="parentTask" :project-id="project?.id" :scheduled-on="view==='today'||isMonth?selectedOn:undefined" :projects="store.state.projects" @close="taskForm=false" @saved="taskForm=false"/>
  <ProjectPanel v-if="projectForm" :project="editedProject" @close="projectForm=false" @saved="projectSaved"/>
  <InviteCollaborateDialog v-if="collabDialog && project" :project="project" @close="collabDialog=false"/>
  <RewardDialog v-if="rewardForm && project" :reward="editedReward" default-target-kind="project" :default-target-id="project.id" @close="rewardForm=false" @saved="rewardForm=false"/>
  <RedeemRewardDialog v-if="redeemingReward" :reward="redeemingReward" @close="redeemingReward=null" @redeemed="redeemingReward=null"/>
</template>
<style scoped>
.project-overview-strip{display:grid;gap:8px;border-left:4px solid var(--proj-accent,var(--accent));padding-left:14px}
.proj-ov-top{display:flex;flex-wrap:wrap;align-items:center;gap:10px;font-size:13px}
.proj-ov-warn{color:#c06a4b;font-weight:600}
.proj-card-export{margin-left:auto;font-size:12.5px}
.project-notes-panel{margin-top:16px;padding:15px 16px;display:grid;gap:9px}
.project-notes-head{display:flex;justify-content:space-between;align-items:center;gap:10px}
.project-notes-head h3{margin:0;font-size:14.5px;font-weight:700}
.project-notes-panel textarea{width:100%;padding:9px 11px;border-radius:10px;border:1px solid var(--line);background:var(--page);color:var(--ink);font:inherit;font-size:13.5px;resize:vertical}
.overview-summary-strip{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:10px}
.overview-stat-chip{display:inline-flex;align-items:center;gap:6px;padding:4px 11px;border-radius:999px;border:1px solid var(--line);background:var(--page);color:var(--ink);font-size:12.5px;font-weight:500;cursor:pointer;text-decoration:none;transition:background .15s,border-color .15s}
.overview-stat-chip.active{background:var(--accent-soft,color-mix(in srgb,var(--accent) 14%,transparent));border-color:var(--accent);font-weight:600}
.stat-dot{width:7px;height:7px;border-radius:50%;display:inline-block}
.stat-dot.is-pending{background:var(--accent)}
.stat-dot.is-doing{background:#5d8768}
.stat-dot.is-inbox{background:#c68a38}
.stat-dot.is-done{background:var(--muted)}
.all-overview-body{display:grid;gap:14px}
.all-cleared-card{display:flex;flex-wrap:wrap;align-items:center;gap:18px;padding:22px 24px}
.all-cleared-copy{flex:1 1 280px;display:grid;gap:6px}
.all-cleared-copy h3{margin:0;font-size:18px;font-weight:700}
.all-cleared-copy p{margin:0;font-size:13.5px;line-height:1.55}
.all-cleared-actions{display:flex;flex-wrap:wrap;gap:8px;margin-top:8px}
.all-done-group{margin-top:2px}
.group-collapse-trigger{width:100%;display:flex;align-items:center;gap:8px;min-height:38px;padding:6px 0 9px;border:none;background:none;color:inherit;cursor:pointer;text-align:left}
.group-collapse-trigger span{font:700 18px/1.35 var(--font-journal)}
.group-collapse-trigger small{color:var(--muted);font-size:12px;font-variant-numeric:tabular-nums}
.group-collapse-trigger .ui-icon{width:17px;height:17px;color:var(--accent);flex:none}
.group-collapse-trigger .collapse-chevron{width:15px;color:var(--faint,var(--muted));transform:rotate(-90deg);transition:transform .22s cubic-bezier(.22,1,.36,1)}
.day-group.is-open .group-collapse-trigger .collapse-chevron{transform:rotate(0deg)}
.day-priority .group-collapse-trigger .ui-icon:first-child{stroke:var(--warm);fill:var(--butter)}
.day-priority .group-collapse-trigger span{background:linear-gradient(transparent 62%,var(--butter) 62% 94%,transparent 94%)}
.day-doing .group-collapse-trigger span{background:linear-gradient(transparent 62%,color-mix(in srgb,var(--accent) 22%,transparent) 62% 94%,transparent 94%)}
.day-overdue .group-collapse-trigger span,.day-overdue .group-collapse-trigger .ui-icon:first-child{color:var(--warning,#97573d)}
.day-done .group-collapse-trigger span{color:var(--muted)}
.all-done-trigger{padding:10px 14px;border-radius:12px;border:1px solid var(--line);background:var(--surface)}
.all-done-trigger span{font-family:var(--font-sans);font-size:14px;font-weight:600}
.all-done-trigger .collapse-hint{margin-left:auto;font-family:var(--font-sans);font-size:12px;font-weight:400;color:var(--muted)}
.collapse-panel{display:grid;grid-template-rows:0fr;opacity:0;transform:translateY(-6px);transition:grid-template-rows .24s cubic-bezier(.22,1,.36,1),opacity .2s ease,transform .24s cubic-bezier(.22,1,.36,1)}
.collapse-panel.is-open{grid-template-rows:1fr;opacity:1;transform:translateY(0)}
.collapse-panel-inner{overflow:hidden}
.all-done-group .collapse-panel.is-open .collapse-panel-inner{padding-top:8px}
@media (prefers-reduced-motion: reduce){
  .group-collapse-trigger .collapse-chevron,.collapse-panel{transition:none}
}
.coast-echo-pill{display:inline-flex;align-items:center;max-width:340px;padding:6px 12px;border-radius:999px;background:rgba(18,38,60,.45);border:1px solid rgba(255,255,255,.32);color:#fff;font-size:12.5px;text-decoration:none;backdrop-filter:blur(6px)}
.coast-echo-pill span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.coast-echo-pill:hover{background:rgba(18,38,60,.62)}
.today-suggestions{list-style:none;margin:12px auto 4px;padding:0;width:min(100%,460px);border:1px solid var(--line);border-radius:12px;background:var(--page);text-align:left}
.today-suggestions li{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:9px 12px;border-bottom:1px dashed var(--line)}
.today-suggestions li:last-child{border-bottom:none}
.today-suggestion-copy{min-width:0;display:grid;gap:2px}
.today-suggestion-copy strong{font-size:13.5px;font-weight:500;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.today-suggestion-copy small{font-size:11.5px;color:var(--muted)}
.today-pick-btn{flex:none;min-height:28px;padding:3px 10px;font-size:12px}
.quick-pills-strip{display:flex;flex-wrap:wrap;align-items:center;gap:7px;padding:8px 4px 2px}
.quick-pill{display:inline-flex;align-items:center;gap:4px;padding:3px 10px;border-radius:999px;border:1px solid var(--line);background:var(--surface);color:var(--muted);font-size:12px;font-weight:500;cursor:pointer;transition:background .15s,border-color .15s,color .15s}
.quick-pill.active{background:color-mix(in srgb,var(--accent) 14%,var(--surface));border-color:color-mix(in srgb,var(--accent) 45%,var(--line));color:var(--accent);font-weight:600}
.quick-pill.is-star.active{background:color-mix(in srgb,var(--butter,#ffe59e) 45%,var(--surface));border-color:color-mix(in srgb,var(--warm,#b87d1c) 45%,var(--line));color:var(--warm,#9b6512)}
.quick-detected-chip{display:inline-flex;align-items:center;gap:4px;padding:3px 8px;border-radius:999px;background:color-mix(in srgb,var(--accent) 12%,var(--surface));color:var(--accent);font-size:11.5px;font-weight:600}
.quick-detected-chip button{border:none;background:none;color:inherit;cursor:pointer;padding:0 2px;font-size:13px;line-height:1}
.quick-project-select{padding:3px 10px;border-radius:999px;border:1px solid var(--line);background:var(--surface);color:var(--ink);font-size:12px;max-width:160px;cursor:pointer}
.group-header-bar{display:flex;align-items:center;justify-content:space-between;gap:10px}
.group-header-bar .group-collapse-trigger{flex:1;width:auto}
.overdue-batch-actions{display:flex;align-items:center;gap:6px;flex:none}
.overdue-batch-btn{padding:3px 10px;border-radius:999px;border:1px solid transparent;background:transparent;color:var(--muted);font-size:12px;cursor:pointer;transition:background .15s,color .15s}
.overdue-batch-btn.is-primary{color:var(--accent);background:color-mix(in srgb,var(--accent) 11%,transparent);font-weight:600}
.overdue-batch-btn:hover:not(:disabled){background:color-mix(in srgb,var(--accent) 18%,transparent);color:var(--accent)}
.journal-masthead{position:relative;padding-bottom:14px;margin-bottom:16px;border-bottom:1px solid color-mix(in srgb,var(--line) 75%,transparent)}
.masthead-sub{margin:5px 0 0;font-size:13px;line-height:1.45}
.masthead-postmark{width:84px;height:44px;color:var(--accent);opacity:.14;margin-left:auto;margin-right:8px;flex:none;pointer-events:none}
@media (max-width:720px){.masthead-postmark{display:none}}
</style>
