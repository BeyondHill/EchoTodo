<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { Button, Input, InputNumber, RadioGroup } from 'tdesign-vue-next';
import type { InputProps } from 'tdesign-vue-next';
import { useWorkspace } from '../state/useWorkspace.ts';
import { localDate, selectTasks, selectTaskOverview } from '../domain/views.ts';
import type { TaskQuadrant, OverviewRange, OverviewStatus } from '../domain/views.ts';
import type { Task, Project } from '../domain/model.ts';
import { createTask, upsertTask, setTaskCompletion, taskProjectIssue } from '../domain/tasks.ts';
import { scheduleTask, setTaskActivity, moveTaskToQuadrant } from '../domain/taskActions.ts';
import { calendarWeek, quickDate, resolveSelectedDay } from '../domain/dates.ts';
import TaskForm from '../components/TaskForm.vue';
import TaskList from '../components/TaskList.vue';
import ProjectPanel from '../components/ProjectPanel.vue';
import PetCompanion from '../components/PetCompanion.vue';
import { usePet } from '../state/usePet.ts';
import MonthCalendar from '../components/MonthCalendar.vue';
import TaskQuadrants from '../components/TaskQuadrants.vue';
import SelectField from '../components/SelectField.vue';
import { updateEntertainmentBudget } from '../domain/activity.ts';
import AccountPanel from '../components/AccountPanel.vue';

const route = useRoute();
const router = useRouter();
const store = useWorkspace();
const pet=usePet();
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
function changeOverviewFilter(key:'range'|'status'|'project',value:string) {
  const defaults={range:'all',status:'pending',project:'all'};
  void router.replace({path:route.path,query:{...route.query,[key]:value===defaults[key]?undefined:value}});
}
function showAllPending() {
  void router.replace({path:route.path,query:{...route.query,range:undefined,status:undefined}});
}
const isMonth = computed(()=>view.value==='future' && route.query.layout==='month');
const isQuadrants = computed(()=>route.query.layout==='quadrants');
const layoutOptions = computed(()=>[{label:'清单',value:'list'},{label:'四象限',value:'quadrants'},...(view.value==='future'?[{label:'月历',value:'month'}]:[])]);
const selectedOn = computed(()=>resolveSelectedDay(route.query.date,today.value));
const isToday = computed(()=>selectedOn.value===today.value);
const dayDate = computed(()=>view.value==='today' ? new Date(`${selectedOn.value}T12:00:00`) : now.value);
const dayLabel = computed(()=>dayDate.value.toLocaleDateString('zh-CN',{month:'long',day:'numeric'}));
function selectDay(date:string) {void router.replace({path:'/today',query:{...(date===today.value?{}:{date}),...(isQuadrants.value?{layout:'quadrants'}:{})}});}
function selectCalendarDay(date:string) {void router.replace({path:'/future',query:{layout:'month',date}});}
function changeTaskLayout(value:unknown) {
  void router.replace({path:route.path,query:{...route.query,layout:value==='list'?undefined:String(value),...(value==='month'?{date:selectedOn.value}:{})}});
}
const project = computed(()=>store.state.projects.find(p=>p.id===route.params.id));
const projectIssue = computed(()=>view.value==='project' ? taskProjectIssue(project.value,'todo') : '');
const titles: Record<string,string> = {today:'今天',all:'全部任务',future:'未来安排',inbox:'待安排',done:'已完成',settings:'设置'};
const title = computed(()=>view.value==='project' ? project.value?.title ?? '这个项目暂时找不到' : view.value==='today' && !isToday.value ? dayLabel.value : titles[view.value]);
const caption: Record<string,string> = {today:'',all:'跨日期、跨项目查看任务，默认显示未完成事项。',future:'查看之后安排的任务，以及尚未结束的日期范围任务。',inbox:'尚未设置单日安排或日期范围的任务。',done:'查看完成记录，也可以撤回完成。',settings:'管理账号、工作区、项目与显示设置。'};
const tasks = computed(()=>view.value==='all'?overview.value.tasks:view.value==='project' ? store.state.tasks.filter(t=>t.projectId===project.value?.id) : view.value==='settings' ? [] : selectTasks(store.state.tasks,isMonth.value?'today':view.value as 'today'|'future'|'inbox'|'done',view.value==='today'||isMonth.value?selectedOn.value:today.value));
const overdue = computed(()=>selectTasks(store.state.tasks,'overdue',today.value));
const quadrantTasks = computed(()=>view.value==='today' && isToday.value ? [...tasks.value,...overdue.value] : tasks.value);
const complete = computed(()=>tasks.value.filter(t=>t.status==='done').length);
const inboxCount = computed(()=>selectTasks(store.state.tasks,'inbox',today.value).length);
const activeProjects = computed(()=>store.state.projects.filter(p=>p.status==='active'));
const weekdays = computed(()=>calendarWeek(dayDate.value));
const taskForm = ref(false);
const editedTask = ref<Task>();
const parentTask = ref<Task>();
const projectForm = ref(false);
const editedProject = ref<Project>();
const quickTitle = ref('');
const quickError = ref('');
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
async function quickAdd() {
  if (store.saving || projectIssue.value) return;
  quickError.value='';
  try { const task=createTask({title:quickTitle.value,projectId:project.value?.id ?? null,scheduledOn:view.value==='today'?selectedOn.value:null}); await store.mutate(s=>upsertTask(s,task)); quickTitle.value=''; }
  catch(e) {quickError.value=e instanceof Error ? e.message : '未能保存';}
}
async function toggle(task:Task) {
  try {await store.mutate(s=>setTaskCompletion(s,task.id,task.status!=='done',new Date().toISOString()));} catch { /* store retains visible error */ }
}
async function schedule(task:Task,offset:0|1) {
  try {
    await store.mutate(s=>scheduleTask(s,task.id,quickDate(offset)!));
    store.notice=offset===0?'已安排到今天':'已安排到明天';
  } catch { /* Failed persistence leaves the original task in place and shows store.error. */ }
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
</script>

<template>
  <div class="sketch-workspace" :class="{'daily-page':view==='today','project-page':view==='project','overview-page':view==='all','priority-page':isQuadrants}">
  <header class="page-heading"><div><p class="eyebrow">{{dayDate.toLocaleDateString('zh-CN',{month:'long',day:'numeric',weekday:'long'})}}</p><h1>{{title}}<span v-if="view==='today'" class="today-heading-count">{{tasks.length-complete ? `${tasks.length-complete} 件待完成` : tasks.length ? '已全部完成' : '尚未安排任务'}}</span></h1><p v-if="view!=='today'" class="muted">{{view==='project' ? project?.description || '管理任务、阶段与下一步。' : caption[view]}}</p></div><div class="flex flex-wrap gap-2"><button v-if="view==='today' && !isToday" type="button" class="button secondary" @click="selectDay(today)">回到今天</button><button v-if="view==='project' && project" class="button secondary" @click="openProject(project)">项目设置</button><button v-if="view!=='settings'" class="button" :disabled="store.saving || (view==='project' && !project) || !!projectIssue" @click="openTask()">＋ 添加任务</button></div></header>
  <template v-if="view==='settings'">
    <AccountPanel/>
    <section class="surface settings-panel"><h2>显示与动画</h2><label class="flex items-center gap-3 mt-5"><input type="checkbox" :checked="store.state.settings.reduceMotion" :disabled="store.saving" @change="toggleMotion">减少非必要动画</label><p class="muted mt-3">同时遵循浏览器的减少动态效果设置。</p><div class="mt-5"><Button variant="outline" @click="pet.setHidden(!pet.hidden)">{{pet.hidden?'显示慢慢獭陪伴':'隐藏慢慢獭陪伴'}}</Button><p class="muted mt-3">只影响今日与专注页面，不影响任务和计时。<RouterLink to="/pet" class="text-button">查看宠物</RouterLink></p><p v-if="pet.error" class="form-error" role="alert">{{pet.error}}</p></div></section>
    <section class="surface settings-panel"><h2>每日娱乐预算</h2><p class="muted mt-3">工作、学习、生活和娱乐都可以安排。这里的预算只用于提醒，不会监控或阻止游戏。</p><div ref="entertainmentInput" class="settings-number-row"><label for="entertainment-minutes" class="sr-only">每日娱乐预算（分钟）</label><InputNumber v-model="entertainmentBudget" :min="0" :max="720" :decimal-places="0" :disabled="store.saving" theme="column"/><span>分钟 / 天</span><Button variant="outline" :disabled="store.saving" :loading="store.saving" @click="saveEntertainmentBudget">保存预算</Button></div><p class="muted mt-3">0 表示不预留娱乐时间，仍可主动确认继续计时。</p></section>
    <section class="surface settings-panel"><h2>工作区数据</h2><p class="muted mt-4">目前有 {{store.state.projects.length}} 个项目、{{store.state.tasks.length}} 件任务。未登录保存在本机，登录后自动保存到当前账号的云端工作区。</p><p class="muted mt-3">本机与云端工作区独立。清除站点数据、使用无痕模式、换浏览器或更换网址，可能无法访问本机记录；同一账号登录后可以读取云端记录。</p><p class="preview-note mt-4">可在账号区域导出 JSON 备份。文件导入与提醒留待后续增量；关闭网页后不会继续提醒。</p></section>
    <section class="surface settings-panel"><h2>项目与归档</h2><div class="mt-4 space-y-2"><div v-for="p in store.state.projects" :key="p.id" class="flex justify-between gap-4 items-center"><RouterLink :to="`/projects/${p.id}`" class="text-button">{{p.title}}</RouterLink><button class="button secondary" @click="openProject(p)">{{{active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'}[p.status]}} · 管理</button></div><p v-if="!store.state.projects.length" class="muted">还没有项目。不需要建项目，也能直接记录任务。</p></div><button class="button mt-5" @click="openProject()">＋ 新建项目</button></section>
  </template>
  <template v-else>
    <section v-if="view==='project' && project" class="project-journal" aria-label="项目概况">
      <span class="project-status-mark">{{{active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'}[project.status]}}</span>
      <div class="project-journal-copy"><span class="journal-label">项目手帐</span><p>{{{active:'正在一步步推进',paused:'暂歇一下，随时可以继续',completed:'这个目标已经完成',archived:'已归档，记录仍然保留'}[project.status]}}</p><small>项目管归属，安排日期决定哪天做。</small></div>
      <div class="project-journal-progress"><span>任务完成</span><strong>{{complete}}<small> / {{tasks.length}}</small></strong><div class="progress-track" role="progressbar" aria-label="项目任务完成进度" :aria-valuenow="tasks.length?Math.round(complete/tasks.length*100):0" aria-valuemin="0" aria-valuemax="100"><div :style="{width:`${tasks.length?complete/tasks.length*100:0}%`}"></div></div></div>
    </section>
    <section v-if="view==='today'" class="week-strip" aria-label="本周日期"><div class="month-label">{{dayDate.toLocaleDateString('zh-CN',{month:'long'})}}<span>{{dayDate.getFullYear()}}</span></div><div class="week-days"><button v-for="day in weekdays" :key="day.date" type="button" class="week-day" :class="{'is-selected':day.date===selectedOn}" :aria-label="`${day.date}${day.date===today?'，今天':''}`" :aria-pressed="day.date===selectedOn" :aria-current="day.date===today?'date':undefined" :disabled="store.saving" @click="selectDay(day.date)"><span>{{day.label}}</span><strong>{{day.day}}</strong></button></div><div class="week-overview"><p class="week-note">{{weekdays.some(day=>day.date===today)?'本周':'所选周'}}</p><RouterLink :to="{path:'/future',query:{layout:'month',date:selectedOn}}" class="text-button">查看月历</RouterLink></div></section>
    <section v-if="view==='all'" class="overview-filters" aria-label="全部任务筛选">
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
    <div class="schedule-view-switch"><RadioGroup :value="isMonth?'month':isQuadrants?'quadrants':'list'" theme="button" variant="default-filled" :options="layoutOptions" :disabled="store.saving" name="task-layout" @change="changeTaskLayout"/><span class="muted">{{isMonth?'查看整月安排，包含完成记录。':isQuadrants?'按当前清单范围自动归类，编辑任务可调整重要和紧急。':view==='future'?'包含未来单日安排和仍覆盖未来日期的未完成任务。':'同一批任务，可按清单或四象限查看。'}}</span></div>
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
        <form class="quick-capture-components" novalidate @submit.prevent="quickAdd">
          <label class="quick-capture-field"><span class="sr-only">快速记下一个想法</span><Input v-model="quickTitle" :placeholder="view==='today'?(isToday?'今天要做什么？':`${dayLabel}要做什么？`):'记一件事，稍后安排'" :maxlength="200" :disabled="store.saving || !!projectIssue" :status="quickError?'error':'default'" clearable size="large" autocomplete="off" @change="quickError=''" @enter="quickEnter"/></label>
          <Button type="submit" theme="primary" size="large" :loading="store.saving" :disabled="store.saving || !!projectIssue">{{view==='today'?(isToday?'加入今天':'加入当天'):'收进待安排'}}</Button>
        </form><p v-if="quickError" class="form-error mt-2" role="alert">{{quickError}}</p>
        <div class="section-heading"><h2>{{view==='all'?'筛选结果':view==='project'?'项目任务':view==='today'?(isToday?'今日待办':'当天待办'):view==='future'?'未来安排':view==='inbox'?'待安排的事':'完成记录'}}</h2><span class="muted text-sm">{{view==='today'?`已完成 ${complete} / ${tasks.length}`:`${tasks.length} 件事`}}</span></div>
        <p v-if="isQuadrants && view==='today' && isToday && overdue.length" class="quadrant-scope-note muted">四象限同时包含 {{overdue.length}} 件此前未完成事项，安排日期保持不变。</p>
        <TaskQuadrants v-if="isQuadrants" :tasks="quadrantTasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @move="moveToQuadrant" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/>
        <div v-else class="surface task-surface"><TaskList v-if="tasks.length" :tasks="tasks" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/><div v-else class="empty-state"><span class="empty-illustration" aria-hidden="true">{{view==='done'?'✓':'＋'}}</span><h3>{{view==='today'?(isToday?'今天还没有任务':'这天还没有任务'):view==='done'?'暂无完成记录':'暂无任务'}}</h3><p>{{view==='today'?(isToday?'直接在上方添加，或从待安排中选择任务。':'直接在上方添加，任务会安排到所选日期。'):'添加任务后，会显示在对应清单中。'}}</p><RouterLink v-if="view==='today'" to="/inbox" class="button secondary mt-4">查看待安排</RouterLink><button v-else-if="view!=='done'" class="button secondary mt-4" :disabled="store.saving || !!projectIssue || (view==='project'&&!project)" @click="openTask()">添加任务</button></div></div>
        <template v-if="view==='today' && isToday && overdue.length && !isQuadrants"><div class="section-heading"><h2>此前未完成</h2><span class="muted text-sm">{{overdue.length}} 件</span></div><div class="surface task-surface"><TaskList :tasks="overdue" :state="store.state" :saving="store.saving" :today="today" :tomorrow="tomorrow" @edit="openTask" @toggle="toggle" @schedule="schedule" @activity="activity" @child="task=>openTask(undefined,task)"/></div></template>
        <div v-if="view!=='today'" class="below-list"><span>快速记录的任务默认进入待安排。</span><button class="text-button" @click="openProject()">＋ 新建项目</button></div>
        <p v-else class="capture-hint">{{isToday?'快速添加直接加入今天；未确定时间的事可以先收进待安排。':`快速添加将安排到 ${selectedOn}；不会更改其他任务的日期。`}}</p>
      </section>
      <aside v-if="view==='today'" class="daily-rail" :aria-label="isToday?'今日概况':'当天概况'">
        <PetCompanion/>
        <section class="daily-progress"><h2>{{isToday?'今日进度':'当天进度'}}</h2><p class="daily-progress-number">{{complete}}<span>/ {{tasks.length}} 件</span></p><div class="progress-track" role="progressbar" :aria-label="isToday?'今日完成进度':'当天完成进度'" :aria-valuenow="tasks.length?Math.round(complete/tasks.length*100):0" aria-valuemin="0" aria-valuemax="100"><div :style="{width:`${tasks.length?complete/tasks.length*100:0}%`}"></div></div><p class="rail-note">{{tasks.length ? complete===tasks.length ? (isToday?'今天安排的任务已完成。':'当天安排的任务已完成。') : `还有 ${tasks.length-complete} 件任务未完成。` : '安排任务后，在这里查看进度。'}}</p><RouterLink to="/inbox" class="rail-inbox"><span>待安排</span><strong>{{inboxCount}}</strong><span aria-hidden="true">→</span></RouterLink></section>
        <section class="daily-projects"><div class="rail-heading"><h2>进行中的项目</h2><button type="button" class="text-button" :disabled="store.saving" @click="openProject()">＋ 新建</button></div><div class="daily-project-list"><RouterLink v-for="p in activeProjects" :key="p.id" :to="`/projects/${p.id}`" class="daily-project-item" :title="p.title"><strong>{{p.title}}</strong><small>{{store.state.tasks.filter(t=>t.projectId===p.id && t.status==='done').length}} / {{store.state.tasks.filter(t=>t.projectId===p.id).length}} 件完成 →</small></RouterLink></div><p v-if="!activeProjects.length" class="rail-note">暂无进行中的项目</p></section>
      </aside>
    </div>
  </template>
  </div>
  <TaskForm v-if="taskForm" :task="editedTask" :parent="parentTask" :project-id="project?.id" :scheduled-on="view==='today'||isMonth?selectedOn:undefined" :projects="store.state.projects" @close="taskForm=false" @saved="taskForm=false"/>
  <ProjectPanel v-if="projectForm" :project="editedProject" @close="projectForm=false" @saved="projectSaved"/>
</template>
