<script setup lang="ts">
import { computed } from 'vue';
import type { MyTeamTaskItem } from '../domain/teams.ts';

const props = defineProps<{
  items: MyTeamTaskItem[];
  busy?: boolean;
}>();

const emit = defineEmits<{
  toggle: [item: MyTeamTaskItem];
}>();

const pendingCount = computed(() => props.items.filter((i) => i.task.status !== 'done').length);
</script>

<template>
  <section v-if="items.length" class="team-today-strip" aria-label="小队待办">
    <div class="team-today-head">
      <strong>小队待办</strong>
      <small class="muted">{{ pendingCount ? `${pendingCount} 件待完成` : '今日已全部完成' }}</small>
      <RouterLink to="/teams" class="text-button team-today-link">进入小队</RouterLink>
    </div>
    <div class="team-today-pills">
      <button
        v-for="item in items.slice(0, 6)"
        :key="`${item.teamId}-${item.task.id}`"
        type="button"
        class="team-today-pill"
        :class="{ done: item.task.status === 'done' }"
        :disabled="busy"
        @click="emit('toggle', item)"
      >
        <span aria-hidden="true">{{ item.task.status === 'done' ? '✓' : item.task.status === 'doing' ? '◐' : '○' }}</span>
        <span>{{ item.task.title }}</span>
        <small>{{ item.task.projectTitle ? `${item.teamName} · ${item.task.projectTitle}` : item.teamName }}</small>
      </button>
    </div>
  </section>
</template>

<style scoped>
.team-today-strip {
  margin-bottom: 14px;
  padding: 12px 14px;
  border-radius: 14px;
  border: 1px solid color-mix(in srgb, var(--accent) 26%, var(--line));
  background: var(--surface);
  display: grid;
  gap: 8px;
}
.team-today-head {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 13px;
}
.team-today-link {
  margin-left: auto;
  font-size: 12px;
}
.team-today-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.team-today-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12.5px;
  cursor: pointer;
}
.team-today-pill small {
  color: var(--muted);
  font-size: 11px;
}
.team-today-pill.done {
  border-color: color-mix(in srgb, var(--accent) 45%, transparent);
  background: var(--accent-soft);
  color: var(--muted);
  text-decoration: line-through;
}
</style>
