<script setup lang="ts">
import { computed, nextTick, onMounted, onUnmounted, ref, watch } from 'vue';
import type { Workspace } from '../domain/model.ts';
import { buildIslandScene, constructionLabel, isoPoint, ISLAND_ZOOM, SCENE_HEIGHT, SCENE_WIDTH } from '../island/scene.ts';
import { IslandRenderer } from '../island/renderer.ts';
import { stageProgress } from '../domain/tasks.ts';

const props=defineProps<{state:Workspace}>();
defineEmits<{create:[]}>();
const page=ref(0);
const scene=computed(()=>buildIslandScene(props.state,page.value));
const selectedId=ref<string|null>(null);
const selected=computed(()=>scene.value.buildings.find(b=>b.projectId===selectedId.value));
const selectedProject=computed(()=>props.state.projects.find(p=>p.id===selected.value?.projectId));
const currentStage=computed(()=>props.state.tasks.find(t=>t.projectId===selected.value?.projectId && t.kind==='stage' && stageProgress(props.state.tasks,t.id).ratio<1));
const map=ref<HTMLElement>();
const detailTitle=ref<HTMLElement>();
async function selectProject(id:string) {
  selectedId.value=id;
  await nextTick();
  detailTitle.value?.focus({preventScroll:true});
  if(window.matchMedia('(max-width:900px)').matches)detailTitle.value?.closest('section')?.scrollIntoView({block:'nearest'});
}
async function closeDetails() {
  const id=selectedId.value;selectedId.value=null;
  await nextTick();
  if(id)map.value?.querySelector<HTMLButtonElement>(`[data-project-id="${CSS.escape(id)}"]`)?.focus({preventScroll:true});
}
watch(scene,()=>{if(!selected.value)selectedId.value=null;});
const canvas=ref<HTMLCanvasElement>();
const error=ref('');
let renderer:IslandRenderer|undefined;
onMounted(()=>{
  try {if(canvas.value)renderer=new IslandRenderer(canvas.value,scene.value,props.state.settings.reduceMotion);}
  catch(e){error.value=e instanceof Error?e.message:'小岛暂时无法绘制。';}
});
watch([scene,()=>props.state.settings.reduceMotion],()=>{
  page.value=scene.value.page;
  try {renderer?.update(scene.value,props.state.settings.reduceMotion);}
  catch {error.value='小岛暂时无法绘制，仍可使用项目列表。';renderer?.dispose();renderer=undefined;}
});
onUnmounted(()=>renderer?.dispose());
function marker(i:number,j:number) {
  const point=isoPoint(i,j);
  return {left:`${(380+(point.x-380)*ISLAND_ZOOM)/SCENE_WIDTH*100}%`,top:`${(310+(point.y+28-310)*ISLAND_ZOOM)/SCENE_HEIGHT*100}%`};
}
const names={house:'小屋',lighthouse:'灯塔',garden:'花园'};
const status={active:'进行中',paused:'暂歇',completed:'已完成',archived:'已归档'};
</script>

<template>
  <section class="island-experience" aria-label="项目小岛">
    <div class="island-world" @keydown.esc="closeDetails">
      <div class="world-toolbar"><span>{{scene.totalProjects}} 座项目建筑</span><span v-if="scene.buildings.length">点击建筑查看项目</span></div>
      <div ref="map" class="island-map">
        <canvas ref="canvas" role="img" :aria-label="`等距小岛，有草地、沙岸、少量树木和 ${scene.buildings.length} 座项目建筑。点击建筑或下方项目按钮查看详情。`"></canvas>
        <template v-if="!error"><button v-for="b in scene.buildings" :key="b.projectId" type="button" class="island-building-button" :class="{'is-selected':selectedId===b.projectId}" :style="marker(b.i,b.j)" :data-project-id="b.projectId" :aria-label="`查看建筑 ${b.name}，${constructionLabel(b)}`" :aria-expanded="selectedId===b.projectId" :aria-controls="selectedId===b.projectId?'island-project-details':undefined" :title="b.name" @click="selectProject(b.projectId)"><span class="island-building-label"><span class="marker-dot" aria-hidden="true"></span><span>{{b.name}}</span></span></button></template>
      </div>
      <span class="world-compass" aria-hidden="true">N ↑</span>
      <section v-if="selected" id="island-project-details" class="island-detail" aria-labelledby="island-detail-title" aria-live="polite">
        <header class="island-detail-header"><span>{{names[selected.type]}} · {{status[selected.status]}}</span><button type="button" class="icon-button" aria-label="关闭建筑详情" @click="closeDetails">×</button></header>
        <h2 id="island-detail-title" ref="detailTitle" tabindex="-1">{{selected.name}}</h2>
        <p v-if="selectedProject?.description" class="island-detail-description">{{selectedProject.description}}</p>
        <div class="island-detail-progress"><span>阶段进度</span><strong>{{Math.round(selected.progress*100)}}<small>%</small></strong></div>
        <div class="progress-track" role="progressbar" :aria-label="`${selected.name} 阶段进度`" :aria-valuenow="Math.round(selected.progress*100)" aria-valuemin="0" aria-valuemax="100"><div :style="{width:`${selected.progress*100}%`}"></div></div>
        <p class="island-detail-count">{{selected.completedStages}} / {{selected.totalStages}} 个阶段完成 · {{constructionLabel(selected)}}</p>
        <dl class="island-detail-next"><dt>当前阶段</dt><dd>{{currentStage?.title || (selected.hasStages?'阶段全部完成':'尚未设置阶段')}}</dd><dt>下一步</dt><dd>{{selected.nextStep || (selected.hasStages && selected.progress===1?'所有阶段已完成，可进入项目查看其他任务。':'进入项目，添加任务或记录下一步。')}}</dd></dl>
        <RouterLink :to="`/projects/${selected.projectId}`" class="button">进入项目 <span aria-hidden="true">→</span></RouterLink>
      </section>
      <div v-if="!scene.totalProjects" class="island-empty-prompt"><h2>还没有项目建筑</h2><p>新建项目后，建筑会随阶段进度变化。</p><button type="button" class="button" @click="$emit('create')">＋ 新建项目</button></div>
    </div>
    <p v-if="error" class="form-error mt-3" role="alert">{{error}} 可使用下方项目按钮查看详情。</p>
    <div v-if="scene.buildings.length" class="island-project-dock"><nav aria-label="选择小岛项目"><button v-for="b in scene.buildings" :key="b.projectId" type="button" :aria-pressed="selectedId===b.projectId" @click="selectProject(b.projectId)"><span class="project-dot" :class="b.type" aria-hidden="true"></span>{{b.name}}</button></nav><nav v-if="scene.pageCount>1" class="island-pagination" aria-label="小岛项目分页"><button type="button" class="text-button" :disabled="scene.page===0" @click="page=scene.page-1">← 上一片</button><span>{{scene.page+1}} / {{scene.pageCount}}</span><button type="button" class="text-button" :disabled="scene.page===scene.pageCount-1" @click="page=scene.page+1">下一片 →</button></nav></div>
  </section>
</template>
