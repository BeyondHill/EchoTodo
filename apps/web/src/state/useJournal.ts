import { defineStore } from 'pinia';
import { computed, ref, shallowRef, watch } from 'vue';
import type { EchoInboxItem } from '../domain/journal.ts';
import { localDate } from '../domain/views.ts';
import { useAccount } from './useAccount.ts';

const READ_AT_PREFIX = 'echotodo-echo-inbox-read-at:';

export const useJournal = defineStore('journal', () => {
  const account = useAccount();
  const cloudReviewNotes = shallowRef<Record<string, string>>({});
  const inboxItems = shallowRef<EchoInboxItem[]>([]);
  const todayReceivedCount = ref(0);
  const inboxLoading = ref(false);
  const inboxError = ref('');
  const lastReadAt = ref('');

  function readStorageKey(uid: string | undefined): string {
    return `${READ_AT_PREFIX}${uid ?? 'guest'}`;
  }

  function loadLastReadAt() {
    try {
      lastReadAt.value = localStorage.getItem(readStorageKey(account.user?.id)) ?? '';
    } catch {
      lastReadAt.value = '';
    }
  }

  const unreadCount = computed(() => {
    if (!account.user) return 0;
    const cutoff = lastReadAt.value ? Date.parse(lastReadAt.value) : 0;
    return inboxItems.value.filter((item) => {
      const ts = Date.parse(item.createdAt);
      return Number.isFinite(ts) && ts > cutoff;
    }).length;
  });

  function markInboxRead() {
    const newest = inboxItems.value[0]?.createdAt ?? new Date().toISOString();
    lastReadAt.value = newest;
    try {
      localStorage.setItem(readStorageKey(account.user?.id), newest);
    } catch {
      /* ignore */
    }
  }

  async function refreshReviewNotes() {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      cloudReviewNotes.value = {};
      return;
    }
    try {
      const notes = await account.client.listReviewNotes(sid);
      if (account.sessionId !== sid) return;
      cloudReviewNotes.value = notes;
    } catch {
      /* keep local fallback responsive */
    }
  }

  async function saveCloudReviewNote(day: string, note: string): Promise<boolean> {
    const sid = account.sessionId;
    if (!sid || !account.user) return false;
    await account.client.saveReviewNote(day, note, sid);
    if (account.sessionId !== sid) return false;
    const next = { ...cloudReviewNotes.value };
    if (note.trim()) next[day] = note;
    else delete next[day];
    cloudReviewNotes.value = next;
    return true;
  }

  async function refreshInbox(day = localDate()) {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      inboxItems.value = [];
      todayReceivedCount.value = 0;
      return;
    }
    inboxLoading.value = true;
    inboxError.value = '';
    try {
      const data = await account.client.getEchoInbox(day, sid);
      if (account.sessionId !== sid) return;
      inboxItems.value = data.items ?? [];
      todayReceivedCount.value = data.todayReceivedCount ?? 0;
    } catch (e) {
      if (account.sessionId === sid) {
        inboxError.value = e instanceof Error ? e.message : '读取回响动态失败';
      }
    } finally {
      inboxLoading.value = false;
    }
  }

  watch(
    () => account.sessionId,
    (sid) => {
      cloudReviewNotes.value = {};
      inboxItems.value = [];
      todayReceivedCount.value = 0;
      inboxError.value = '';
      loadLastReadAt();
      if (sid && account.user) {
        void refreshReviewNotes();
        void refreshInbox(localDate());
      }
    },
    { immediate: true },
  );

  return {
    cloudReviewNotes,
    inboxItems,
    todayReceivedCount,
    inboxLoading,
    inboxError,
    unreadCount,
    refreshReviewNotes,
    saveCloudReviewNote,
    refreshInbox,
    markInboxRead,
  };
});
