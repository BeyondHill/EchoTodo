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
import { updateEntertainmentBudget } from '../domain/activity.ts';
import AccountPanel from '../components/AccountPanel.vue';

const route = useRoute();
const router = useRouter();
const store = useWorkspace();
const teamsStore = useTeams();
const hallStore = useHabitHall();
const journalStore = useJournal();
const accountStore = useAccount();
const focusStore = usePomodoro();
const {mode,choose,temporary,scene,chooseScene,previewing,resolved:resolvedTheme}=useTheme();
const modeOptions=[{value:'system',label:'跟随系统'},{value:'light',label:'浅色'},{value:'dark',label:'深色'}] as const;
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
const overviewProjectOptions=computed(()=>[{value:'all',label:'全部项目'},{value:'none',label:'个人待办'},...store.state.projects.map(p=>({value:p.id,label:p.title+(p.status==='archived'?'（已归档）':'')}))]);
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
  ? [{label:'清单',value:'list'},{label:'看板',value:'kanban'},{label:'路线图',value:'roadmap'},{label:'四象限',value:'quadrants'}]
  : [{label:'清单',value:'list'},{label:'四象限',value:'quadrants'},...(view.value==='future'?[{label:'月历',value:'month'}]:[])]);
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
const dayLabel = computed(()=>dayDate.value.toLocaleDateString('zh-CN',{month:'long',day:'numeric'}));
const dayLunarLabel = computed(()=>{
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
    store.notice = isToday.value ? '已安排到今天' : `已安排到 ${selectedOn.value}`;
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
const titles: Record<string,string> = {today:'今天',all:'全部任务',future:'未来安排',inbox:'待安排',done:'已完成',settings:'设置'};
const title = computed(()=>view.value==='project' ? project.value?.title ?? '这个项目暂时找不到' : view.value==='today' && !isToday.value ? dayLabel.value : titles[view.value]);
const headerSubtitle: Record<string,string> = {
  all:'跨日期与项目总览全局事项，按轻重缓急逐件推进。',
  future:'提前安放接下来的日程与跨天计划，心里不慌。',
  inbox:'先把脑海里的念头记下来，不必急着立刻排期。',
  done:'回看每一次认真落地的足迹，也可随时撤回。',
  settings:'管理云端账号、工作区数据、外观与温和娱乐预算。',
};
const caption: Record<string,string> = {today:'',all:'跨日期、跨项目查看任务，默认显示未完成事项。',future:'查看之后安排的任务，以及尚未结束的日期范围任务。',inbox:'尚未设置单日安排或日期范围的任务。',done:'查看完成记录，也可以撤回完成。',settings:'管理账号、工作区、项目与显示设置。'};
const tasks = computed(()=>view.value==='all'?overview.value.tasks:view.value==='project' ? store.state.tasks.filter(t=>t.projectId===project.value?.id) : view.value==='settings' ? [] : selectTasks(store.state.tasks,isMonth.value?'today':view.value as 'today'|'future'|'inbox'|'done',view.value==='today'||isMonth.value?selectedOn.value:today.value));
const overdue = computed(()=>selectTasks(store.state.tasks,'overdue',today.value));
const quadrantTasks = computed(()=>view.value==='today' && isToday.value ? [...tasks.value,...overdue.value] : tasks.value);
const dailyGroups = computed(()=>{
  const {doing,priority,todo,done}=groupDailyTasks(tasks.value);
  return [
    {id:'doing',label:'正在进行',items:doing},
    {id:'priority',label:isToday.value?'今日重点':'当天重点',items:priority},
    {id:'todo',label:isToday.value?'今日待办':'当天待办',items:todo},
    {id:'overdue',label:'此前未完成',items:isToday.value?overdue.value:[]},
    {id:'done',label:'已完成',items:done},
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
    store.notice='项目已标记结项';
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
    store.notice='项目备忘已保存';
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
  const statusMap={active:'进行中',paused:'暂歇',completed:'已圆满结项',archived:'已归档'};
  exportEchoCardPng({
    badge:`项目回响 · ${statusMap[p.status]}`,
    title:p.title,
    subtitle:p.notes?.trim() || p.description?.trim() || '把大目标拆成小步骤，一步一步听见回响。',
    metrics:[
      {label:'任务完成',value:`${h.done} / ${h.total}`},
      {label:'完成阶段',value:`${h.stagesDone} / ${h.stagesTotal}`},
      {label:'累计专注',value:`${h.focusMinutes} 分钟`},
    ],
    footerDate:p.dueOn ? `目标截止 ${p.dueOn} · 记录于 ${today.value}` : today.value,
    fileName:`echotodo-project-${today.value}.png`,
    dark:resolvedTheme.value==='dark',
  });
}
const weekdays = computed(()=>calendarWeek(dayDate.value));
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
const parsedQuick = computed(() => {
  let working = quickTitle.value.trim();
  let detectedDay: string | null = null;
  let detectedDayToken: string | null = null;
  let detectedImportant = false;
  if (!quickIgnoreImportantShorthand.value && !quickImportant.value) {
    for (const suffix of ['!重要', '！重要', ' !', ' ！']) {
      if (working.endsWith(suffix)) {
        const rest = working.slice(0, -suffix.length).trim();
        if (rest) {
          working = rest;
          detectedImportant = true;
        }
        break;
      }
    }
  }
  if (!quickIgnoreDateShorthand.value && quickDayOverride.value === null) {
    const rules: Array<[string, number]> = [['今天', 0], ['明天', 1], ['后天', 2]];
    for (const [word, offset] of rules) {
      if (working.startsWith(word) && working.length > word.length) {
        const sep = working[word.length];
        if (sep === ' ' || sep === '：' || sep === ':' || sep === '、') {
          const rest = working.slice(word.length + 1).trim();
          if (rest) {
            working = rest;
            detectedDay = offset === 0 ? today.value : shiftDay(today.value, offset);
            detectedDayToken = word;
          }
          break;
        }
      }
    }
  }
  return { cleanTitle: working, detectedDay, detectedDayToken, detectedImportant };
});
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
  if(input){input.id='entertainment-minutes';input.setAttribute('aria-label','每日娱乐预算（分钟）');}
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
  catch(e) {quickError.value=e instanceof Error ? e.message : '未能保存';}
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
    store.notice = toInbox ? '已将此前未完成事项放回待安排' : `已将 ${items.length} 件未完成事项顺延到${isToday.value ? '今天' : '当天'}`;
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
    store.notice=offset===0?'已安排到今天':'已安排到明天';
  } catch { /* Failed persistence leaves the original task in place and shows store.error. */ }
}
async function togglePriority(task:Task) {
  if(store.saving)return;
  try {
    await store.mutate(state=>{
      const current=state.tasks.find(t=>t.id===task.id);
      if(!current || current.status==='done')throw new Error('任务已更新，请重新查看清单');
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
    store.notice=store.mode==='cloud'?'已移动并保存到云端':'已移动并保存在此浏览器';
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
        <h1><span v-if="view==='today'" class="journal-title">{{title}}</span><template v-else>{{isMonth?'月历':title}}</template>
          <span v-if="view==='today'" class="day-label">{{isToday ? dayLabel + ' ' : ''}}{{dayDate.toLocaleDateString('zh-CN',{weekday:'long'})}}<template v-if="dayLunarLabel"> · {{dayLunarLabel}}</template></span>
          <svg v-if="view==='today' && isToday" aria-hidden="true" class="sun-doodle" viewBox="0 0 82 50" stroke="currentColor" stroke-linejoin="round" stroke-linecap="round" stroke-width="1.9" fill="none">
            <path fill="#ffcf60" stroke="none" d="M25 31C18 9 51 2 54 22c4 20-25 25-29 9Z"/>
            <path d="M36 11c-17 2-18 25-3 29 21 6 28-25 7-29l-6 1M20 15l-5-4m14-4-1-5m12 4 1-5m10 9 4-5m2 13 7-3M17 25l-9-1m12 11-6 3m14 4-2 5"/>
            <path d="M33 23v2m10-3v2m-8 6q4 3 7-1" stroke="#514133"/>
            <path fill="var(--surface)" d="M41 42c-2-5 2-10 8-9 3-13 20-11 20 0 9-1 11 10 4 10-10 0-20 1-32-1Z"/>
            <path d="M58 29q4-2 7 2m-16 15h12" stroke-width="1.2"/>
          </svg>
        </h1>
        <p v-if="view==='project'" class="muted masthead-sub">{{project?.description || '把阶段与任务拆细，按自己的节奏稳步推进。'}}</p>
        <p v-else-if="view!=='today' && headerSubtitle[view]" class="muted masthead-sub">{{headerSubtitle[view]}}</p>
      </div>
      <svg v-if="view!=='today'" class="masthead-postmark" viewBox="0 0 88 46" fill="none" stroke="currentColor" stroke-width="1.25" stroke-linecap="round" aria-hidden="true">
        <path d="M4 16q12-4 24 0t24 0M4 23q12-4 24 0t24 0M4 30q12-4 24 0t24 0"/>
        <circle cx="67" cy="23" r="15"/><circle cx="67" cy="23" r="11.5"/>
        <path d="M67 28v-9m0 3c-5-4-5-6-2-6m2 5c5-4 5-6 2-6"/>
      </svg>
      <div class="heading-actions">
        <button v-if="view==='today' && !isToday" type="button" class="text-button" @click="selectDay(today)">回到今天</button>
        <button v-if="view==='project' && project && !projectReward && project.status!=='archived'" class="button secondary" :disabled="store.saving" @click="openProjectReward()">🎁 设完工奖励</button>
        <button v-if="view==='project' && project" class="button secondary" :disabled="store.saving" @click="collabDialog=true">👥 邀请协作</button>
        <button v-if="view==='project' && project" class="button secondary" @click="openProject(project)">项目设置</button>
        <button v-if="view!=='settings'" class="button create-task" aria-label="添加任务" :disabled="store.saving || (view==='project' && !project) || !!projectIssue" @click="openTask()">
          <UiIcon name="plus"/><span>添加任务</span>
        </button>
        <RouterLink v-if="view==='today' && yesterdayEcho" to="/review" class="coast-echo-pill" :title="`昨日回响：${yesterdayEcho}`">
          <span>✦ 昨日回响：{{yesterdayEcho}}</span>
        </RouterLink>
      </div>
    </header>
  <template v-if="view==='settings'">
    <nav class="mobile-shortcuts" aria-label="更多功能">
      <RouterLink to="/all"><UiIcon name="list"/>全部任务</RouterLink>
      <RouterLink to="/inbox"><UiIcon name="inbox"/>待安排 {{inboxCount || ''}}</RouterLink>
      <RouterLink to="/projects"><UiIcon name="projects"/>我的项目</RouterLink>
      <RouterLink to="/habits"><UiIcon name="done"/>打卡</RouterLink>
      <RouterLink to="/teams"><UiIcon name="team"/>小队</RouterLink>
      <RouterLink to="/review"><UiIcon name="review"/>每日回顾</RouterLink>
    </nav>
    <AccountPanel/>
    <section class="surface settings-panel"><h2>外观与动画</h2>
      <div class="switch-row scene-options" role="group" aria-label="主题风格">
        <button type="button" :aria-pressed="scene==='coast'" @click="chooseScene('coast')">海风来信</button>
        <button type="button" :aria-pressed="scene==='sketch'" @click="chooseScene('sketch')">手绘手帐</button>
      </div>
      <p v-if="previewing" class="muted mt-3">正在预览，点击上方风格即可设为默认。</p>
      <div class="switch-row" role="group" aria-label="外观">
        <button v-for="option in modeOptions" :key="option.value" :aria-pressed="mode===option.value" @click="choose(option.value)">{{option.label}}</button>
      </div>
      <p v-if="temporary" class="muted">浏览器存储不可用，主题仅对本次打开有效。</p>
      <label class="flex items-center gap-3 mt-5"><input type="checkbox" :checked="store.state.settings.reduceMotion" :disabled="store.saving" @change="toggleMotion">减少非必要动画</label><p class="muted mt-3">同时遵循浏览器的减少动态效果设置。</p></section>
    <section class="surface settings-panel"><h2>每日娱乐预算</h2><p class="muted mt-3">工作、学习、生活和娱乐都可以安排。这里的预算只用于提醒，不会监控或阻止游戏。</p><div ref="entertainmentInput" class="settings-number-row"><label for="entertainment-minutes" class="sr-only">每日娱乐预算（分钟）</label><InputNumber v-model="entertainmentBudget" :min="0" :max="720" :decimal-places="0" :disabled="store.saving" theme="column"/><span>分钟 / 天</span><Button variant="outline" :disabled="store.saving" :loading="store.saving" @click="saveEntertainmentBudget">保存预算</Button></div><p class="muted mt-3">0 表示不预留娱乐时间，仍可主动确认继续计时。</p></section>
    <section class="surface settings-panel"><h2>工作区数据</h2><p class="muted mt-4">目前有 {{store.state.projects.length}} 个项目、{{store.state.tasks.length}} 件任务。未登录保存在本机，登录后自动保存到当前账号的云端工作区。</p><p class="muted mt-3">本机与云端工作区独立。清除站点数据、使用无痕模式、换浏览器或更换网址，可能无法访问本机记录；同一账号登录后可以读取云端记录。</p><p class="preview-note mt-4">可在账号区域导出 JSON 备份。每日一句只存在此浏览器。应用关闭期间不会弹出提醒，重要事项请另留备份。</p></section>
    <section class="surface settings-panel"><h2>项目与归档</h2><div class="mt-4 space-y-2"><div v-for="p in store.state.projects" :key="p.id" class="flex justify-between gap-4 items-center"><RouterLink :to="`/projects/${p.id}`" class="text-button">{{p.title}}</RouterLink><button class="button secondary" @click="openProject(p)">{{{active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'}[p.status]}} · 管理</button></div><p v-if="!store.state.projects.length" class="muted">还没有项目。不需要建项目，也能直接记录任务。</p></div><button class="button mt-5" @click="openProject()">＋ 新建项目</button></section>
  </template>
  <template v-else>
    <section v-if="view==='project' && project && projectHealth" class="project-journal project-overview-strip" :style="{'--proj-accent':projectAccent}" aria-label="项目概况">
      <div class="proj-ov-top">
        <span class="project-status-mark">{{{active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'}[project.status]}}</span>
        <span>{{projectHealth.done}} / {{projectHealth.total}} 件完成</span>
        <span v-if="projectHealth.stagesTotal" class="muted">{{projectHealth.stagesDone}}/{{projectHealth.stagesTotal}} 阶段</span>
        <span v-if="projectHealth.focusMinutes" class="muted">专注 {{projectHealth.focusMinutes}} 分钟</span>
        <span v-if="projectHealth.overdue" class="proj-ov-warn">{{projectHealth.overdue}} 逾期</span>
        <span v-else-if="projectHealth.dueThisWeek" class="muted">本周到期 {{projectHealth.dueThisWeek}}</span>
        <span v-if="project.startOn || project.dueOn" class="muted">{{project.startOn ?? '未定'}} → {{project.dueOn ?? '未定'}}</span>
        <span v-if="projectHealth.daysRemaining!==null && project.status!=='completed' && project.status!=='archived'" :class="projectHealth.daysRemaining<0?'proj-ov-warn':'muted'">
          {{projectHealth.daysRemaining<0?`已逾期 ${Math.abs(projectHealth.daysRemaining)} 天`:projectHealth.daysRemaining===0?'今天截止':`剩 ${projectHealth.daysRemaining} 天`}}
        </span>
        <button type="button" class="text-button proj-card-export" @click="exportProjectEchoCard">生成纪念卡 PNG</button>
      </div>
      <progress :max="projectHealth.total || 1" :value="projectHealth.done" aria-label="项目任务完成进度"></progress>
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
    <section v-if="view==='today'" class="day-week" aria-label="本周日期"
      @touchstart.passive="weekTouch=$event.touches.length===1?$event.touches[0]:undefined" @touchcancel="weekTouch=undefined" @touchend.passive="finishWeek">
      <button class="plain-icon week-step" aria-label="上一周" @click="shiftWeek(-1)"><UiIcon name="left"/></button>
      <button v-for="day in weekdays" :key="day.date" type="button" class="date-button"
        :aria-label="day.date+(day.date===today?'，今天':'')" :title="weekCounts[day.date] ? weekCounts[day.date].pending+' 件待完成，'+weekCounts[day.date].done+' 件已完成' : undefined"
        :aria-pressed="day.date===selectedOn" :aria-current="day.date===today?'date':undefined" :disabled="store.saving" @click="selectDay(day.date)">
        <span>{{day.label}}</span><strong>{{day.day}}</strong><i v-if="weekCounts[day.date]" :class="{'all-done':!weekCounts[day.date].pending}" aria-hidden="true"></i>
      </button>
      <button class="plain-icon week-step" aria-label="下一周" @click="shiftWeek(1)"><UiIcon name="right"/></button>
    </section>
    <div v-if="view==='today'" class="mobile-progress">
      <progress :max="tasks.length || 1" :value="complete" aria-label="任务完成进度"></progress>
      <span>{{complete}} / {{tasks.length}} 已完成</span>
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
    <section v-if="view==='all'" class="overview-filters" aria-label="全部任务筛选">
      <div class="overview-summary-strip" role="group" aria-label="任务状态统计">
        <button type="button" class="overview-stat-chip" :class="{active:overviewStatus==='pending'}" :disabled="store.saving" @click="changeOverviewFilter('status','pending')"><i class="stat-dot is-pending" aria-hidden="true"></i>待办 {{overviewPendingCount}}</button>
        <button v-if="overviewDoingCount" type="button" class="overview-stat-chip" :disabled="store.saving" @click="changeOverviewFilter('status','pending')"><i class="stat-dot is-doing" aria-hidden="true"></i>进行中 {{overviewDoingCount}}</button>
        <RouterLink to="/inbox" class="overview-stat-chip"><i class="stat-dot is-inbox" aria-hidden="true"></i>待安排 {{overview.inboxCount}}</RouterLink>
        <button type="button" class="overview-stat-chip" :class="{active:overviewStatus==='done'}" :disabled="store.saving" @click="changeOverviewFilter('status','done')"><i class="stat-dot is-done" aria-hidden="true"></i>已完成 {{overviewDoneTasks.length}}</button>
      </div>
      <div class="overview-filter-fields">
        <SelectField :model-value="overviewRange" label="时间范围" :options="[{value:'all',label:'全部时间'},{value:'three-days',label:'三日内'},{value:'week',label:'本周'},{value:'month',label:'本月'}]" :disabled="store.saving" @update:model-value="changeOverviewFilter('range',$event)"/>
        <SelectField :model-value="overviewStatus" label="任务状态" :options="[{value:'pending',label:'未完成'},{value:'done',label:'已完成'},{value:'all',label:'全部状态'}]" :disabled="store.saving" @update:model-value="changeOverviewFilter('status',$event)"/>
        <SelectField :model-value="overviewProject" label="所属项目" :options="overviewProjectOptions" filterable :disabled="store.saving" @update:model-value="changeOverviewFilter('project',$event)"/>
      </div>
      <p class="overview-range-note muted">{{overviewRange==='all'?'包含所有安排日期、此前未完成和待安排事项。':`${overview.from} 至 ${overview.through} · 包含单日安排及与此区间重叠的日期范围任务。`}}<span v-if="overviewRange==='week'"> 本周为周一至周日。</span><span v-if="overviewRange==='three-days'"> 包含今天和后两天。</span></p>
      <div v-if="overviewRange!=='all' && (overview.overdueCount || overview.inboxCount)" class="overview-attention" role="status">
        <span>当前项目范围还有 {{overview.overdueCount}} 件此前未完成、{{overview.inboxCount}} 件待安排事项，部分可能不在所选日期内。</span>
        <button type="button" class="text-button" :disabled="store.saving" @click="showAllPending">查看全部未完成</button>
      </div>
    </section>
    <div class="list-controls">
      <div class="switch-row" role="group" aria-label="任务视图">
        <button v-for="option in layoutOptions" :key="option.value" :aria-pressed="option.value===activeLayout" :disabled="store.saving" @click="changeTaskLayout(option.value)">
          <UiIcon :name="option.value==='list'?'list':option.value==='month'?'calendar':option.value==='roadmap'?'next':option.value==='kanban'?'projects':'grid'"/>{{option.label}}
        </button>
      </div>
      <RouterLink v-if="view==='today'" :to="{path:'/future',query:{layout:'month',date:selectedOn}}" class="calendar-link">
        <UiIcon name="calendar"/>查看月历
      </RouterLink>
      <span v-else-if="view!=='project' && !isMonth" class="muted">{{caption[view]}}</span>
    </div>
    <template v-if="isMonth">
      <MonthCalendar :tasks="store.state.tasks" :selected-on="selectedOn" :today="today" :disabled="store.saving" @select="selectCalendarDay"/>
      <section class="month-selected-tasks" aria-label="所选日期任务">
        <div class="section-heading"><h2>{{selectedOn}} 的安排</h2><span class="muted">已完成 {{complete}} / {{tasks.length}}</span></div>
        <div class="surface task-surface"><TaskList v-if="tasks.length" :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/><div v-else class="empty-state"><h3>这天还没有任务</h3><p>添加任务后，会安排到 {{selectedOn}}。</p></div></div>
        <Button class="mt-4" theme="primary" :disabled="store.saving" @click="openTask()">＋ 添加到当天</Button>
      </section>
    </template>
    <div v-else class="workspace-columns task-workspace">
      <section class="tasks-column">
        <div v-if="projectIssue" class="form-error mb-4" role="status"><p>这个项目已完成。要继续添加任务，请先在项目设置中将状态改为“进行中”。</p><button type="button" class="text-button mt-2" :disabled="store.saving" @click="openProject(project)">项目设置 · 恢复项目</button></div>
        <form class="quick-capture-components fast-entry" novalidate @submit.prevent="quickAdd" @focusin="quickFocused=true" @focusout="quickFocused=false">
          <svg class="entry-pencil" viewBox="0 0 26 26" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true">
            <path d="m3 22 2-7L17 3q2-2 5 1t0 5L10 21Z" fill="var(--marker)"/>
            <path d="m5 15 5 6m5-16 5 6M4 20l2 2M9 16l8-8M12 23q6-2 11-1"/>
          </svg><label class="quick-capture-field"><span class="sr-only">快速记下一个想法</span><Input v-model="quickTitle" :placeholder="view==='today'?(isToday?'快速添加任务（支持输入“明天 …”或末尾加 !）':`${dayLabel}要做什么？`):'记一件事，稍后安排（支持输入“今天 / 明天 …”直接排期）'" :maxlength="200" :disabled="store.saving || !!projectIssue" :status="quickError?'error':'default'" clearable size="large" autocomplete="off" @change="quickError=''" @enter="quickEnter"/></label>
          <button type="submit" class="enter-task" :aria-label="effectiveQuickDay===today?'加入今天':effectiveQuickDay?'加入所选日期':'收进待安排'" :disabled="store.saving || !!projectIssue || !quickTitle.trim()">
            <UiIcon name="enter"/>
          </button>
        </form>
        <div class="collapse-panel quick-pills-collapse" :class="{'is-open':showQuickPills}" :aria-hidden="!showQuickPills" @mousedown.prevent>
          <div class="collapse-panel-inner">
            <div class="quick-pills-strip" role="toolbar" aria-label="快速录入属性">
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===today && (quickDayOverride===today || parsedQuick.detectedDay===today)}" :disabled="store.saving" @click="quickDayOverride=quickDayOverride===today?null:today">☀ 今天</button>
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===tomorrow}" :disabled="store.saving" @click="quickDayOverride=effectiveQuickDay===tomorrow?'__inbox__':tomorrow">📅 明天</button>
              <button type="button" class="quick-pill" :class="{active:effectiveQuickDay===null && quickDayOverride==='__inbox__'}" :disabled="store.saving" @click="quickDayOverride=quickDayOverride==='__inbox__'?null:'__inbox__'">📥 待安排</button>
              <span v-if="parsedQuick.detectedDayToken && quickDayOverride===null" class="quick-detected-chip">
                已识别：{{parsedQuick.detectedDayToken}}
                <button type="button" aria-label="取消日期识别" @click="quickIgnoreDateShorthand=true">×</button>
              </span>
              <button type="button" class="quick-pill is-star" :class="{active:effectiveQuickImportant}" :disabled="store.saving" @click="parsedQuick.detectedImportant && !quickImportant ? (quickIgnoreImportantShorthand=true) : (quickImportant=!quickImportant)">★ 重要</button>
              <select v-if="view!=='project' && selectableQuickProjects.length" v-model="quickProjectOverride" class="quick-project-select" aria-label="归属项目" :disabled="store.saving">
                <option value="">📁 个人待办</option>
                <option v-for="p in selectableQuickProjects" :key="p.id" :value="p.id">{{p.title}}</option>
              </select>
            </div>
          </div>
        </div>
        <p v-if="quickError" class="form-error mt-2" role="alert">{{quickError}}</p>
        <div v-if="view!=='today' || isQuadrants" class="section-heading"><h2>{{view==='all'?'筛选结果':view==='project'?'项目任务':view==='today'?(isToday?'今日待办':'当天待办'):view==='future'?'未来安排':view==='inbox'?'待安排的事':'完成记录'}}</h2><span class="muted text-sm">{{view==='today'?`已完成 ${complete} / ${tasks.length}`:`${tasks.length} 件事`}}</span></div>
        <p v-if="isQuadrants && view==='today' && isToday && overdue.length" class="quadrant-scope-note muted">四象限同时包含 {{overdue.length}} 件此前未完成事项，安排日期保持不变。</p>
        <TaskQuadrants v-if="isQuadrants" :tasks="quadrantTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @move="moveToQuadrant" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
        <ProjectKanban v-else-if="isKanban && project" :project-id="project.id" :state="store.state" :today="today" :saving="store.saving" @move-status="moveProjectTaskStatus" @edit="openTask" @quick-add="()=>openTask()"/>
        <ProjectRoadmap v-else-if="isRoadmap && project" :project="project" :state="store.state" :today="today" :saving="store.saving" :disabled="!!projectIssue" @toggle="toggle" @edit="openTask" @add-stage="addProjectStage" @add-step="addStageStep"/>
        <div v-else-if="view==='today'" :key="selectedOn" class="day-plan">
          <div v-if="!tasks.length" class="plan-empty">
            <PaperLetter v-if="scene==='coast'"/>
            <QuietLandscape v-else/>
            <h2>{{isToday?'今天还没有安排':'这天还没有安排'}}</h2>
            <p v-if="!todaySuggestions.length">记下一件想做的事，或从<RouterLink to="/inbox" class="text-button">待安排</RouterLink>中挑选。</p>
            <template v-else>
              <p>可以直接挑一件加入{{isToday?'今天':'当天'}}，或在上方快速记下新事。</p>
              <ul class="today-suggestions" aria-label="建议加入今天的事项">
                <li v-for="item in todaySuggestions" :key="item.id">
                  <div class="today-suggestion-copy">
                    <strong>{{item.title}}</strong>
                    <small v-if="item.projectId && store.state.projects.find(p=>p.id===item.projectId)">{{store.state.projects.find(p=>p.id===item.projectId)?.title}}</small>
                  </div>
                  <button type="button" class="button secondary today-pick-btn" :disabled="store.saving" @click="scheduleToSelectedDay(item)">{{isToday?'加入今天':'加入当天'}}</button>
                </li>
              </ul>
              <RouterLink to="/inbox" class="text-button mt-2">查看全部待安排 →</RouterLink>
            </template>
          </div>
          <section v-for="group in dailyGroups" :key="group.id" :class="['day-group','day-'+group.id,{'is-open':!collapsedDaily[group.id]}]">
            <div class="group-header-bar">
              <button type="button" class="group-collapse-trigger" :aria-expanded="!collapsedDaily[group.id]" @click="toggleDailyGroup(group.id)">
                <UiIcon :name="group.id==='priority'?'star':group.id==='doing'?'play':group.id==='done'?'done':group.id==='overdue'?'clock':'list'"/><span>{{group.label}}</span><small>{{group.items.length}}</small><UiIcon name="down" class="collapse-chevron"/>
              </button>
              <div v-if="group.id==='overdue'" class="overdue-batch-actions">
                <button type="button" class="overdue-batch-btn is-primary" :disabled="store.saving" @click="rescheduleAllOverdue(group.items,false)">☀ {{isToday?'全部顺延到今天':'全部移到当天'}}</button>
                <button type="button" class="overdue-batch-btn" :disabled="store.saving" @click="rescheduleAllOverdue(group.items,true)">放回待安排</button>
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
              <h3>手头待办已全部清空</h3>
              <p class="muted">当前范围已累计完成 {{overviewDoneTasks.length}} 件事。念念不忘，必有回响，可以记下新目标，或随时展开下方回看记录。</p>
              <div class="all-cleared-actions">
                <button type="button" class="button" :disabled="store.saving" @click="openTask()"><UiIcon name="plus"/>记一件新事</button>
                <button type="button" class="button secondary" @click="allDoneExpanded=!allDoneExpanded">{{allDoneExpanded?'收起已完成':`查看已完成 (${overviewDoneTasks.length})`}}</button>
                <RouterLink to="/projects" class="button secondary">项目管理</RouterLink>
              </div>
            </div>
          </div>
          <div v-else class="surface task-surface">
            <div class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>这里还没有任务</h3><p>一件一件记下，逐件完成。</p><button class="button secondary mt-3" :disabled="store.saving" @click="openTask()">添加任务</button></div>
          </div>
          <section v-if="overviewDoneTasks.length" class="day-group day-done all-done-group" :class="{'is-open':allDoneExpanded}">
            <button type="button" class="group-collapse-trigger all-done-trigger" :aria-expanded="allDoneExpanded" @click="allDoneExpanded=!allDoneExpanded">
              <UiIcon name="done"/><span>已完成</span><small>{{overviewDoneTasks.length}} 件</small><span class="collapse-hint">{{allDoneExpanded?'收起':'点击展开'}}</span><UiIcon name="down" class="collapse-chevron"/>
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
              <h3>{{project.status==='completed'?'这个项目已圆满结项':'本项目任务已全部完成'}}</h3>
              <p class="muted">{{project.status==='completed'?`共完成 ${projectDoneTasks.length} 件事。念念不忘，必有回响，可随时展开下方回看历程。`:`全部 ${projectDoneTasks.length} 件事都已推进完成！可以顺手标记项目结项，或在下方展开回看记录。`}}</p>
              <div class="all-cleared-actions">
                <button v-if="project.status!=='completed' && project.status!=='archived'" type="button" class="button" :disabled="store.saving" @click="markProjectCompleted">标记项目结项</button>
                <button type="button" class="button secondary" @click="projectDoneExpanded=!projectDoneExpanded">{{projectDoneExpanded?'收起已完成':`查看已完成 (${projectDoneTasks.length})`}}</button>
                <button v-if="project.status!=='completed'" type="button" class="button secondary" :disabled="store.saving || !!projectIssue" @click="openTask()"><UiIcon name="plus"/>添加新任务</button>
              </div>
            </div>
          </div>
          <div v-else class="surface task-surface">
            <div class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>这里还没有任务</h3><p>一件一件记下，逐件完成。</p><button class="button secondary mt-3" :disabled="store.saving || !!projectIssue" @click="openTask()">添加任务</button></div>
          </div>
          <section v-if="projectDoneTasks.length" class="day-group day-done all-done-group" :class="{'is-open':projectDoneExpanded}">
            <button type="button" class="group-collapse-trigger all-done-trigger" :aria-expanded="projectDoneExpanded" @click="projectDoneExpanded=!projectDoneExpanded">
              <UiIcon name="done"/><span>已完成</span><small>{{projectDoneTasks.length}} 件</small><span class="collapse-hint">{{projectDoneExpanded?'收起':'点击展开'}}</span><UiIcon name="down" class="collapse-chevron"/>
            </button>
            <div class="collapse-panel" :class="{'is-open':projectDoneExpanded}" :aria-hidden="!projectDoneExpanded">
              <div class="collapse-panel-inner">
                <TaskList :tasks="projectDoneTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
              </div>
            </div>
          </section>
        </div>
        <div v-else class="surface task-surface"><TaskList v-if="tasks.length" :inbox="view==='inbox'" :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/><div v-else class="empty-state sprout-empty"><AnimatedSprout :size="96"/><h3>{{view==='done'?'这里还没有完成记录':'这里还没有任务'}}</h3><p>一件一件记下，逐件完成。</p><button v-if="view!=='done'" class="button secondary mt-3" :disabled="store.saving || !!projectIssue || (view==='project'&&!project)" @click="openTask()">添加任务</button></div></div>
        <section v-if="view==='project' && project" class="surface project-notes-panel" aria-label="项目备忘与结项复盘">
          <div class="project-notes-head">
            <h3>项目备忘 & 结项复盘</h3>
            <button type="button" class="button secondary" :disabled="store.saving || projectNotesDraft===(project.notes ?? '')" @click="saveProjectNotes">保存备忘</button>
          </div>
          <textarea v-model="projectNotesDraft" rows="3" maxlength="10000" placeholder="记录项目背景、阶段总结、参考资料或结项心得…" :disabled="store.saving"></textarea>
        </section>
        <div v-if="view!=='today'" class="below-list"><span>快速记录的任务默认进入待安排。</span><button class="text-button" @click="openProject()">＋ 新建项目</button></div>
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
