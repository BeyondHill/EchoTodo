<script setup lang="ts">
import { onMounted } from 'vue';
import { useRouter } from 'vue-router';
import { localDate } from '../domain/views.ts';
import type { EchoInboxItem } from '../domain/journal.ts';
import { useJournal } from '../state/useJournal.ts';

const emit = defineEmits<{ close: [] }>();
const router = useRouter();
const journal = useJournal();

onMounted(() => {
  void journal.refreshInbox(localDate()).then(() => {
    if (!journal.inboxError) {
      journal.markInboxRead();
    }
  });
});

function formatWhen(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const today = localDate();
  const day = localDate(d);
  const hm = d.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
  return day === today ? `今天 ${hm}` : `${day.slice(5)} ${hm}`;
}

function openItem(item: EchoInboxItem) {
  emit('close');
  if (item.source === 'hall_echo') {
    void router.push({
      path: '/habits',
      query: { tab: 'hall', ...(item.habitId ? { habit: item.habitId } : {}) },
    });
  } else if (item.source === 'team_event') {
    void router.push({
      path: '/teams',
      query: item.teamId ? { team: item.teamId } : undefined,
    });
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="emit('close')">
    <div class="surface modal-card inbox-modal" role="dialog" aria-modal="true" aria-labelledby="echo-inbox-title">
      <header class="inbox-head">
        <div>
          <p class="eyebrow">念念不忘，必有回响</p>
          <h2 id="echo-inbox-title">回响动态</h2>
        </div>
        <button type="button" class="plain-icon" aria-label="关闭" @click="emit('close')">×</button>
      </header>

      <p class="muted inbox-sub">
        <template v-if="journal.todayReceivedCount > 0">
          今天收到 <strong>{{ journal.todayReceivedCount }}</strong> 份来自伙伴的温暖回响与同行动态。
        </template>
        <template v-else>
          安静汇总打卡大厅收到的回响与小队伙伴动态，不打扰你的专注节奏。
        </template>
      </p>

      <p v-if="journal.inboxError" class="form-error" role="alert">{{ journal.inboxError }}</p>
      <div v-if="journal.inboxLoading && !journal.inboxItems.length" class="loading-state">正在读取回响动态…</div>
      <div v-else-if="!journal.inboxItems.length" class="inbox-empty muted">
        暂时还没有新的动态。加入公开打卡或小队后，伙伴送来的回响会安静停在这里。
      </div>
      <ul v-else class="inbox-list">
        <li v-for="item in journal.inboxItems" :key="item.id">
          <button type="button" class="inbox-row" @click="openItem(item)">
            <span class="inbox-tag" :class="item.source">
              {{ item.source === 'hall_echo' ? '大厅回响' : item.title || '小队动态' }}
            </span>
            <div class="inbox-copy">
              <strong>{{ item.actorName }}</strong>
              <span>{{ item.message }}</span>
            </div>
            <small class="muted">{{ formatWhen(item.createdAt) }}</small>
          </button>
        </li>
      </ul>
    </div>
  </div>
</template>

<style scoped>
.inbox-modal { width: min(540px, 94vw); max-height: 82vh; overflow-y: auto; padding: 22px 24px; display: grid; gap: 12px; }
.inbox-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; }
.inbox-head h2 { margin: 2px 0 0; font-family: var(--font-journal); font-size: 22px; }
.inbox-sub { margin: 0; font-size: 13px; }
.inbox-empty { padding: 28px 12px; text-align: center; font-size: 13px; }
.inbox-list { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; }
.inbox-row { width: 100%; display: flex; align-items: flex-start; gap: 10px; text-align: left; padding: 11px 12px; border-radius: 12px; background: var(--page); border: 1px solid var(--line); cursor: pointer; font: inherit; color: var(--ink); transition: border-color .15s; }
.inbox-row:hover { border-color: var(--accent); }
.inbox-tag { flex: none; font-size: 11px; font-weight: 600; padding: 2px 8px; border-radius: 999px; background: var(--accent-soft); color: var(--accent); margin-top: 2px; }
.inbox-tag.hall_echo { background: color-mix(in srgb, #b87c24 16%, transparent); color: #9c6619; }
.inbox-copy { flex: 1; min-width: 0; display: grid; gap: 3px; font-size: 13px; }
.inbox-copy span { color: var(--muted); }
.inbox-row small { flex: none; font-size: 11px; margin-top: 2px; }
</style>
