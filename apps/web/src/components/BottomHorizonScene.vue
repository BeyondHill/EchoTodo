<script setup lang="ts">
import { computed } from 'vue';
import { useTheme } from '../state/useTheme.ts';

import allDay from '../assets/scenes/all-day.jpg';
import allNight from '../assets/scenes/all-night.jpg';
import listsDay from '../assets/scenes/lists-day.jpg';
import listsNight from '../assets/scenes/lists-night.jpg';
import inboxDay from '../assets/scenes/inbox-day.jpg';
import inboxNight from '../assets/scenes/inbox-night.jpg';
import doneDay from '../assets/scenes/done-day.jpg';
import doneNight from '../assets/scenes/done-night.jpg';
import habitsDay from '../assets/scenes/habits-day.jpg';
import habitsNight from '../assets/scenes/habits-night.jpg';
import focusDay from '../assets/scenes/focus-day.jpg';
import focusNight from '../assets/scenes/focus-night.jpg';
import reviewDay from '../assets/scenes/review-day.jpg';
import reviewNight from '../assets/scenes/review-night.jpg';
import projectsDay from '../assets/scenes/projects-day.jpg';
import projectsNight from '../assets/scenes/projects-night.jpg';

export type HorizonSceneName =
  | 'all'
  | 'lists'
  | 'inbox'
  | 'done'
  | 'habits'
  | 'focus'
  | 'review'
  | 'projects';

const props = withDefaults(
  defineProps<{
    scene: HorizonSceneName;
    height?: number;
    position?: string;
  }>(),
  {
    height: 225,
    position: 'center 38%',
  },
);

const { resolved } = useTheme();

const SCENES: Record<HorizonSceneName, { day: string; night: string }> = {
  all: { day: allDay, night: allNight },
  lists: { day: listsDay, night: listsNight },
  inbox: { day: inboxDay, night: inboxNight },
  done: { day: doneDay, night: doneNight },
  habits: { day: habitsDay, night: habitsNight },
  focus: { day: focusDay, night: focusNight },
  review: { day: reviewDay, night: reviewNight },
  projects: { day: projectsDay, night: projectsNight },
};

const src = computed(() => {
  const pair = SCENES[props.scene] ?? SCENES.all;
  return resolved.value === 'dark' ? pair.night : pair.day;
});
</script>

<template>
  <div
    class="horizon-scene"
    :style="{ '--horizon-height': `${height}px`, '--horizon-pos': position }"
    aria-hidden="true"
  >
    <img :src="src" alt="" loading="lazy" decoding="async" />
    <div class="horizon-fade"></div>
  </div>
</template>

<style scoped>
.horizon-scene {
  position: fixed;
  left: 224px;
  right: 0;
  bottom: 0;
  z-index: 0;
  height: var(--horizon-height, 205px);
  overflow: hidden;
  pointer-events: none;
  user-select: none;
}

@media (max-width: 700px) {
  .horizon-scene {
    left: 0;
    bottom: calc(56px + env(safe-area-inset-bottom));
    height: 160px;
  }
}

.horizon-scene img {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: var(--horizon-pos, center 38%);
  opacity: 0.78;
  transition: opacity 0.28s ease;
}

:global(html[data-theme='dark']) .horizon-scene img {
  opacity: 0.70;
}

:global(.sketch-workspace:not(.daily-page) > :not(.horizon-scene)) {
  position: relative;
  z-index: 1;
}

.horizon-fade {
  position: absolute;
  inset: 18px 0 0;
  background: linear-gradient(
    to bottom,
    var(--page) 0%,
    color-mix(in srgb, var(--page) 88%, transparent) 22%,
    color-mix(in srgb, var(--page) 36%, transparent) 52%,
    color-mix(in srgb, var(--page) 4%, transparent) 82%,
    transparent 100%
  );
}

@media (max-width: 700px) {
  .horizon-scene {
    margin-inline: -14px;
    margin-bottom: calc(-1 * (76px + env(safe-area-inset-bottom)));
    height: 170px;
  }
}
</style>
