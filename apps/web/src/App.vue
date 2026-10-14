<script setup lang="ts">
import { computed, onMounted, onUnmounted } from 'vue';
import { useRoute } from 'vue-router';
import { useWorkspace } from './state/useWorkspace.ts';
import { selectTasks, localDate } from './domain/views.ts';
import SketchArt from './components/SketchArt.vue';
import FocusBar from './components/FocusBar.vue';
import EntertainmentNotice from './components/EntertainmentNotice.vue';
import { usePomodoro } from './state/usePomodoro.ts';
import { usePet } from './state/usePet.ts';
import { useAccount } from './state/useAccount.ts';
const store = useWorkspace();
const account=useAccount();
const route=useRoute();
const focus=usePomodoro();
const pet=usePet();
let stopPet:(()=>void)|undefined;
let stopFocus: (()=>void)|undefined;
let stopAccount:(()=>void)|undefined;
let stopWorkspace:(()=>void)|undefined;
const inbox = computed(() => selectTasks(store.state.tasks,'inbox',localDate()).length);
const projects = computed(() => store.state.projects.filter(p => p.status !== 'archived'));
const navigation = [{path:'/today',icon:'M12 8v4l3 2 M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0',label:'今天'},{path:'/future',icon:'M4 5h16v16H4z M4 10h16 M8 3v4 M16 3v4',label:'未来安排'},{path:'/inbox',icon:'M4 4h16v16H4z M4 14h5l2 3h2l2-3h5',label:'待安排'},{path:'/done',icon:'M5 12l4 4L19 6',label:'已完成'}];
navigation.splice(1,0,{path:'/all',icon:'M8 6h12 M8 12h12 M8 18h12 M3 6h1 M3 12h1 M3 18h1',label:'全部任务'});
onMounted(() => { stopPet=pet.startRuntime(); stopFocus=focus.startRuntime(); stopWorkspace=store.startRuntime(); stopAccount=account.startRuntime(); void store.reload(); });
onUnmounted(() => {stopPet?.();stopFocus?.();stopAccount?.();stopWorkspace?.();});
</script>

<template>
  <div class="app-shell sketch-shell" :class="{'reduce-motion':store.state.settings.reduceMotion}">
    <aside class="sidebar">
      <RouterLink to="/today" class="brand"><span class="brand-mark"><SketchArt kind="sprout"/></span><span>Taskloom<small>记下事情，逐件完成</small></span></RouterLink>
      <div class="nav-caption">清单</div>
      <nav aria-label="任务导航" class="nav-links">
        <RouterLink v-for="item in navigation" :key="item.path" :to="item.path" class="nav-link"><svg class="nav-icon" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path :d="item.icon"/></svg>{{item.label}}<span v-if="item.path === '/inbox' && inbox" class="count">{{inbox}}</span></RouterLink>
      </nav>
      <RouterLink to="/focus" class="nav-link focus-nav"><svg class="nav-icon" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="M9 2h6 M12 2v3 M18 5l2 2 M12 9v5l3 2"/><circle cx="12" cy="14" r="8"/></svg>番茄钟<span v-if="focus.state.session?.status==='running'" class="focus-nav-time">{{focus.timeLabel}}</span></RouterLink>
      <RouterLink to="/pet" class="nav-link pet-nav"><span class="nav-icon" aria-hidden="true">♡</span>慢慢獭</RouterLink>
      <div class="nav-caption mt-8">项目</div>
      <nav aria-label="项目导航" class="project-links">
        <RouterLink v-for="project in projects" :key="project.id" :to="`/projects/${project.id}`" class="project-link"><span class="project-dot"></span><span class="truncate">{{project.title}}</span><span v-if="project.status==='paused'" class="text-xs">暂歇</span></RouterLink>
        <span v-if="!projects.length" class="empty-nav">暂无项目</span>
      </nav>
      <div class="sidebar-bottom"><RouterLink to="/settings" class="settings-link">⚙ 设置与账号</RouterLink><small>{{account.user?`@${account.user.username} · 云端保存`:'Taskloom · 本地使用'}}</small></div>
    </aside>
    <main class="main-area">
      <div class="topline"><span class="workspace-label">个人工作区</span><span class="save-status" aria-live="polite"><i class="save-dot" aria-hidden="true"></i>{{store.loading?'正在读取工作区…':store.saving ? '正在保存…' : store.error?'数据尚未同步，请重试':store.mode==='migration'?'请先在设置与账号中选择迁移':store.notice || (store.mode==='cloud' ? '数据已保存到云端' : '数据保存在本机')}}</span></div>
      <div v-if="store.error" class="error-banner" role="alert"><span>{{store.error}}</span><button class="button secondary" :disabled="store.saving || store.loading" @click="store.reload">刷新数据 / 重试</button></div>
      <FocusBar/>
      <EntertainmentNotice/>
      <div v-if="store.loading && !store.ready" class="loading-state" role="status">正在打开你的待办清单…</div>
      <RouterView v-else-if="store.ready || route.path==='/settings'" :key="account.sessionId" />
      <div v-else class="empty-state"><h1>暂时无法读取工作区</h1><p>没有覆盖原来的记录。检查网络或浏览器存储权限后重试。</p></div>
      <footer class="app-footer"><span>{{!account.user?'未登录 · 工作区保存在本机':store.mode==='cloud'?'已登录 · 工作区保存到云端':store.mode==='migration'?'已登录 · 等待确认本机记录迁移':'已登录 · 正在读取云端工作区'}}</span><span>试用阶段，重要事项请另留副本</span></footer>
    </main>
  </div>
</template>
