<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import type { Project, Reward } from '../domain/model.ts';
import { featuredProjectReward } from '../domain/rewards.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from '../components/UiIcon.vue';
import ProjectPanel from '../components/ProjectPanel.vue';
import RewardBanner from '../components/RewardBanner.vue';
import RewardDialog from '../components/RewardDialog.vue';
import RedeemRewardDialog from '../components/RedeemRewardDialog.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import AnimatedSprout from '../components/AnimatedSprout.vue';

const store=useWorkspace();
const route=useRoute(), router=useRouter();
const form=ref(false);
const current=ref<Project>();
const rewardForm=ref(false);
const editingReward=ref<Reward|null>(null);
const rewardProjectId=ref<string|null>(null);
const redeemingReward=ref<Reward|null>(null);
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
  return store.state.projects.map(project=>({
    project,
    reward:featuredProjectReward(store.state,project.id),
    ...(totals.get(project.id)??{total:0,done:0}),
  }));
});
function open(project?:Project) {current.value=project;form.value=true;}
function openProjectReward(project:Project,reward?:Reward) {
  editingReward.value=reward??null;
  rewardProjectId.value=project.id;
  rewardForm.value=true;
}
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
      <article v-for="{project,reward,done,total} in items" :key="project.id">
        <RouterLink :to="'/projects/'+encodeURIComponent(project.id)">
          <UiIcon name="projects"/><small>{{names[project.status]}}</small>
          <h2>{{project.title}}</h2>
          <p v-if="project.description">{{project.description}}</p>
          <div>{{done}} / {{total}} 件完成</div>
          <progress :max="total || 1" :value="done" :aria-label="project.title+'进度'"></progress>
        </RouterLink>
        <div v-if="reward" class="project-reward-slot">
          <RewardBanner
            :reward="reward"
            :state="store.state"
            :saving="store.saving"
            compact
            editable
            @redeem="redeemingReward=$event"
            @edit="openProjectReward(project,$event)"
          />
        </div>
        <div class="project-card-foot">
          <button
            v-if="!reward && project.status!=='archived'"
            type="button"
            class="text-button"
            :disabled="store.saving"
            @click="openProjectReward(project)"
          >
            🎁 设完工奖励
          </button>
        </div>
        <button class="plain-icon" :aria-label="'编辑项目 '+project.title" @click="open(project)"><UiIcon name="edit"/></button>
      </article>
    </div>
    <div v-else class="quiet-empty"><AnimatedSprout :size="96"/><h2>还没有项目</h2><p>把同一个目标下的任务放在一起。</p><button class="text-button" @click="open()">创建第一个项目</button></div>
    <ProjectPanel v-if="form" :project="current" @close="form=false" @saved="saved"/>
    <RewardDialog
      v-if="rewardForm"
      :reward="editingReward"
      default-target-kind="project"
      :default-target-id="rewardProjectId"
      @close="rewardForm=false"
      @saved="rewardForm=false"
    />
    <RedeemRewardDialog
      v-if="redeemingReward"
      :reward="redeemingReward"
      @close="redeemingReward=null"
      @redeemed="redeemingReward=null"
    />
    <BottomHorizonScene scene="projects" position="center 34%" :height="230"/>
  </div>
</template>
<style scoped>
.project-reward-slot{margin-top:10px}
.project-card-foot{margin-top:8px;display:flex;justify-content:flex-start}
</style>
