<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import type { Project } from '../domain/model.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from '../components/UiIcon.vue';
import ProjectPanel from '../components/ProjectPanel.vue';

const store=useWorkspace();
const route=useRoute(), router=useRouter();
const form=ref(false);
const current=ref<Project>();
const names={active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'};
const items=computed(()=>{
  const parents=new Set(store.state.tasks.map(t=>t.parentId));
  const totals=new Map<string,{total:number;done:number}>();
  for(const task of store.state.tasks) {
    if(!task.projectId || parents.has(task.id)) continue;
    const count=totals.get(task.projectId)??{total:0,done:0};
    count.total++;
    if(task.status==='done') count.done++;
    totals.set(task.projectId,count);
  }
  return store.state.projects.map(project=>({project,...(totals.get(project.id)??{total:0,done:0})}));
});
function open(project?:Project) {current.value=project;form.value=true;}
watch(()=>route.query.new,value=>{
  if(value==='1') {open();void router.replace('/projects');}
},{immediate:true});
function saved(id:string) {form.value=false;void router.push('/projects/'+encodeURIComponent(id));}
</script>
<template>
  <div class="sketch-workspace projects-page">
    <header class="page-heading">
      <h1>我的项目</h1>
      <button class="button create-task" aria-label="新建项目" @click="open()"><UiIcon name="plus"/><span>新建项目</span></button>
    </header>
    <div v-if="items.length" class="projects-grid">
      <article v-for="{project,done,total} in items" :key="project.id">
        <RouterLink :to="'/projects/'+encodeURIComponent(project.id)">
          <UiIcon name="projects"/><small>{{names[project.status]}}</small>
          <h2>{{project.title}}</h2>
          <p v-if="project.description">{{project.description}}</p>
          <div>{{done}} / {{total}} 件完成</div>
          <progress :max="total || 1" :value="done" :aria-label="project.title+'进度'"></progress>
        </RouterLink>
        <button class="plain-icon" :aria-label="'编辑项目 '+project.title" @click="open(project)"><UiIcon name="edit"/></button>
      </article>
    </div>
    <div v-else class="quiet-empty"><UiIcon name="projects"/><h2>还没有项目</h2><p>把同一个目标下的任务放在一起。</p><button class="text-button" @click="open()">创建第一个项目</button></div>
    <ProjectPanel v-if="form" :project="current" @close="form=false" @saved="saved"/>
  </div>
</template>
