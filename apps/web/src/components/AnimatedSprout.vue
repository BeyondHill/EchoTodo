<script setup lang="ts">
import { ref } from 'vue';
import sproutImg from '../assets/scenes/sprout-mascot.png';

withDefaults(
  defineProps<{
    size?: number;
  }>(),
  {
    size: 100,
  },
);

const hopping = ref(false);
let timer: ReturnType<typeof setTimeout> | undefined;

function nudge() {
  hopping.value = false;
  clearTimeout(timer);
  requestAnimationFrame(() => {
    hopping.value = true;
    timer = setTimeout(() => {
      hopping.value = false;
    }, 620);
  });
}
</script>

<template>
  <button
    type="button"
    class="animated-sprout"
    :class="{ 'is-hopping': hopping }"
    :style="{ '--sprout-size': `${size}px` }"
    aria-hidden="true"
    tabindex="-1"
    @mouseenter="nudge"
    @click="nudge"
  >
    <span class="sprout-ripple r1"></span>
    <span class="sprout-ripple r2"></span>
    <img :src="sproutImg" alt="" class="sprout-img" draggable="false" />
  </button>
</template>

<style scoped>
.animated-sprout {
  position: relative;
  display: inline-grid;
  place-items: center;
  width: calc(var(--sprout-size, 100px) + 28px);
  height: calc(var(--sprout-size, 100px) + 18px);
  padding: 0;
  border: 0;
  background: transparent;
  cursor: pointer;
}

.sprout-ripple {
  position: absolute;
  bottom: 8px;
  left: 50%;
  width: 68%;
  height: 20px;
  border-radius: 50%;
  border: 1.5px solid color-mix(in srgb, var(--accent) 26%, transparent);
  transform: translateX(-50%) scale(0.72);
  opacity: 0;
  pointer-events: none;
  animation: sprout-echo 3.6s ease-out infinite;
}

.sprout-ripple.r2 {
  animation-delay: 1.8s;
}

.sprout-img {
  position: relative;
  z-index: 1;
  width: var(--sprout-size, 100px);
  height: var(--sprout-size, 100px);
  object-fit: contain;
  transform-origin: center bottom;
  animation: sprout-breeze 3.6s ease-in-out infinite;
}

.animated-sprout.is-hopping .sprout-img {
  animation: sprout-hop 0.62s ease-out;
}

@keyframes sprout-breeze {
  0%, 100% {
    transform: translateY(-2px) rotate(-2.2deg) scale(1);
  }
  50% {
    transform: translateY(-6px) rotate(2.2deg) scale(1.022);
  }
}

@keyframes sprout-hop {
  0% { transform: translateY(-2px) rotate(0deg) scale(1); }
  28% { transform: translateY(-10px) rotate(-6deg) scale(1.04); }
  58% { transform: translateY(-5px) rotate(5deg) scale(1.02); }
  80% { transform: translateY(-3px) rotate(-2deg) scale(1); }
  100% { transform: translateY(-2px) rotate(0deg) scale(1); }
}

@keyframes sprout-echo {
  0% {
    transform: translateX(-50%) scale(0.62);
    opacity: 0;
  }
  20% {
    opacity: 0.45;
  }
  100% {
    transform: translateX(-50%) scale(1.38);
    opacity: 0;
  }
}
</style>
