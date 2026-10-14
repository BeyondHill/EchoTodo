<script setup lang="ts">
import { computed, ref } from 'vue';
import { Button, RadioGroup } from 'tdesign-vue-next';
import { usePet } from '../state/usePet.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import { petLabels, petMessages, resolvePetState } from '../domain/pet.ts';
import type { PetState } from '../domain/pet.ts';
import PetAvatar from '../components/PetAvatar.vue';
const pet=usePet();const workspace=useWorkspace();const focus=usePomodoro();
const current=computed(()=>resolvePetState(focus.state.session,pet.feedback,focus.now));
const preview=ref<PetState|'current'>('current');
const shown=computed(()=>preview.value==='current'?current.value:preview.value);
const options=[{label:'当前状态',value:'current'},...Object.entries(petLabels).map(([value,label])=>({label,value}))];
function select(value:unknown){if(typeof value==='string' && (value==='current' || value in petLabels))preview.value=value as PetState|'current';}
function encourage(){preview.value='current';pet.show('encourage');}
</script>
<template>
  <div class="sketch-workspace pet-page">
    <header class="page-heading"><div><p class="eyebrow">清单之外的一点陪伴</p><h1>慢慢獭</h1><p class="muted">不催促，不需要照顾。只是陪你把事情一件件做好。</p></div><RouterLink to="/today" class="text-button">回到清单 →</RouterLink></header>
    <section class="pet-paper" aria-label="宠物状态">
      <span class="pet-state-label">{{preview==='current'?'当前状态':'手动预览'}} · {{petLabels[shown]}}</span>
      <PetAvatar :state="shown" :size="240" :event-id="pet.eventId" :reduce-motion="workspace.state.settings.reduceMotion"/>
      <p class="pet-main-message" aria-live="polite">{{petMessages[shown]}}</p>
      <p class="pet-preview-note">{{pet.hidden?'已在任务与专注页面隐藏，这里仍可预览。':preview==='current'?'完成任务、专注和休息时，会切换相应姿态。':'仅查看外形，不会完成任务或改动计时记录。'}}</p>
      <div class="pet-actions"><Button variant="outline" @click="encourage">给我一点鼓励</Button><Button variant="text" @click="pet.setHidden(!pet.hidden)">{{pet.hidden?'在清单中显示':'在清单中隐藏'}}</Button></div>
      <p v-if="pet.error" class="form-error" role="alert">{{pet.error}}</p>
      <p v-if="focus.state.session?.status==='running' && focus.state.session.mode!=='break'" class="pet-preview-note">正在专注时，它会保持安静；鼓励不会打断计时。</p>
    </section>
    <section class="pet-preview-controls" aria-label="六种状态预览"><h2>看看不同的姿态</h2><RadioGroup :value="preview" :options="options" theme="button" variant="default-filled" @change="select"/><p class="muted">当前是静态插画与轻动画，不是逐帧动画；减少动态效果后仍会切换表情。</p></section>
  </div>
</template>
