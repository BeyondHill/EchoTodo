<script setup lang="ts">
import { onMounted } from 'vue';
import { useRouter } from 'vue-router';
import { localDate } from '../domain/views.ts';
import type { EchoInboxItem } from '../domain/journal.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useJournal } from '../state/useJournal.ts';

const emit = defineEmits<{ close: [] }>();
const router = useRouter();
const journal = useJournal();
const { tx, fmtClock } = useWorkspaceI18n();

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
  const hm = fmtClock(d.getTime());
  return day === today ? tx(`今天 ${hm}`, `Today ${hm}`, `今日 ${hm}`, `오늘 ${hm}`) : `${day.slice(5)} ${hm}`;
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
          <p class="eyebrow">{{ tx('念念不忘，必有回响', 'EVERY ACTION LEAVES AN ECHO', '日々の歩みに、やさしい響きを', '작은 실천마다 따뜻한 울림이') }}</p>
          <h2 id="echo-inbox-title">{{ tx('回响动态', 'Echo Activity', 'アクティビティ', '울림 소식') }}</h2>
        </div>
        <button type="button" class="plain-icon" :aria-label="tx('关闭', 'Close', '閉じる', '닫기')" @click="emit('close')">×</button>
      </header>

      <p class="muted inbox-sub">
        <template v-if="journal.todayReceivedCount > 0">
          {{ tx(`今天收到 ${journal.todayReceivedCount} 份来自伙伴的温暖回响与同行动态。`, `Received ${journal.todayReceivedCount} warm echoes and squad updates today.`, `今日は仲間から ${journal.todayReceivedCount} 件の響きと近況が届いています。`, `오늘 동료들로부터 ${journal.todayReceivedCount}건의 따뜻한 울림과 소식이 도착했습니다.`) }}
        </template>
        <template v-else>
          {{ tx('安静汇总打卡大厅收到的回响与小队伙伴动态，不打扰你的专注节奏。', 'Quietly gathers echoes from Habit Hall and updates from your Squads without interrupting your focus.', '公開ホールで届いた響きや小隊の近況を静かにまとめます。', '집중 흐름을 방해하지 않도록 습관 홀의 울림과 소대 소식을 조용히 모아 둡니다.') }}
        </template>
      </p>

      <p v-if="journal.inboxError" class="form-error" role="alert">{{ journal.inboxError }}</p>
      <div v-if="journal.inboxLoading && !journal.inboxItems.length" class="loading-state">{{ tx('正在读取回响动态…', 'Loading Echo Activity…', 'アクティビティを読み込み中…', '울림 소식을 불러오는 중…') }}</div>
      <div v-else-if="!journal.inboxItems.length" class="inbox-empty muted">
        {{ tx('暂时还没有新的动态。加入公开打卡或小队后，伙伴送来的回响会安静停在这里。', 'No activity yet. Once you join a Habit Hall routine or a Squad, warm echoes from companions will rest quietly here.', 'まだ新しいアクティビティはありません。公開ホールや小隊に参加すると、仲間からの響きがここに届きます。', '아직 새로운 소식이 없습니다. 습관 홀이나 소대에 참여하면 동료들의 따뜻한 울림이 이곳에 머무릅니다.') }}
      </div>
      <ul v-else class="inbox-list">
        <li v-for="item in journal.inboxItems" :key="item.id">
          <button type="button" class="inbox-row" @click="openItem(item)">
            <span class="inbox-tag" :class="item.source">
              {{ item.source === 'hall_echo' ? tx('大厅回响', 'Hall Echo', 'ホールの響き', '홀 울림') : item.title || tx('小队动态', 'Squad Update', '小隊の近況', '소대 소식') }}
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
