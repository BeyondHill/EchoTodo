<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { useDialogFocus } from './useDialogFocus.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { searchWorkspace } from '../domain/planner.ts';
import type { Task } from '../domain/model.ts';
const emit=defineEmits<{close:[];edit:[task:Task]}>();
const store=useWorkspace();
const dialog=useDialogFocus();
const query=ref('');
const limit=ref(40);
watch(query,()=>limit.value=40);
const results=computed(()=>searchWorkspace(store.state,query.value));
const projects=computed(()=>new Map(store.state.projects.map(p=>[p.id,p.title])));
function openFirst(event:KeyboardEvent) {
  if(!event.isComposing) dialog.value?.querySelector<HTMLElement>('.search-row')?.click();
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="emit('close')" @keydown.esc="emit('close')">
    <section ref="dialog" role="dialog" aria-modal="true" aria-labelledby="search-title" class="dialog search-dialog">
      <header><h2 id="search-title">全局搜索</h2><button class="icon-button" aria-label="关闭搜索" @click="emit('close')">×</button></header>
      <label class="field"><input v-model="query" type="search" aria-label="搜索工作区" placeholder="搜索任务、说明、下一步或项目" @keydown.enter.prevent="openFirst"></label>
      <p v-if="!query.trim()" class="muted">包括已完成任务和归档项目。按 Enter 打开第一条结果。</p>
      <p v-else-if="!results.tasks.length && !results.projects.length" class="muted" role="status">没有匹配的内容，试试更短的关键词。</p>
      <div v-else class="search-results">
        <h3 v-if="results.projects.length">项目 · {{results.projects.length}}</h3>
        <RouterLink v-for="p in results.projects.slice(0,limit)" :key="p.id" class="search-row" :to="'/projects/'+encodeURIComponent(p.id)" @click="emit('close')">
          <strong>{{p.title}}</strong><small>{{p.status==='archived'?'已归档':'查看项目'}} →</small>
        </RouterLink>
        <h3 v-if="results.tasks.length">任务 · {{results.tasks.length}}</h3>
        <button v-for="task in results.tasks.slice(0,limit)" :key="task.id" class="search-row" @click="emit('edit',task)">
          <span><strong>{{task.title}}</strong><small>{{projects.get(task.projectId || '') || '个人待办'}} · {{task.scheduledOn || task.startOn || '未安排'}}</small></span>
          <small>{{task.status==='done'?'已完成':task.status==='doing'?'进行中':'待办'}}</small>
        </button>
        <button v-if="Math.max(results.projects.length,results.tasks.length)>limit" class="text-button mt-3" @click="limit+=40">查看更多</button>
      </div>
    </section>
  </div>
</template>
