<script setup lang="ts">
import SearchDialog from './components/SearchDialog.vue';
import EchoInboxDialog from './components/EchoInboxDialog.vue';
import TaskReminders from './components/TaskReminders.vue';
import TaskForm from './components/TaskForm.vue';
import type { Task } from './domain/model.ts';
import { computed, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useWorkspace } from './state/useWorkspace.ts';
import { selectTasks, localDate } from './domain/views.ts';
import { unlockedRewardsCount } from './domain/rewards.ts';
import { projectColorHex } from './domain/projects.ts';
import UiIcon from './components/UiIcon.vue';
import type { IconName } from './components/UiIcon.vue';
import { startTheme, useTheme } from './state/useTheme.ts';
import FocusBar from './components/FocusBar.vue';
import EntertainmentNotice from './components/EntertainmentNotice.vue';
import { usePomodoro } from './state/usePomodoro.ts';
import { useAccount } from './state/useAccount.ts';
import { useTeams } from './state/useTeams.ts';
import { useHabitHall } from './state/useHabitHall.ts';
import { useJournal } from './state/useJournal.ts';
const store = useWorkspace();
const account=useAccount();
const teams=useTeams();
const habitHall=useHabitHall();
const journal=useJournal();
const route=useRoute();
const focus=usePomodoro();
const searching=ref(false);
const inboxOpen=ref(false);
const mobileMenuOpen=ref(false);
const editing=shallowRef<Task>();
const shortcut=navigator.platform.includes('Mac')?'⌘ K':'Ctrl K';
watch(()=>account.sessionId,()=>{searching.value=false;inboxOpen.value=false;mobileMenuOpen.value=false;editing.value=undefined;});
function openTask(task:Task) {
  searching.value=false;
  editing.value=task;
}
const isLanding=computed(()=>Boolean(route.meta.standalone || route.meta.landing));
function searchKey(e:KeyboardEvent) {
  if(isLanding.value) return;
  if(e.isComposing || e.altKey || e.shiftKey || !(e.ctrlKey || e.metaKey) || e.key.toLowerCase()!=='k') return;
  if(!store.ready || document.querySelector('[aria-modal="true"]')) return;
  e.preventDefault();
  searching.value=true;
}
onMounted(()=>window.addEventListener('keydown',searchKey));
onUnmounted(()=>window.removeEventListener('keydown',searchKey));
let stopFocus: (()=>void)|undefined;
let stopAccount:(()=>void)|undefined;
let stopWorkspace:(()=>void)|undefined;
const inbox = computed(() => selectTasks(store.state.tasks,'inbox',localDate()).length);
const unlockedRewards = computed(() => unlockedRewardsCount(store.state));
const projects = computed(() => store.state.projects.filter(p => p.status !== 'archived'));
const stopTheme=startTheme();
onUnmounted(stopTheme);
const {resolved,choose}=useTheme();
type Link = {path:string; icon:IconName; label:string};
const navigation:Link[]=[
  {path:'/today',icon:'sun',label:'今天'},
  {path:'/all',icon:'list',label:'全部任务'},
  {path:'/future',icon:'calendar',label:'未来安排'},
  {path:'/inbox',icon:'inbox',label:'待安排'},
];
const tools:Link[]=[
  {path:'/habits',icon:'done',label:'打卡'},
  {path:'/focus',icon:'focus',label:'番茄钟'},
  {path:'/review',icon:'review',label:'每日回顾'},
];
const mobile:Link[]=[
  navigation[0],
  {path:'/habits',icon:'done',label:'打卡'},
  {path:'/focus',icon:'focus',label:'专注'},
  {path:'/review',icon:'review',label:'回顾'},
  {path:'/settings',icon:'grid',label:'我的'},
];
const mobileActive=computed(()=>['/today','/habits','/focus','/review'].includes(route.path)?route.path:'/settings');
const saveLabel=computed(()=>store.loading?'读取中…':store.saving?'保存中…':store.error?'尚未同步':store.mode==='migration'?'等待迁移':store.notice || (store.mode==='cloud'?'已保存到云端':'已保存在本机'));
watch(()=>route.path,()=>{searching.value=false;mobileMenuOpen.value=false;window.scrollTo(0,0);});
onMounted(() => { stopFocus=focus.startRuntime(); stopWorkspace=store.startRuntime(); stopAccount=account.startRuntime(); void store.reload(); if(account.user) { void teams.refreshMyTasks(localDate()); void habitHall.refreshMine(localDate()); void journal.refreshInbox(localDate()); } });
onUnmounted(() => {stopFocus?.();stopAccount?.();stopWorkspace?.();});
</script>

<template>
  <RouterView v-if="isLanding" />
  <div v-else class="app-shell sketch-shell" :class="{'reduce-motion':store.state.settings.reduceMotion}">
    <aside class="desktop-nav">
      <RouterLink to="/today" class="wordmark" title="回响 · 凡有所行，皆有回响">
        <img src="./assets/sprout.svg" width="38" height="38" alt="">
        <span class="wordmark-copy">
          <strong>回响</strong>
          <small>凡有所行，皆有回响</small>
        </span>
      </RouterLink>
      <button class="sidebar-search" :disabled="!store.ready" aria-label="全局搜索" @click="searching=true"><UiIcon name="search"/>搜索<kbd>{{shortcut}}</kbd></button>
      <nav v-for="(items,index) in [navigation,tools]" :key="index" :aria-label="index?'效率工具':'任务导航'">
        <h2>{{index?'工具':'清单'}}</h2>
        <RouterLink v-for="item in items" :key="item.path" :to="item.path" class="side-item">
          <UiIcon :name="item.icon"/>{{item.label}}
          <span v-if="item.path==='/inbox' && inbox" class="nav-count">{{inbox}}</span>
          <span v-if="item.path==='/habits' && unlockedRewards" class="nav-count">{{unlockedRewards}}</span>
          <span v-if="item.path==='/focus' && focus.state.session && focus.state.session.status!=='completed'" class="nav-focus-pill" :class="{'is-paused':focus.state.session.status==='paused'}">
            <span>{{focus.timeLabel}}</span>
            <button type="button" class="nav-focus-toggle" :aria-label="focus.state.session.status==='running'?'暂停专注':'继续专注'" :title="focus.state.session.status==='running'?'暂停':'继续'" @click.prevent.stop="focus.state.session.status==='running'?focus.pause():focus.resume()">
              {{focus.state.session.status==='running'?'⏸':'▶'}}
            </button>
          </span>
        </RouterLink>
      </nav>
      <nav aria-label="项目与协作导航">
        <h2><RouterLink to="/projects">项目与协作</RouterLink><RouterLink to="/projects?new=1" aria-label="新建项目"><UiIcon name="plus"/></RouterLink></h2>
        <RouterLink to="/projects" class="side-item"><UiIcon name="projects"/>我的项目</RouterLink>
        <RouterLink to="/teams" class="side-item"><UiIcon name="team"/>小队</RouterLink>
        <RouterLink v-for="p in projects" :key="p.id" :to="'/projects/'+encodeURIComponent(p.id)" class="side-item sub-item"><i :style="{background:projectColorHex(p.color)}"></i><span class="truncate">{{p.title}}</span></RouterLink>
      </nav>
      <div class="nav-sketch" aria-hidden="true"></div>
      <div class="nav-foot">
        <button v-if="account.user" type="button" class="side-item echo-inbox-trigger" @click="inboxOpen=true">
          <UiIcon name="bell"/>
          <span>回响动态</span>
          <span v-if="journal.unreadCount" class="echo-unread-dot" :title="`${journal.unreadCount} 条未读动态`">{{journal.unreadCount}}</span>
        </button>
        <RouterLink to="/" class="side-item"><UiIcon name="next"/>官网与客户端下载</RouterLink>
        <div class="nav-foot-actions">
          <RouterLink to="/settings" class="side-item"><UiIcon name="settings"/>设置与账号</RouterLink>
          <button class="plain-icon" :title="resolved==='dark'?'切到浅色模式':'切到深色模式'" :aria-label="resolved==='dark'?'切到浅色模式':'切到深色模式'" @click="choose(resolved==='dark'?'light':'dark')"><UiIcon :name="resolved==='dark'?'sun':'moon'"/></button>
        </div>
        <span class="save-label" aria-live="polite"><i :class="{warn:store.error || store.mode==='migration'}"></i>{{account.user?'@'+account.user.username+' · ':''}}{{saveLabel}}</span>
      </div>
    </aside>
    <header class="mobile-topbar">
      <button type="button" class="plain-icon" aria-label="展开导航菜单" @click="mobileMenuOpen=true"><UiIcon name="list"/></button>
      <RouterLink to="/today" class="mobile-brand">
        <img src="./assets/sprout.svg" width="26" height="26" alt="">
        <strong>回响</strong>
      </RouterLink>
      <div class="mobile-topbar-actions">
        <button v-if="account.user" type="button" class="plain-icon mobile-inbox-btn" aria-label="回响动态" @click="inboxOpen=true">
          <UiIcon name="bell"/>
          <span v-if="journal.unreadCount" class="mobile-unread-pip"></span>
        </button>
        <button type="button" class="plain-icon" aria-label="全局搜索" :disabled="!store.ready" @click="searching=true"><UiIcon name="search"/></button>
        <button type="button" class="plain-icon" aria-label="切换主题" @click="choose(resolved==='dark'?'light':'dark')"><UiIcon :name="resolved==='dark'?'sun':'moon'"/></button>
      </div>
    </header>
    <div v-if="mobileMenuOpen" class="mobile-drawer-backdrop" @click.self="mobileMenuOpen=false">
      <aside class="mobile-drawer" aria-label="移动导航抽屉">
        <div class="mobile-drawer-head">
          <span class="mobile-brand"><img src="./assets/sprout.svg" width="28" height="28" alt=""><strong>回响 EchoTodo</strong></span>
          <button type="button" class="plain-icon" aria-label="关闭菜单" @click="mobileMenuOpen=false">×</button>
        </div>
        <nav class="mobile-drawer-nav">
          <RouterLink v-for="item in navigation" :key="item.path" :to="item.path" class="side-item">
            <UiIcon :name="item.icon"/>{{item.label}}
            <span v-if="item.path==='/inbox' && inbox" class="nav-count">{{inbox}}</span>
          </RouterLink>
          <RouterLink v-for="item in tools" :key="item.path" :to="item.path" class="side-item">
            <UiIcon :name="item.icon"/>{{item.label}}
            <span v-if="item.path==='/habits' && unlockedRewards" class="nav-count">{{unlockedRewards}}</span>
          </RouterLink>
          <RouterLink to="/projects" class="side-item"><UiIcon name="projects"/>我的项目</RouterLink>
          <RouterLink to="/teams" class="side-item"><UiIcon name="team"/>小队</RouterLink>
          <RouterLink v-for="p in projects" :key="p.id" :to="'/projects/'+encodeURIComponent(p.id)" class="side-item sub-item"><i :style="{background:projectColorHex(p.color)}"></i><span class="truncate">{{p.title}}</span></RouterLink>
          <RouterLink to="/settings" class="side-item"><UiIcon name="settings"/>设置与账号</RouterLink>
          <RouterLink to="/" class="side-item"><UiIcon name="next"/>官网与客户端下载</RouterLink>
        </nav>
      </aside>
    </div>
    <nav class="mobile-tabs" aria-label="主导航">
      <RouterLink v-for="item in mobile" :key="item.path" :to="item.path" :class="{selected:mobileActive===item.path.split('?')[0]}">
        <UiIcon :name="item.icon"/>{{item.label}}
      </RouterLink>
    </nav>
    <main class="main-area">
      <button class="mobile-search plain-icon" aria-label="全局搜索" :disabled="!store.ready" @click="searching=true"><UiIcon name="search"/></button>
      <div v-if="store.error" class="error-banner" role="alert"><span>{{store.error}}</span><button class="button secondary" :disabled="store.saving || store.loading" @click="store.reload">刷新数据 / 重试</button></div>
      <TaskReminders v-if="store.ready && store.mode!=='migration'" :key="account.sessionId" @edit="openTask"/>
      <FocusBar/>
      <EntertainmentNotice/>
      <div v-if="store.loading && !store.ready" class="loading-state" role="status">正在打开你的待办清单…</div>
      <RouterView v-else-if="store.ready || route.path==='/settings'" :key="account.sessionId" />
      <div v-else class="empty-state"><h1>暂时无法读取工作区</h1><p>没有覆盖原来的记录。检查网络或浏览器存储权限后重试。</p></div>
      <div v-if="store.notice || store.saving" role="status" class="mobile-save">{{saveLabel}}</div>
    </main>
    <SearchDialog v-if="searching && store.ready" @close="searching=false" @edit="openTask"/>
    <EchoInboxDialog v-if="inboxOpen && account.user" @close="inboxOpen=false"/>
    <TaskForm v-if="editing" :task="editing" :projects="store.state.projects" @close="editing=undefined" @saved="editing=undefined"/>
  </div>
</template>
<style scoped>
.nav-focus-pill{margin-left:auto;display:inline-flex;align-items:center;gap:4px;padding:1px 4px 1px 8px;border-radius:999px;background:color-mix(in srgb,var(--accent) 16%,var(--surface));border:1px solid color-mix(in srgb,var(--accent) 36%,var(--line));color:var(--accent);font-size:11px;font-weight:700;font-variant-numeric:tabular-nums}
.nav-focus-pill.is-paused{opacity:.78}
.nav-focus-toggle{border:none;background:none;color:inherit;cursor:pointer;padding:1px 3px;border-radius:99px;font-size:10px;line-height:1}
.nav-focus-toggle:hover{background:color-mix(in srgb,var(--accent) 22%,transparent)}
</style>
