<script lang="ts">
const paths={
  today:'M4 7a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3z M8.5 12l2.4 2.5L16 9.3',
  search:'M17.5 10.5a7 7 0 1 1-14 0 7 7 0 0 1 14 0ZM16 16l5 5',
  calendar:'M5 5h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM7.5 3v4m9-4v4M3 10h18m-13 4h1m3 0h1m3 0h.2M8 17h1m3 0h1',
  inbox:'M7 4h10l4 9v5a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-5z M3 13h5l1.5 3h5l1.5-3h5',
  list:'M8 6h12M8 12h12M8 18h12M3 6h.4M3 12h.4M3 18h.4',
  done:'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0ZM8 12l2.7 2.8 5.5-5.6',
  focus:'M20.2 13.5a8.2 8.2 0 1 1-16.4 0 8.2 8.2 0 1 1 16.4 0ZM9.5 2h5M12 2v3M18 7l1.8-1.9M12 13.5l3-3',
  review:'M5 3h13a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5zM3 8h4M3 16h4M10 9h6m-6 5h4',
  projects:'M3 7a2 2 0 0 1 2-2h5l2 2h7a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM3 11h18',
  settings:'M4 7h6m4 0h6M4 17h4m4 0h8M14 7a2 2 0 1 1-4 0 2 2 0 0 1 4 0ZM12 17a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z',
  grid:'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z',
  more:'M5 12h.2m6.7 0h.2m6.7 0h.2',
  plus:'M5 12h14M12 5v14',close:'M6 6l12 12M6 18 18 6',left:'M15 6l-6 6 6 6',right:'M9 6l6 6-6 6',
  down:'M6 9l6 6 6-6',enter:'M20 5v9H4m5-5-5 5 5 5',
  star:'m12 2.8 2.85 5.83 6.43.93-4.65 4.54 1.1 6.4L12 17.48l-5.73 3.02 1.1-6.4-4.65-4.54 6.43-.93Z',
  sun:'M16.5 12a4.5 4.5 0 1 1-9 0 4.5 4.5 0 0 1 9 0ZM12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5',
  moon:'M20.5 14.5A9 9 0 0 1 9.5 3.6a9 9 0 1 0 11 10.9Z',
  play:'M7 5.8q0-1.8 1.5-.9l10.4 6.2q1.5.9 0 1.8L8.5 19q-1.5.9-1.5-.9Z',
  clock:'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0ZM12 7v5l3 2',
  check:'M5 12l4 4 10-10',next:'M4 12h15m-6-6 6 6-6 6',
  edit:'M4 16 16.5 3.5a1.5 1.5 0 0 1 2 0l2 2a1.5 1.5 0 0 1 0 2L8 20l-5 1zM14 6l4 4',
  bell:'M5 10a7 7 0 0 1 14 0v4l2 3H3l2-3ZM10 20q2 2 4 0',
  team:'M16 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM8 12a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7ZM2.5 19.5c.8-2.8 3-4.5 5.5-4.5s4.7 1.7 5.5 4.5M14.5 15c2.2.2 4.2 1.7 5 4.5',
};
export type IconName=keyof typeof paths;
</script>
<script setup lang="ts">
defineProps<{name:IconName}>();
</script>
<template>
  <svg aria-hidden="true" class="ui-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" :stroke-width="name==='more'?3.4:1.75">
    <path :d="paths[name]"/>
  </svg>
</template>
