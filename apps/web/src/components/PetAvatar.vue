<script setup lang="ts">
import { ref, watch } from 'vue';
import { petLabels } from '../domain/pet.ts';
import type { PetState } from '../domain/pet.ts';
import idle from '../assets/pet/idle.png';
import focus from '../assets/pet/focus.png';
import happy from '../assets/pet/happy.png';
import celebrate from '../assets/pet/celebrate.png';
import tired from '../assets/pet/tired.png';
import encourage from '../assets/pet/encourage.png';
const props=withDefaults(defineProps<{state:PetState;size?:number;reduceMotion?:boolean;eventId?:number}>(),{size:112,reduceMotion:false,eventId:0});
const images={idle,focus,happy,celebrate,tired,encourage};
const failed=ref(false);
watch(()=>props.state,()=>failed.value=false);
</script>
<template>
  <div class="pet-avatar" :class="{'pet-still':reduceMotion}" :style="{'--pet-size':`${size}px`}">
    <img v-if="!failed" :key="`${state}-${eventId}`" :src="images[state]" :alt="`慢慢獭 · ${petLabels[state]}`" class="pet-sprite" :class="`pet-${state}`" width="512" height="512" draggable="false" @error="failed=true">
    <span v-else class="pet-image-fallback">慢慢獭<br>图片暂未加载</span>
  </div>
</template>
