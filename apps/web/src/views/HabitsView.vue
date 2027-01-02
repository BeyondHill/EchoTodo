<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import type { Habit, HabitColor, HabitFrequency, HabitStatus, Reward, RewardTargetKind } from '../domain/model.ts';
import type { PublicHabitCategory, PublicHabitSummary } from '../domain/hall.ts';
import { HALL_CATEGORIES } from '../domain/hall.ts';
import {
  HABIT_COLORS,
  HABIT_COLOR_HEX,
  checkInHabit,
  createHabit,
  dailyHabitSummary,
  deleteHabit,
  habitMonthCount,
  habitWeekCount,
  habitWeekGoal,
  isHabitCheckedOn,
  recentCheckinDays,
  upsertHabit,
} from '../domain/habits.ts';
import {
  deleteReward,
  featuredHabitReward,
  rewardProgress,
  unlockedRewardsCount,
} from '../domain/rewards.ts';
import { localDate } from '../domain/views.ts';
import { useAccount } from '../state/useAccount.ts';
import { useHabitHall } from '../state/useHabitHall.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from '../components/UiIcon.vue';
import HabitHallPanel from '../components/HabitHallPanel.vue';
import RewardBanner from '../components/RewardBanner.vue';
import RewardDialog from '../components/RewardDialog.vue';
import RedeemRewardDialog from '../components/RedeemRewardDialog.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import AnimatedSprout from '../components/AnimatedSprout.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const route = useRoute();
const router = useRouter();
const account = useAccount();
const hall = useHabitHall();
const store = useWorkspace();
const {
  tx,
  hallCategoryLabelsMap,
  habitColorLabelsMap,
  habitFrequencyLabelsMap,
  habitStatusLabelsMap,
  fmtHabitFrequencyCaption,
  fmtNextHabitMilestoneHint,
  fmtRewardProgress,
} = useWorkspaceI18n();
const nowTick = ref(Date.now());
let dayClock: ReturnType<typeof setInterval> | undefined;
const today = computed(() => localDate(new Date(nowTick.value)));
const activeTab = ref<'habits' | 'hall' | 'rewards'>(
  route.query.tab === 'rewards' ? 'rewards' : route.query.tab === 'hall' ? 'hall' : 'habits',
);
const filter = ref<'active' | 'inactive'>('active');

onMounted(() => {
  dayClock = setInterval(() => {
    nowTick.value = Date.now();
  }, 30000);
  if (account.user) {
    void hall.refreshMine(today.value);
  }
});
onUnmounted(() => {
  if (dayClock) clearInterval(dayClock);
});

watch(
  () => route.query.tab,
  (tab) => {
    if (tab === 'rewards') activeTab.value = 'rewards';
    else if (tab === 'hall') activeTab.value = 'hall';
    else activeTab.value = 'habits';
  },
);

function selectTab(tab: 'habits' | 'hall' | 'rewards') {
  activeTab.value = tab;
  void router.replace({
    path: route.path,
    query: tab === 'habits' ? {} : { tab },
  });
}

const allHabits = computed(() => store.state.habits ?? []);
const activeHabits = computed(() => allHabits.value.filter((h) => h.status === 'active'));
const inactiveHabits = computed(() => allHabits.value.filter((h) => h.status !== 'active'));
const visibleHabits = computed(() => (filter.value === 'active' ? activeHabits.value : inactiveHabits.value));

const allRewards = computed(() => store.state.rewards ?? []);
const unlockedRewards = computed(() =>
  allRewards.value.filter((r) => r.status === 'active' && rewardProgress(store.state, r).unlocked),
);
const pendingRewards = computed(() =>
  allRewards.value.filter((r) => r.status === 'active' && !rewardProgress(store.state, r).unlocked),
);
const redeemedRewards = computed(() =>
  allRewards.value
    .filter((r) => r.status === 'redeemed')
    .sort((a, b) => (b.redeemedOn ?? '').localeCompare(a.redeemedOn ?? '')),
);
const unlockedCount = computed(() => unlockedRewardsCount(store.state));

const summary = computed(() => {
  const local = dailyHabitSummary(store.state, today.value);
  const hallChecked = hall.myItems.filter((h) => h.checkedInToday).length;
  return { checked: local.checked + hallChecked, total: local.total + hall.myItems.length };
});
const totalCheckins = computed(
  () =>
    allHabits.value.reduce((sum, h) => sum + h.checkins.length, 0) +
    hall.myItems.reduce((sum, h) => sum + h.myTotalDays, 0),
);
const monthCheckins = computed(() =>
  allHabits.value.reduce((sum, h) => sum + habitMonthCount(h, today.value), 0),
);
const recentDays = computed(() => recentCheckinDays(today.value, 14));

const editorOpen = ref(false);
const editingHabit = ref<Habit | null>(null);
const draftTitle = ref('');
const draftNote = ref('');
const draftColor = ref<HabitColor>('ocean');
const draftFrequency = ref<HabitFrequency>('daily');
const draftWeeklyTarget = ref(3);
const draftStatus = ref<HabitStatus>('active');
const draftPublic = ref(false);
const draftCategory = ref<PublicHabitCategory>('morning');
const draftMaxMembers = ref<number>(50);
const formError = ref('');

const rewardDialogOpen = ref(false);
const editingReward = ref<Reward | null>(null);
const defaultRewardKind = ref<RewardTargetKind>('habit');
const defaultRewardTargetId = ref<string | null>(null);
const redeemingReward = ref<Reward | null>(null);

function openRewardDialog(options?: { reward?: Reward | null; kind?: RewardTargetKind; targetId?: string | null }) {
  editingReward.value = options?.reward ?? null;
  defaultRewardKind.value = options?.kind ?? (allHabits.value.length ? 'habit' : 'project');
  defaultRewardTargetId.value = options?.targetId ?? null;
  rewardDialogOpen.value = true;
}

async function removeRewardItem(reward: Reward) {
  if (store.saving) return;
  if (!window.confirm(tx(`确认删除心愿奖励「${reward.title}」？`, `Delete wish reward “${reward.title}”?`, `ご褒美「${reward.title}」を削除しますか？`, `소원 보상 「${reward.title}」을(를) 삭제할까요?`))) return;
  try {
    await store.mutate((state) => deleteReward(state, reward.id));
  } catch {
    /* store keeps visible error */
  }
}

function openEditor(habit?: Habit, asPublic = false) {
  editingHabit.value = habit ?? null;
  draftTitle.value = habit?.title ?? '';
  draftNote.value = habit?.note ?? '';
  draftColor.value = habit?.color ?? 'ocean';
  draftFrequency.value = habit?.frequency ?? 'daily';
  draftWeeklyTarget.value = habit?.weeklyTarget ?? 3;
  draftStatus.value = habit?.status ?? 'active';
  draftPublic.value = !habit && asPublic;
  draftCategory.value = 'morning';
  draftMaxMembers.value = 50;
  formError.value = '';
  editorOpen.value = true;
}

function closeEditor() {
  if (store.saving || hall.busy) return;
  editorOpen.value = false;
  editingHabit.value = null;
  formError.value = '';
}

async function saveHabit() {
  if (store.saving || hall.busy) return;
  formError.value = '';
  try {
    const base = editingHabit.value;
    if (!base && draftPublic.value) {
      if (!account.user) {
        formError.value = tx('发布到打卡大厅需要先登录云端账号', 'Sign in to your cloud account first to publish to Habit Hall', 'ハビットホールへの公開にはクラウドアカウントへのログインが必要です', '습관 홀에 공개하려면 먼저 클라우드 계정에 로그인해야 합니다');
        return;
      }
      const created = await hall.createHabit({
        title: draftTitle.value,
        note: draftNote.value,
        category: draftCategory.value,
        color: draftColor.value,
        visibility: 'public',
        maxMembers: draftMaxMembers.value,
        day: today.value,
      });
      if (!created) {
        formError.value = hall.error || tx('发布公开打卡失败，请稍后重试', 'Failed to publish routine. Please try again.', '公開習慣の作成に失敗しました。再試行してください', '공개 습관 등록에 실패했습니다. 잠시 후 다시 시도해 주세요');
        return;
      }
      editorOpen.value = false;
      selectTab('hall');
      return;
    }
    const habit: Habit = base
      ? {
          ...base,
          title: draftTitle.value,
          note: draftNote.value,
          color: draftColor.value,
          frequency: draftFrequency.value,
          weeklyTarget: draftWeeklyTarget.value,
          status: draftStatus.value,
        }
      : createHabit({
          title: draftTitle.value,
          note: draftNote.value,
          color: draftColor.value,
          frequency: draftFrequency.value,
          weeklyTarget: draftWeeklyTarget.value,
          status: 'active',
        });
    await store.mutate((state) => upsertHabit(state, habit));
    editorOpen.value = false;
    editingHabit.value = null;
  } catch (e) {
    formError.value = e instanceof Error ? e.message : tx('保存失败，请稍后重试', 'Failed to save. Please try again.', '保存に失敗しました。再試行してください', '저장에 실패했습니다. 다시 시도해 주세요');
  }
}

async function openHallHabitWall(item: PublicHabitSummary) {
  selectTab('hall');
  await hall.openDetail(item.id, today.value);
}

async function checkInToday(habit: Habit) {
  if (store.saving || habit.status !== 'active' || isHabitCheckedOn(habit, today.value)) return;
  try {
    await store.mutate((state) => checkInHabit(state, habit.id, today.value, today.value));
  } catch {
    /* store keeps visible error */
  }
}

async function setHabitStatus(habit: Habit, status: HabitStatus) {
  if (store.saving) return;
  try {
    await store.mutate((state) => upsertHabit(state, { ...habit, status }));
  } catch {
    /* store keeps visible error */
  }
}

async function removeHabit(habit: Habit) {
  if (store.saving) return;
  if (!window.confirm(tx(`确认删除「${habit.title}」及其 ${habit.checkins.length} 天打卡记录？`, `Delete “${habit.title}” and its ${habit.checkins.length} check-in days?`, `「${habit.title}」と ${habit.checkins.length} 日分の記録を削除しますか？`, `「${habit.title}」과(와) ${habit.checkins.length}일간의 인증 기록을 삭제할까요?`))) return;
  try {
    await store.mutate((state) => deleteHabit(state, habit.id));
  } catch {
    /* store keeps visible error */
  }
}
</script>

<template>
  <div class="sketch-workspace habits-page">
    <header class="page-heading">
      <div>
        <p class="eyebrow">{{ tx('念念不忘，必有回响', 'EVERY ACTION LEAVES AN ECHO', '日々の歩みに、やさしい響きを', '작은 실천마다 따뜻한 울림이') }}</p>
        <h1>{{ tx('打卡', 'Habits', '習慣チェック', '습관 인증') }}</h1>
        <p class="muted text-sm">{{ tx('个人习惯打卡、公开大厅共练与心愿奖励，只记录每次点亮。', 'Personal habits, public Habit Hall routines, and wish rewards — zero streak resets.', '個人の習慣、公開ホールでの共練、自分へのご褒美。途切れてもゼロに戻りません。', '개인 습관, 공개 습관 홀 함께하기, 소원 보상까지 — 중단해도 초기화되지 않습니다.') }}</p>
      </div>
      <div class="heading-actions">
        <button
          v-if="activeTab === 'habits'"
          class="button"
          :disabled="store.saving || hall.busy"
          @click="openEditor(undefined, false)"
        >
          <UiIcon name="plus" /><span>{{ tx('新建打卡', 'New Habit', '新しい習慣', '새 습관') }}</span>
        </button>
        <button
          v-else-if="activeTab === 'hall'"
          class="button"
          :disabled="hall.busy"
          @click="openEditor(undefined, true)"
        >
          <UiIcon name="plus" /><span>{{ tx('发起公开打卡', 'Publish to Hall', '公開習慣を作成', '공개 습관 만들기') }}</span>
        </button>
        <button
          v-else
          class="button"
          :disabled="store.saving"
          @click="openRewardDialog()"
        >
          <UiIcon name="plus" /><span>{{ tx('设定心愿奖励', 'New Wish Reward', 'ご褒美を設定', '소원 보상 설정') }}</span>
        </button>
      </div>
    </header>

    <div class="review-stats">
      <div><small>{{ tx('今日已打卡', 'Today', '今日の達成', '오늘 인증') }}</small><span><b>{{ summary.checked }}</b> / {{ summary.total }}</span></div>
      <div><small>{{ tx('本月回响', 'This Month', '今月の回数', '이번 달') }}</small><span><b>{{ monthCheckins }}</b></span></div>
      <div><small>{{ tx('累计打卡', 'Cumulative', '累計達成', '누적 인증') }}</small><span><b>{{ totalCheckins }}</b></span></div>
      <div>
        <small>{{ tx('心愿奖励', 'Rewards', 'ご褒美', '소원 보상') }}</small>
        <span v-if="unlockedCount"><b>{{ unlockedCount }}</b> {{ tx('待兑现', 'ready', '交換可能', '달성됨') }}</span>
        <span v-else><b>{{ redeemedRewards.length }}</b> {{ tx('已兑现', 'redeemed', '交換済み', '교환됨') }}</span>
      </div>
    </div>

    <div class="habits-main-tabs" role="tablist" aria-label="Habit tabs">
      <button
        type="button"
        role="tab"
        :aria-selected="activeTab === 'habits'"
        :class="{ active: activeTab === 'habits' }"
        @click="selectTab('habits')"
      >
        {{ tx('日常习惯', 'My Habits', 'マイ習慣', '일상 습관') }}（{{ allHabits.length }}）
      </button>
      <button
        type="button"
        role="tab"
        :aria-selected="activeTab === 'hall'"
        :class="{ active: activeTab === 'hall' }"
        @click="selectTab('hall')"
      >
        {{ tx('打卡大厅', 'Habit Hall', '公開ホール', '습관 홀') }}
        <span v-if="hall.myItems.length" class="tab-badge">{{ hall.myItems.length }}</span>
      </button>
      <button
        type="button"
        role="tab"
        :aria-selected="activeTab === 'rewards'"
        :class="{ active: activeTab === 'rewards' }"
        @click="selectTab('rewards')"
      >
        🎁 {{ tx('心愿奖励', 'Wish Rewards', 'ご褒美', '소원 보상') }}（{{ allRewards.length }}）
        <span v-if="unlockedCount" class="tab-badge">{{ unlockedCount }}</span>
      </button>
    </div>

    <HabitHallPanel v-if="activeTab === 'hall'" :day="today" @publish="openEditor(undefined, true)" />

    <template v-else-if="activeTab === 'habits'">
    <section v-if="hall.myItems.length" class="joined-hall-section">
      <header class="joined-hall-head">
        <h3>{{ tx(`我加入的大厅打卡（${hall.myItems.length}）`, `Joined Hall Routines (${hall.myItems.length})`, `参加中の公開習慣 (${hall.myItems.length})`, `참여 중인 홀 습관 (${hall.myItems.length})`) }}</h3>
        <button type="button" class="text-button" @click="selectTab('hall')">{{ tx('去大厅逛逛 →', 'Explore Hall →', 'ホールを見る →', '홀 둘러보기 →') }}</button>
      </header>
      <div class="joined-hall-list">
        <div
          v-for="item in hall.myItems"
          :key="item.id"
          class="joined-hall-row"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[item.color] ?? '#285e89' }"
        >
          <div class="joined-hall-info">
            <div class="joined-hall-title">
              <span class="habit-dot" aria-hidden="true"></span>
              <strong>{{ item.title }}</strong>
            </div>
            <small class="muted">{{ tx(`今日 ${item.checkedInTodayCount} / ${item.memberCount} 人点亮 · 坚持 ${item.myTotalDays} 天`, `${item.checkedInTodayCount}/${item.memberCount} lit today · ${item.myTotalDays} days total`, `今日 ${item.checkedInTodayCount}/${item.memberCount} 人達成 · 累計 ${item.myTotalDays} 日`, `오늘 ${item.checkedInTodayCount}/${item.memberCount}명 인증 · 누적 ${item.myTotalDays}일`) }}</small>
          </div>
          <div class="joined-hall-actions">
            <span v-if="item.checkedInToday" class="checkin-btn checked readonly">✓ {{ tx('已打卡', 'Checked in', '達成済み', '인증됨') }}</span>
            <button
              v-else
              type="button"
              class="checkin-btn"
              :disabled="hall.busy"
              @click="hall.checkIn(item.id, today)"
            >
              {{ tx('一键打卡', 'Check In', 'チェックイン', '원클릭 인증') }}
            </button>
            <button type="button" class="text-button" @click="openHallHabitWall(item)">{{ tx('点亮墙', 'Wall', 'ボード', '인증 보드') }}</button>
          </div>
        </div>
      </div>
    </section>
    <div class="habits-toolbar">
      <div class="switch-row" role="group" aria-label="Habit status">
        <button type="button" :aria-pressed="filter === 'active'" @click="filter = 'active'">
          {{ tx('进行中', 'Active', '進行中', '진행 중') }}（{{ activeHabits.length }}）
        </button>
        <button type="button" :aria-pressed="filter === 'inactive'" @click="filter = 'inactive'">
          {{ tx('暂歇与归档', 'Paused & Archived', '休止・アーカイブ', '일시중지 · 보관') }}（{{ inactiveHabits.length }}）
        </button>
      </div>
      <p class="muted habits-tip">{{ tx('不惩罚中断，只记录每次点亮；仅支持当天打卡，打卡后不可取消。', 'No streak penalties — every day you show up counts permanently.', '途切れてもリセットされません。当日の達成のみ記録されます。', '하루 쉬어도 초기화되지 않으며 매번 인증한 발자국만 차곡차곡 남습니다.') }}</p>
    </div>

    <section v-if="!visibleHabits.length" class="surface habits-empty">
      <AnimatedSprout :size="92" />
      <h2>{{ filter === 'active' ? tx('还没有进行中的习惯', 'No active habits yet', '進行中の習慣はまだありません', '진행 중인 습관이 없습니다') : tx('还没有暂歇或归档的习惯', 'No paused or archived habits', '休止中の習慣はありません', '보관된 습관이 없습니다') }}</h2>
      <p class="muted">
        {{
          filter === 'active'
            ? tx('建一件想坚持的小事，每天轻轻点一下，让点滴积累留下回响。', 'Pick one small daily ritual and tap once a day to watch your echoes grow.', '続けたい小さな習慣をひとつ作って、毎日気軽にタップしましょう。', '꾸준히 하고 싶은 작은 일 하나를 만들고 매일 가볍게 불을 밝혀 보세요.')
            : tx('需要放慢脚步时，可以把习惯设为暂歇，原有记录会完整保留。', 'Pause any habit when life gets busy; your history stays intact.', '休止にしてもこれまでの達成記録はすべて保持されます。', '잠시 쉬어갈 때 일시중지로 두어도 기존 기록은 그대로 보존됩니다.')
        }}
      </p>
      <button v-if="filter === 'active'" class="button mt-4" :disabled="store.saving" @click="openEditor()">
        <UiIcon name="plus" /><span>{{ tx('新建习惯', 'Create Habit', '新しい習慣を作成', '새 습관 만들기') }}</span>
      </button>
    </section>

    <div v-else class="habits-list">
      <article
        v-for="habit in visibleHabits"
        :key="habit.id"
        class="surface habit-card"
        :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
      >
        <header class="habit-card-head">
          <div class="habit-card-info">
            <div class="habit-title-row">
              <span class="habit-dot" aria-hidden="true"></span>
              <h2>{{ habit.title }}</h2>
              <span class="habit-tag">{{ fmtHabitFrequencyCaption(habit) }}</span>
              <span v-if="habit.status !== 'active'" class="habit-tag muted-tag">
                {{ habitStatusLabelsMap[habit.status] }}
              </span>
            </div>
            <p v-if="habit.note" class="muted habit-note">{{ habit.note }}</p>
          </div>
          <div class="habit-card-actions">
            <span
              v-if="habit.status === 'active' && isHabitCheckedOn(habit, today)"
              class="checkin-btn checked readonly"
            >
              {{ tx('✓ 今日已打卡', '✓ Checked in today', '✓ 今日達成済み', '✓ 오늘 인증 완료') }}
            </span>
            <button
              v-else-if="habit.status === 'active'"
              type="button"
              class="checkin-btn"
              :disabled="store.saving"
              @click="checkInToday(habit)"
            >
              <span>{{ tx('一键打卡', 'Check In', 'チェックイン', '원클릭 인증') }}</span>
            </button>
            <button
              type="button"
              class="text-button"
              :disabled="store.saving"
              @click="openRewardDialog({ kind: 'habit', targetId: habit.id })"
            >
              {{ tx('设奖励', 'Set Reward', 'ご褒美を設定', '보상 설정') }}
            </button>
            <button type="button" class="text-button" :disabled="store.saving" @click="openEditor(habit)">{{ tx('编辑', 'Edit', '編集', '편집') }}</button>
            <button
              v-if="habit.status === 'active'"
              type="button"
              class="text-button"
              :disabled="store.saving"
              @click="setHabitStatus(habit, 'paused')"
            >
              {{ tx('暂歇', 'Pause', '休止', '일시중지') }}
            </button>
            <button
              v-else
              type="button"
              class="text-button"
              :disabled="store.saving"
              @click="setHabitStatus(habit, 'active')"
            >
              {{ tx('恢复', 'Resume', '再開', '재개') }}
            </button>
            <button type="button" class="text-button danger-text" :disabled="store.saving" @click="removeHabit(habit)">
              {{ tx('删除', 'Delete', '削除', '삭제') }}
            </button>
          </div>
        </header>

        <div class="footprint-grid" role="group" :aria-label="tx(`${habit.title} 近14天打卡足迹`, `${habit.title} last 14 days`, `${habit.title} 直近14日間の足跡`, `${habit.title} 최근 14일 발자국`)">
          <template v-for="day in recentDays" :key="day">
            <button
              v-if="day === today && habit.status === 'active' && !isHabitCheckedOn(habit, day)"
              type="button"
              class="footprint-day today"
              :disabled="store.saving"
              :title="tx(`${day}（今天）· 未打卡（点击打卡）`, `${day} (Today) · Click to check in`, `${day}（今日）· クリックで達成`, `${day} (오늘) · 클릭하여 인증`)"
              @click="checkInToday(habit)"
            >
              <span class="footprint-box" aria-hidden="true"></span>
              <small>{{ Number(day.slice(8)) }}</small>
            </button>
            <div
              v-else
              class="footprint-day readonly"
              :class="{ checked: isHabitCheckedOn(habit, day), today: day === today }"
              :title="`${day}${day === today ? tx('（今天）', ' (Today)', '（今日）', ' (오늘)') : ''} · ${isHabitCheckedOn(habit, day) ? tx('已打卡', 'Checked in', '達成済み', '인증됨') : tx('未打卡（不支持补卡）', 'Not checked in (same-day only)', '未達成（過去日の補填不可）', '미인증 (당일 인증만 지원)')}`"
            >
              <span class="footprint-box" aria-hidden="true">{{ isHabitCheckedOn(habit, day) ? '✓' : '' }}</span>
              <small>{{ Number(day.slice(8)) }}</small>
            </div>
          </template>
        </div>

        <RewardBanner
          v-if="featuredHabitReward(store.state, habit.id)"
          :reward="featuredHabitReward(store.state, habit.id)!"
          :state="store.state"
          :saving="store.saving"
          editable
          @redeem="redeemingReward = $event"
          @edit="openRewardDialog({ reward: $event })"
        />

        <footer class="habit-metrics">
          <strong class="metric-accent">{{ tx(`累计回响 ${habit.checkins.length} 天`, `${habit.checkins.length} cumulative days`, `累計 ${habit.checkins.length} 日達成`, `누적 울림 ${habit.checkins.length}일`) }}</strong>
          <span>{{ tx(`本周 ${habitWeekCount(habit, today)} / ${habitWeekGoal(habit)} 天`, `This week ${habitWeekCount(habit, today)} / ${habitWeekGoal(habit)}d`, `今週 ${habitWeekCount(habit, today)} / ${habitWeekGoal(habit)} 日`, `이번 주 ${habitWeekCount(habit, today)} / ${habitWeekGoal(habit)}일`) }}</span>
          <span>{{ tx(`本月 ${habitMonthCount(habit, today)} 天`, `This month ${habitMonthCount(habit, today)}d`, `今月 ${habitMonthCount(habit, today)} 日`, `이번 달 ${habitMonthCount(habit, today)}일`) }}</span>
          <span>{{ fmtNextHabitMilestoneHint(habit.checkins.length) }}</span>
        </footer>
      </article>
    </div>
    </template>

    <template v-else>
      <section v-if="!allRewards.length" class="surface habits-empty">
        <img src="../assets/sprout.svg" width="52" height="52" alt="" aria-hidden="true" />
        <h2>{{ tx('还没有设定心愿奖励', 'No wish rewards yet', 'ご褒美はまだ設定されていません', '아직 설정된 소원 보상이 없습니다') }}</h2>
        <p class="muted">
          {{ tx('给坚持打卡的习惯或正在推进的项目，留一份达成后的小犒劳。进度会随真实打卡和项目完成自动解锁，兑现后收入回响纪念册。', 'Attach a small treat to a habit or project you care about. Progress unlocks automatically from real check-ins and completions, then rests in your Echo Milestones.', '続けている習慣やプロジェクトに、達成後の小さなご褒美を設定しましょう。実際の達成で自動的に解放され、交換すると記念帳に残ります。', '꾸준히 하는 습관이나 진행 중인 프로젝트에 작은 선물을 걸어 보세요. 실제 인증과 완료에 따라 자동으로 열리며 교환 후 기념첩에 보관됩니다.') }}
        </p>
        <button class="button mt-4" :disabled="store.saving" @click="openRewardDialog()">
          <UiIcon name="plus" /><span>{{ tx('设定第一个心愿奖励', 'Set Your First Wish Reward', '最初のご褒美を設定', '첫 소원 보상 설정하기') }}</span>
        </button>
      </section>

      <div v-else class="rewards-sections">
        <section v-if="unlockedRewards.length" class="reward-group">
          <header class="reward-group-head">
            <h2>{{ tx('✨ 待兑现', '✨ Ready to Redeem', '✨ 交換可能', '✨ 교환 가능') }} <small>{{ unlockedRewards.length }}</small></h2>
            <p class="muted">{{ tx('目标已真实达成，好好犒劳一下自己吧。', 'You’ve genuinely earned these — treat yourself!', '目標を達成しました。自分にご褒美を贈りましょう。', '목표를 달성했습니다. 나에게 기분 좋은 선물을 주세요.') }}</p>
          </header>
          <div class="rewards-list">
            <article v-for="reward in unlockedRewards" :key="reward.id" class="surface reward-card unlocked">
              <div class="reward-card-main">
                <div class="reward-card-title-row">
                  <span class="reward-kind-tag">{{ reward.targetKind === 'habit' ? tx('习惯打卡', 'Habit', '習慣チェック', '습관 인증') : tx('项目完成', 'Project', 'プロジェクト完了', '프로젝트 완료') }}</span>
                  <h3>{{ reward.title }}</h3>
                </div>
                <p class="muted reward-card-meta">
                  {{ tx(`关联「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`, `Linked to “${fmtRewardProgress(store.state, reward).targetName}” · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」 연결 · ${fmtRewardProgress(store.state, reward).label}`) }}
                </p>
                <p v-if="reward.note" class="muted reward-card-note">{{ reward.note }}</p>
              </div>
              <div class="reward-card-actions">
                <button
                  type="button"
                  class="reward-redeem-pill"
                  :disabled="store.saving"
                  @click="redeemingReward = reward"
                >
                  {{ tx('✨ 兑现奖励', '✨ Redeem', '✨ ご褒美を交換', '✨ 보상 교환') }}
                </button>
                <button
                  type="button"
                  class="text-button"
                  :disabled="store.saving"
                  @click="openRewardDialog({ reward })"
                >
                  {{ tx('编辑', 'Edit', '編集', '편집') }}
                </button>
              </div>
            </article>
          </div>
        </section>

        <section v-if="pendingRewards.length" class="reward-group">
          <header class="reward-group-head">
            <h2>{{ tx('🌱 正在蓄力', '🌱 In Progress', '🌱 積み重ね中', '🌱 차곡차곡 모으는 중') }} <small>{{ pendingRewards.length }}</small></h2>
            <p class="muted">{{ tx('每一次真实打卡和项目推进，都在靠近这份回响。', 'Every genuine check-in and completed step brings this wish closer.', '毎日の達成と前進が、このご褒美につながっています。', '매번의 진솔한 인증과 전진이 이 소원에 가까워집니다.') }}</p>
          </header>
          <div class="rewards-list">
            <article v-for="reward in pendingRewards" :key="reward.id" class="surface reward-card">
              <div class="reward-card-main">
                <div class="reward-card-title-row">
                  <span class="reward-kind-tag">{{ reward.targetKind === 'habit' ? tx('习惯打卡', 'Habit', '習慣チェック', '습관 인증') : tx('项目完成', 'Project', 'プロジェクト完了', '프로젝트 완료') }}</span>
                  <h3>{{ reward.title }}</h3>
                </div>
                <p class="muted reward-card-meta">
                  {{ tx(`关联「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`, `Linked to “${fmtRewardProgress(store.state, reward).targetName}” · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」 연결 · ${fmtRewardProgress(store.state, reward).label}`) }}
                </p>
                <div class="reward-progress-bar" aria-hidden="true">
                  <div
                    class="reward-progress-fill"
                    :style="{ width: `${Math.round(fmtRewardProgress(store.state, reward).ratio * 100)}%` }"
                  ></div>
                </div>
                <p v-if="reward.note" class="muted reward-card-note">{{ reward.note }}</p>
              </div>
              <div class="reward-card-actions">
                <button
                  type="button"
                  class="text-button"
                  :disabled="store.saving"
                  @click="openRewardDialog({ reward })"
                >
                  {{ tx('编辑', 'Edit', '編集', '편집') }}
                </button>
                <button
                  type="button"
                  class="text-button danger-text"
                  :disabled="store.saving"
                  @click="removeRewardItem(reward)"
                >
                  {{ tx('删除', 'Delete', '削除', '삭제') }}
                </button>
              </div>
            </article>
          </div>
        </section>

        <section v-if="redeemedRewards.length" class="reward-group">
          <header class="reward-group-head">
            <h2>{{ tx('🏅 已兑现的回响', '🏅 Redeemed Wishes', '🏅 交換済みのご褒美', '🏅 교환 완료된 울림') }} <small>{{ redeemedRewards.length }}</small></h2>
            <p class="muted">{{ tx('已自动收入每日回顾的「回响纪念册」。', 'Saved automatically to Echo Milestones in Daily Review.', '毎日の振り返りの「響きの記念帳」に保存されています。', '일일 회고의 「울림 기념첩」에 자동으로 보관되었습니다.') }}</p>
          </header>
          <div class="rewards-list">
            <article v-for="reward in redeemedRewards" :key="reward.id" class="surface reward-card redeemed">
              <div class="reward-card-main">
                <div class="reward-card-title-row">
                  <span class="reward-kind-tag redeemed-tag">{{ tx(`已兑现 · ${reward.redeemedOn}`, `Redeemed · ${reward.redeemedOn}`, `交換済み · ${reward.redeemedOn}`, `교환됨 · ${reward.redeemedOn}`) }}</span>
                  <h3>{{ reward.title }}</h3>
                </div>
                <p class="muted reward-card-meta">
                  {{ tx(`来自「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`, `From “${fmtRewardProgress(store.state, reward).targetName}” · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」より · ${fmtRewardProgress(store.state, reward).label}`, `「${fmtRewardProgress(store.state, reward).targetName}」 · ${fmtRewardProgress(store.state, reward).label}`) }}
                </p>
                <p v-if="reward.note" class="muted reward-card-note">“{{ reward.note }}”</p>
              </div>
              <div class="reward-card-actions">
                <button
                  type="button"
                  class="text-button danger-text"
                  :disabled="store.saving"
                  @click="removeRewardItem(reward)"
                >
                  {{ tx('删除', 'Delete', '削除', '삭제') }}
                </button>
              </div>
            </article>
          </div>
        </section>
      </div>
    </template>

    <div v-if="editorOpen" class="dialog-backdrop" @click.self="closeEditor">
      <div class="surface habit-dialog" role="dialog" aria-modal="true" :aria-label="editingHabit ? tx('编辑习惯', 'Edit Habit', '習慣を編集', '습관 편집') : tx('新建习惯', 'New Habit', '新しい習慣', '새 습관')">
        <header class="habit-dialog-head">
          <div>
            <p class="eyebrow">{{ tx('日常小习惯', 'DAILY RITUAL', '日々の小さな習慣', '일상의 작은 습관') }}</p>
            <h2>{{ editingHabit ? tx('编辑习惯', 'Edit Habit', '習慣を編集', '습관 편집') : tx('新建习惯', 'New Habit', '新しい習慣', '새 습관') }}</h2>
          </div>
          <button type="button" class="plain-icon" :aria-label="tx('关闭', 'Close', '閉じる', '닫기')" @click="closeEditor">
            <UiIcon name="close" />
          </button>
        </header>

        <form class="habit-form" @submit.prevent="saveHabit">
          <label class="field">
            <span>{{ tx('习惯名称', 'Habit Name', '習慣の名前', '습관 이름') }}</span>
            <input
              v-model="draftTitle"
              type="text"
              maxlength="100"
              :placeholder="tx('例如：早起喝一杯温水、阅读 15 分钟', 'e.g., Morning glass of warm water, Read 15 minutes', '例：朝起きたら白湯を飲む、15分読書する', '예: 아침 미지근한 물 한 잔, 독서 15분')"
              :disabled="store.saving"
              required
            />
          </label>
          <label class="field">
            <span>{{ tx('一句初心（可选）', 'Gentle Intention (optional)', 'ひとことメモ（任意）', '다짐 한 줄 (선택)') }}</span>
            <textarea
              v-model="draftNote"
              rows="2"
              maxlength="500"
              :placeholder="tx('写一句温柔提醒自己的话', 'A gentle reminder for yourself…', '自分へのやさしいひとことを書き留めましょう', '나에게 건네는 다정한 한마디를 적어 보세요')"
              :disabled="store.saving"
            ></textarea>
          </label>

          <div class="field">
            <span>{{ tx('手帐色标', 'Journal Color', 'テーマカラー', '다이어리 색상') }}</span>
            <div class="color-swatches">
              <button
                v-for="color in HABIT_COLORS"
                :key="color"
                type="button"
                class="color-chip"
                :class="{ selected: draftColor === color }"
                :style="{ '--chip-color': HABIT_COLOR_HEX[color] }"
                :disabled="store.saving"
                @click="draftColor = color"
              >
                <i aria-hidden="true"></i>{{ habitColorLabelsMap[color] }}
              </button>
            </div>
          </div>

          <div v-if="!editingHabit" class="field">
            <span>{{ tx('可见范围', 'Visibility', '公開範囲', '공개 범위') }}</span>
            <div class="switch-row">
              <button
                type="button"
                :aria-pressed="!draftPublic"
                :disabled="store.saving || hall.busy"
                @click="draftPublic = false"
              >
                {{ tx('仅自己打卡（私密）', 'Personal Only (Private)', '自分のみ（非公開）', '나만 인증 (비공개)') }}
              </button>
              <button
                type="button"
                :aria-pressed="draftPublic"
                :disabled="store.saving || hall.busy"
                @click="draftPublic = true"
              >
                {{ tx('公开到打卡大厅（大家一起做）', 'Publish to Habit Hall (Together)', '公開ホールで仲間と続ける', '습관 홀에 공개 (함께하기)') }}
              </button>
            </div>
            <small v-if="draftPublic && !account.user" class="muted">
              {{ tx('需要登录云端账号才能发布到打卡大厅，可先前往 ', 'Sign in to publish to Habit Hall — visit ', 'ホールへの公開にはログインが必要です。先に ', '습관 홀에 공개하려면 클라우드 계정 로그인이 필요합니다. 먼저 ') }}<RouterLink to="/settings" class="text-button">{{ tx('设置与账号', 'Settings & Account', '設定とアカウント', '설정 및 계정') }}</RouterLink>{{ tx(' 登录。', ' first.', ' からログインしてください。', '에서 로그인해 주세요.') }}
            </small>
          </div>

          <template v-if="!editingHabit && draftPublic">
            <div class="field">
              <span>{{ tx('大厅分类', 'Hall Category', 'ホールのカテゴリ', '홀 카테고리') }}</span>
              <div class="target-days">
                <button
                  v-for="cat in HALL_CATEGORIES"
                  :key="cat"
                  type="button"
                  class="target-chip"
                  :class="{ selected: draftCategory === cat }"
                  :disabled="hall.busy"
                  @click="draftCategory = cat"
                >
                  {{ hallCategoryLabelsMap[cat] }}
                </button>
              </div>
            </div>
            <div class="field">
              <span>{{ tx('人数上限', 'Member Limit', '定員', '정원 제한') }}</span>
              <div class="switch-row">
                <button type="button" :aria-pressed="draftMaxMembers === 50" :disabled="hall.busy" @click="draftMaxMembers = 50">{{ tx('50 人', '50', '50 人', '50명') }}</button>
                <button type="button" :aria-pressed="draftMaxMembers === 100" :disabled="hall.busy" @click="draftMaxMembers = 100">{{ tx('100 人', '100', '100 人', '100명') }}</button>
                <button type="button" :aria-pressed="draftMaxMembers === 0" :disabled="hall.busy" @click="draftMaxMembers = 0">{{ tx('不限人数', 'Unlimited', '上限なし', '인원 무제한') }}</button>
              </div>
            </div>
          </template>

          <div v-if="!draftPublic" class="field">
            <span>{{ tx('打卡节奏', 'Cadence', 'ペース', '인증 빈도') }}</span>
            <div class="switch-row">
              <button
                v-for="(label, freq) in habitFrequencyLabelsMap"
                :key="freq"
                type="button"
                :aria-pressed="draftFrequency === freq"
                :disabled="store.saving"
                @click="draftFrequency = freq as HabitFrequency"
              >
                {{ label }}
              </button>
            </div>
          </div>

          <div v-if="!draftPublic && draftFrequency === 'weekly'" class="field">
            <span>{{ tx('每周目标天数', 'Weekly Goal (Days)', '週の目標日数', '주간 목표 일수') }}</span>
            <div class="target-days">
              <button
                v-for="n in 7"
                :key="n"
                type="button"
                class="target-chip"
                :class="{ selected: draftWeeklyTarget === n }"
                :disabled="store.saving"
                @click="draftWeeklyTarget = n"
              >
                {{ tx(`${n} 天`, `${n}d`, `${n}日`, `${n}일`) }}
              </button>
            </div>
          </div>

          <div v-if="editingHabit" class="field">
            <span>{{ tx('状态', 'Status', '状態', '상태') }}</span>
            <div class="switch-row">
              <button
                v-for="(label, status) in habitStatusLabelsMap"
                :key="status"
                type="button"
                :aria-pressed="draftStatus === status"
                :disabled="store.saving"
                @click="draftStatus = status as HabitStatus"
              >
                {{ label }}
              </button>
            </div>
          </div>

          <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>

          <div class="habit-dialog-actions">
            <button type="button" class="button secondary" :disabled="store.saving || hall.busy" @click="closeEditor">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="store.saving || hall.busy">
              {{ store.saving || hall.busy ? tx('保存中…', 'Saving…', '保存中…', '저장 중…') : !editingHabit && draftPublic ? tx('发布到打卡大厅', 'Publish to Habit Hall', '公開ホールに投稿', '습관 홀에 게시') : tx('保存', 'Save', '保存', '저장') }}
            </button>
          </div>
        </form>
      </div>
    </div>

    <RewardDialog
      v-if="rewardDialogOpen"
      :reward="editingReward"
      :default-target-kind="defaultRewardKind"
      :default-target-id="defaultRewardTargetId"
      @close="rewardDialogOpen = false"
      @saved="rewardDialogOpen = false"
    />

    <RedeemRewardDialog
      v-if="redeemingReward"
      :reward="redeemingReward"
      @close="redeemingReward = null"
      @redeemed="redeemingReward = null"
    />
    <BottomHorizonScene scene="habits" position="center 55%" :height="225" />
  </div>
</template>

<style scoped>
.habits-main-tabs {
  display: inline-flex;
  gap: 6px;
  padding: 4px;
  border-radius: 12px;
  background: var(--surface);
  border: 1px solid var(--line);
  margin: 18px 0 4px;
}
.joined-hall-section {
  margin: 12px 0 12px;
}
.joined-hall-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 8px;
}
.joined-hall-head h3 {
  margin: 0;
  font-size: 13px;
  font-weight: 600;
  color: var(--muted);
}
.joined-hall-list {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
}
.joined-hall-row {
  display: inline-flex;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  max-width: 380px;
  padding: 9px 13px;
  border-radius: 12px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
}
.joined-hall-info {
  display: grid;
  gap: 2px;
  min-width: 0;
  font-size: 13px;
}
.joined-hall-title {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  min-width: 0;
}
.joined-hall-title strong {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.joined-hall-actions {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  flex: none;
}
.habits-main-tabs button {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 7px 14px;
  border: 0;
  border-radius: 9px;
  background: transparent;
  color: var(--muted);
  font: inherit;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
}
.habits-main-tabs button.active {
  background: var(--accent-soft);
  color: var(--accent);
}
.tab-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 18px;
  height: 18px;
  padding: 0 5px;
  border-radius: 999px;
  background: #b57f24;
  color: #fff;
  font-size: 11px;
  font-weight: 700;
}
.rewards-sections {
  display: grid;
  gap: 22px;
  margin-top: 16px;
}
.reward-group {
  display: grid;
  gap: 12px;
}
.reward-group-head h2 {
  margin: 0;
  font-family: var(--font-journal);
  font-size: 18px;
}
.reward-group-head h2 small {
  margin-left: 4px;
  font-size: 13px;
  color: var(--muted);
  font-weight: 400;
}
.reward-group-head p {
  margin: 4px 0 0;
  font-size: 12px;
}
.rewards-list {
  display: grid;
  gap: 12px;
}
.reward-card {
  padding: 16px 18px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 14px;
}
.reward-card.unlocked {
  border-color: color-mix(in srgb, #b57f24 52%, var(--line));
  background: color-mix(in srgb, #f5c96b 12%, var(--surface));
}
.reward-card.redeemed {
  opacity: 0.92;
}
.reward-card-main {
  flex: 1 1 260px;
  min-width: 0;
  display: grid;
  gap: 6px;
}
.reward-card-title-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
.reward-card-title-row h3 {
  margin: 0;
  font-family: var(--font-journal);
  font-size: 17px;
}
.reward-kind-tag {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, #b57f24 15%, transparent);
  color: color-mix(in srgb, #9d6a14 82%, var(--ink));
}
.reward-kind-tag.redeemed-tag {
  background: color-mix(in srgb, #4d7c60 15%, transparent);
  color: color-mix(in srgb, #4d7c60 85%, var(--ink));
}
.reward-card-meta,
.reward-card-note {
  margin: 0;
  font-size: 12px;
}
.reward-progress-bar {
  height: 6px;
  max-width: 320px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  overflow: hidden;
}
.reward-progress-fill {
  height: 100%;
  border-radius: 999px;
  background: #c58a24;
  transition: width 0.2s ease;
}
.reward-card-actions {
  display: inline-flex;
  align-items: center;
  gap: 10px;
}
.reward-redeem-pill {
  padding: 7px 14px;
  border-radius: 999px;
  border: 1px solid #b57f24;
  background: #b57f24;
  color: #fff;
  font: inherit;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
}
.habits-toolbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 12px;
  margin: 18px 0 16px;
}
.habits-tip {
  margin: 0;
  font-size: 12px;
}
.habits-empty {
  padding: 40px 24px;
  text-align: center;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
}
.habits-empty h2 {
  margin: 6px 0 0;
  font-family: var(--font-journal);
  font-size: 19px;
}
.habits-empty p {
  margin: 0;
  max-width: 420px;
}
.habits-list {
  display: grid;
  gap: 14px;
}
.habit-card {
  padding: 18px 20px;
  display: grid;
  gap: 14px;
}
.habit-card-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 14px;
  flex-wrap: wrap;
}
.habit-card-info {
  min-width: 0;
  flex: 1 1 260px;
}
.habit-title-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
.habit-title-row h2 {
  margin: 0;
  font-family: var(--font-journal);
  font-size: 19px;
}
.habit-dot {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--habit-accent);
  flex: none;
}
.habit-tag {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
}
.habit-tag.muted-tag {
  background: var(--page);
  color: var(--muted);
}
.habit-note {
  margin: 6px 0 0 18px;
  font-size: 13px;
}
.habit-card-actions {
  display: inline-flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
}
.checkin-btn {
  padding: 8px 16px;
  border-radius: 999px;
  border: 1px solid var(--habit-accent);
  background: var(--habit-accent);
  color: #fff;
  font: inherit;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
  transition: transform .12s ease, background-color .15s ease, color .15s ease;
}
.checkin-btn:hover:not(:disabled) {
  transform: translateY(-1px);
}
.checkin-btn.checked {
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
}
.checkin-btn.readonly {
  cursor: default;
}
.checkin-btn.readonly:hover {
  transform: none;
}
.danger-text {
  color: var(--danger, #b84239);
}
.footprint-grid {
  display: grid;
  grid-template-columns: repeat(14, minmax(0, 1fr));
  gap: 6px;
}
.footprint-day {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  padding: 4px 2px;
  border: 0;
  background: transparent;
  cursor: pointer;
  color: var(--muted);
  font: inherit;
}
.footprint-day.readonly {
  cursor: default;
}
.footprint-box {
  width: 24px;
  height: 24px;
  border-radius: 7px;
  border: 1px solid var(--line);
  background: var(--page);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-size: 12px;
  font-weight: 700;
  color: #fff;
  transition: background-color .15s ease, border-color .15s ease;
}
.footprint-day.today .footprint-box {
  border-color: var(--habit-accent);
  border-width: 1.8px;
}
.footprint-day.today small {
  color: var(--habit-accent);
  font-weight: 700;
}
.footprint-day.checked .footprint-box {
  background: var(--habit-accent);
  border-color: var(--habit-accent);
}
.footprint-day small {
  font-size: 10px;
  font-variant-numeric: tabular-nums;
}
.habit-metrics {
  display: flex;
  flex-wrap: wrap;
  gap: 16px;
  padding-top: 10px;
  border-top: 1px dashed var(--line);
  font-size: 12px;
  color: var(--muted);
}
.metric-accent {
  color: var(--habit-accent);
}
.dialog-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(20, 32, 48, 0.32);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 20px;
  z-index: 60;
}
.habit-dialog {
  width: min(480px, 100%);
  max-height: 90vh;
  overflow: auto;
  padding: 22px 24px;
}
.habit-dialog-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  margin-bottom: 16px;
}
.habit-dialog-head h2 {
  margin: 4px 0 0;
  font-family: var(--font-journal);
  font-size: 21px;
}
.habit-form {
  display: grid;
  gap: 14px;
}
.color-swatches,
.target-days {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.color-chip,
.target-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.color-chip i {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--chip-color);
}
.color-chip.selected {
  border-color: var(--chip-color);
  background: color-mix(in srgb, var(--chip-color) 14%, transparent);
  color: var(--chip-color);
  font-weight: 600;
}
.target-chip.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.habit-dialog-actions {
  display: flex;
  justify-content: flex-end;
  gap: 10px;
  margin-top: 6px;
}
@media (max-width: 680px) {
  .footprint-grid {
    grid-template-columns: repeat(7, minmax(0, 1fr));
  }
}
</style>
