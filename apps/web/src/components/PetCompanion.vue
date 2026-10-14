<script setup lang="ts">
import { computed } from 'vue';
import { usePet } from '../state/usePet.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import { petMessages, resolvePetState } from '../domain/pet.ts';
import PetAvatar from './PetAvatar.vue';
const pet=usePet();const workspace=useWorkspace();const focus=usePomodoro();
const state=computed(()=>resolvePetState(focus.state.session,pet.feedback,focus.now));
</script>
<template>
  <section v-if="!pet.hidden" class="pet-companion" aria-label="慢慢獭陪伴">
    <PetAvatar :state="state" :event-id="pet.eventId" :reduce-motion="workspace.state.settings.reduceMotion"/>
    <div class="pet-companion-copy"><RouterLink to="/pet" class="pet-name">慢慢獭</RouterLink><p aria-live="polite">{{petMessages[state]}}</p></div>
  </section>
</template>
