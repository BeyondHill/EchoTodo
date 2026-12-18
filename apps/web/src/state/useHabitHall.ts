import { defineStore } from 'pinia';
import { ref, shallowRef, watch } from 'vue';
import type {
  PublicHabitCategory,
  PublicHabitDetail,
  PublicHabitSummary,
  PublicHabitVisibility,
} from '../domain/hall.ts';
import { localDate } from '../domain/views.ts';
import { useAccount } from './useAccount.ts';

export const useHabitHall = defineStore('habitHall', () => {
  const account = useAccount();
  const hallItems = shallowRef<PublicHabitSummary[]>([]);
  const myItems = shallowRef<PublicHabitSummary[]>([]);
  const activeDetail = shallowRef<PublicHabitDetail | null>(null);
  const loading = ref(false);
  const busy = ref(false);
  const error = ref('');
  const notice = ref('');

  function clearUserState() {
    myItems.value = [];
    activeDetail.value = null;
    error.value = '';
    notice.value = '';
  }

  watch(
    () => account.sessionId,
    (sid) => {
      clearUserState();
      if (sid && account.user) {
        void refreshMine(localDate());
      }
    },
  );

  function syncSummary(summary: PublicHabitSummary) {
    if (summary.visibility === 'public') {
      const exists = hallItems.value.some((h) => h.id === summary.id);
      hallItems.value = exists
        ? hallItems.value.map((h) => (h.id === summary.id ? summary : h))
        : [summary, ...hallItems.value];
    } else {
      hallItems.value = hallItems.value.filter((h) => h.id !== summary.id);
    }

    if (summary.joined) {
      const existsMine = myItems.value.some((h) => h.id === summary.id);
      myItems.value = existsMine
        ? myItems.value.map((h) => (h.id === summary.id ? summary : h))
        : [summary, ...myItems.value];
    } else {
      myItems.value = myItems.value.filter((h) => h.id !== summary.id);
    }
  }

  function msg(err: unknown, fallback: string): string {
    return err instanceof Error ? err.message : fallback;
  }

  async function refreshHall(options?: { day?: string; category?: string; q?: string; sort?: 'active' | 'members' | 'newest'; joined?: boolean }) {
    loading.value = true;
    error.value = '';
    try {
      const items = await account.client.listHabitHall({
        day: options?.day ?? localDate(),
        category: options?.category,
        q: options?.q,
        sort: options?.sort,
        joined: options?.joined,
      });
      hallItems.value = items;
    } catch (e) {
      error.value = msg(e, '读取打卡大厅失败');
    } finally {
      loading.value = false;
    }
  }

  async function refreshMine(day = localDate()) {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      myItems.value = [];
      return;
    }
    try {
      const items = await account.client.listMyHallHabits(day, sid);
      if (account.sessionId !== sid) return;
      myItems.value = items;
    } catch {
      /* keep Habits / Today page responsive */
    }
  }

  async function openDetail(habitId: string, day = localDate()) {
    busy.value = true;
    error.value = '';
    try {
      const detail = await account.client.getHabitHallDetail(habitId, day);
      activeDetail.value = detail;
      syncSummary(detail.habit);
      return detail;
    } catch (e) {
      error.value = msg(e, '读取打卡详情失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  function closeDetail() {
    activeDetail.value = null;
  }

  async function createHabit(input: {
    title: string;
    note?: string;
    category?: PublicHabitCategory;
    color?: string;
    visibility?: PublicHabitVisibility;
    maxMembers?: number;
    day?: string;
  }) {
    const sid = account.sessionId;
    if (!sid) {
      error.value = '请先登录云端账号后再发布到打卡大厅';
      return null;
    }
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      const detail = await account.client.createHallHabit(
        { ...input, day: input.day ?? localDate() },
        sid,
      );
      syncSummary(detail.habit);
      notice.value = detail.habit.visibility === 'public' ? '已发布到打卡大厅，大家可以直接加入啦' : '已创建为不公开打卡';
      return detail;
    } catch (e) {
      error.value = msg(e, '发布公开打卡失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  async function updateHabit(
    habitId: string,
    input: {
      title?: string;
      note?: string;
      category?: PublicHabitCategory;
      color?: string;
      visibility?: PublicHabitVisibility;
      maxMembers?: number;
      day?: string;
    },
  ) {
    const sid = account.sessionId;
    if (!sid) return null;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      const detail = await account.client.updateHallHabit(
        habitId,
        { ...input, day: input.day ?? localDate() },
        sid,
      );
      syncSummary(detail.habit);
      if (activeDetail.value?.habit.id === habitId) activeDetail.value = detail;
      notice.value = input.visibility === 'private' ? '已设为不公开（大厅不再展示）' : input.visibility === 'public' ? '已公开到打卡大厅' : '已更新打卡设置';
      return detail;
    } catch (e) {
      error.value = msg(e, '更新公开打卡失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  async function deleteHabit(habitId: string) {
    const sid = account.sessionId;
    if (!sid) return false;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      await account.client.deleteHallHabit(habitId, sid);
      hallItems.value = hallItems.value.filter((h) => h.id !== habitId);
      myItems.value = myItems.value.filter((h) => h.id !== habitId);
      if (activeDetail.value?.habit.id === habitId) activeDetail.value = null;
      notice.value = '已删除该公开打卡';
      return true;
    } catch (e) {
      error.value = msg(e, '删除失败');
      return false;
    } finally {
      busy.value = false;
    }
  }

  async function joinHabit(habitId: string, day = localDate()) {
    const sid = account.sessionId;
    if (!sid) {
      error.value = '请先登录云端账号再加入公开打卡';
      return null;
    }
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      const detail = await account.client.joinHallHabit(habitId, day, sid);
      syncSummary(detail.habit);
      if (activeDetail.value?.habit.id === habitId) activeDetail.value = detail;
      notice.value = `已加入「${detail.habit.title}」，现在可以每天一起打卡啦`;
      return detail;
    } catch (e) {
      error.value = msg(e, '加入失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  async function leaveHabit(habitId: string) {
    const sid = account.sessionId;
    if (!sid) return false;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      await account.client.leaveHallHabit(habitId, sid);
      myItems.value = myItems.value.filter((h) => h.id !== habitId);
      hallItems.value = hallItems.value.map((h) =>
        h.id === habitId
          ? { ...h, joined: false, myRole: '', memberCount: Math.max(0, h.memberCount - 1) }
          : h,
      );
      if (activeDetail.value?.habit.id === habitId) activeDetail.value = null;
      notice.value = '已退出该打卡';
      return true;
    } catch (e) {
      error.value = msg(e, '退出失败');
      return false;
    } finally {
      busy.value = false;
    }
  }

  async function checkIn(habitId: string, day = localDate()) {
    const sid = account.sessionId;
    if (!sid) {
      error.value = '请先登录云端账号';
      return null;
    }
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      const detail = await account.client.checkInHallHabit(habitId, day, sid);
      syncSummary(detail.habit);
      if (activeDetail.value?.habit.id === habitId) activeDetail.value = detail;
      notice.value = `已点亮今日「${detail.habit.title}」`;
      return detail;
    } catch (e) {
      error.value = msg(e, '打卡失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  async function echoParticipant(habitId: string, targetUserId: number, day = localDate()) {
    const sid = account.sessionId;
    if (!sid) return null;
    busy.value = true;
    error.value = '';
    try {
      const detail = await account.client.echoHallHabitCheckin(habitId, { targetUserId, day }, sid);
      syncSummary(detail.habit);
      activeDetail.value = detail;
      return detail;
    } catch (e) {
      error.value = msg(e, '送出回响失败');
      return null;
    } finally {
      busy.value = false;
    }
  }

  return {
    hallItems,
    myItems,
    activeDetail,
    loading,
    busy,
    error,
    notice,
    refreshHall,
    refreshMine,
    openDetail,
    closeDetail,
    createHabit,
    updateHabit,
    deleteHabit,
    joinHabit,
    leaveHabit,
    checkIn,
    echoParticipant,
  };
});
