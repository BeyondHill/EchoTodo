<script setup lang="ts">
import { ref } from 'vue';
import { useRouter } from 'vue-router';
import { useWorkspace } from '../state/useWorkspace.ts';
import IslandPreview from '../components/IslandPreview.vue';
import ProjectPanel from '../components/ProjectPanel.vue';

const store=useWorkspace();
const router=useRouter();
const creating=ref(false);
async function created(id:string) {creating.value=false;await router.push(`/projects/${id}`);}
</script>
<template>
  <section class="island-page sketch-workspace">
  <header class="page-heading island-page-heading"><h1>我的小岛</h1><div class="flex flex-wrap gap-2"><RouterLink to="/today" class="button secondary">回到清单</RouterLink><button type="button" class="button" :disabled="store.saving" @click="creating=true">＋ 新建项目</button></div></header>
  <IslandPreview :state="store.state" @create="creating=true"/>
  </section>
  <ProjectPanel v-if="creating" @close="creating=false" @saved="created"/>
</template>
