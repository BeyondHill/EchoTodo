<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { HABIT_COLOR_HEX } from '../domain/habits.ts';
import { shiftDay } from '../domain/planner.ts';
import {
  HALL_CATEGORIES,
  isHallHabitFull,
} from '../domain/hall.ts';
import type { PublicHabitCategory, PublicHabitSummary } from '../domain/hall.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useAccount } from '../state/useAccount.ts';
import { useHabitHall } from '../state/useHabitHall.ts';
import AnimatedSprout from './AnimatedSprout.vue';
import UiIcon from './UiIcon.vue';

const props = defineProps<{
  day: string;
}>();

const emit = defineEmits<{
  publish: [];
}>();

const router = useRouter();
const account = useAccount();
const hall = useHabitHall();
const { tx, hallCategoryLabelsMap, fmtHallCapacity, fmtHallDisplayName, fmtClock } = useWorkspaceI18n();

const category = ref<string>('');
const sortBy = ref<'active' | 'members' | 'newest'>('active');
const joinedOnly = ref(false);
const query = ref('');
const editingOwnerHabit = ref(false);
const editTitle = ref('');
const editNote = ref('');
const editCategory = ref<PublicHabitCategory>('life');
const editColor = ref('ocean');
const editMaxMembers = ref(50);
let searchTimer: ReturnType<typeof setTimeout> | undefined;

const colorOptions = computed(() => [
  { key: 'ocean', label: tx('海风蓝', 'Sea Breeze Blue', 'シーブルー', '해풍 블루') },
  { key: 'amber', label: tx('暖光琥珀', 'Warm Amber', 'アンバー', '웜 앰버') },
  { key: 'terracotta', label: tx('陶土暖红', 'Terracotta', 'テラコッタ', '테라코타') },
  { key: 'sage', label: tx('松叶绿', 'Pine Sage', 'セージグリーン', '솔잎 그린') },
  { key: 'lavender', label: tx('晚风紫', 'Evening Lavender', 'ラベンダー', '이브닝 라벤더') },
]);

const last14Days = computed(() => {
  const days: string[] = [];
  for (let i = 13; i >= 0; i--) {
    days.push(shiftDay(props.day, -i));
  }
  return days;
});

const myCheckinSet = computed(() => new Set(hall.activeDetail?.myRecentCheckins ?? []));

async function reload() {
  await hall.refreshHall({
    day: props.day,
    category: category.value,
    q: query.value,
    sort: sortBy.value,
    joined: joinedOnly.value,
  });
  if (account.user) {
    await hall.refreshMine(props.day);
  }
}

onMounted(() => {
  void reload();
});

watch([category, sortBy, joinedOnly], () => {
  void hall.refreshHall({
    day: props.day,
    category: category.value,
    q: query.value,
    sort: sortBy.value,
    joined: joinedOnly.value,
  });
});

watch(
  () => hall.activeDetail?.habit.id,
  () => {
    editingOwnerHabit.value = false;
  },
);

function startOwnerEdit(item: PublicHabitSummary) {
  editTitle.value = item.title;
  editNote.value = item.note;
  editCategory.value = (item.category as PublicHabitCategory) || 'other';
  editColor.value = item.color || 'ocean';
  editMaxMembers.value = item.maxMembers;
  editingOwnerHabit.value = true;
}

async function saveOwnerEdit(item: PublicHabitSummary) {
  if (!editTitle.value.trim()) return;
  const updated = await hall.updateHabit(item.id, {
    title: editTitle.value.trim(),
    note: editNote.value.trim(),
    category: editCategory.value,
    color: editColor.value,
    maxMembers: editMaxMembers.value,
    day: props.day,
  });
  if (updated) {
    editingOwnerHabit.value = false;
  }
}

function onSearchInput() {
  clearTimeout(searchTimer);
  searchTimer = setTimeout(() => {
    void hall.refreshHall({
      day: props.day,
      category: category.value,
      q: query.value,
      sort: sortBy.value,
      joined: joinedOnly.value,
    });
  }, 260);
}

function goLogin() {
  void router.push('/settings');
}

async function handleJoin(item: PublicHabitSummary) {
  if (!account.user) {
    goLogin();
    return;
  }
  await hall.joinHabit(item.id, props.day);
}

async function handleCheckIn(item: PublicHabitSummary) {
  if (!account.user) {
    goLogin();
    return;
  }
  await hall.checkIn(item.id, props.day);
}

async function handleLeave(item: PublicHabitSummary) {
  if (!window.confirm(tx(`确认退出「${item.title}」？`, `Leave “${item.title}”?`, `「${item.title}」から退出しますか？`, `「${item.title}」에서 나가시겠습니까?`))) return;
  await hall.leaveHabit(item.id);
}

async function handleToggleVisibility(item: PublicHabitSummary) {
  const next = item.visibility === 'public' ? 'private' : 'public';
  await hall.updateHabit(item.id, { visibility: next, day: props.day });
}

async function handleDelete(item: PublicHabitSummary) {
  if (!window.confirm(tx(`确认删除公开打卡「${item.title}」？所有成员将不再看到此打卡。`, `Delete public habit “${item.title}”? It will no longer appear for any member.`, `公開習慣「${item.title}」を削除しますか？すべてのメンバーに表示されなくなります。`, `공개 습관 「${item.title}」을(를) 삭제할까요? 모든 멤버에게 더 이상 표시되지 않습니다.`))) return;
  await hall.deleteHabit(item.id);
}

function formatTime(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return fmtClock(d.getTime());
}
</script>

<template>
  <div class="hall-panel">
    <div class="hall-toolbar">
      <div class="hall-cats" role="tablist" :aria-label="tx('打卡大厅分类', 'Habit Hall categories', '公開ホールのカテゴリ', '습관 홀 카테고리')">
        <button
          type="button"
          class="cat-pill"
          :class="{ active: category === '' }"
          @click="category = ''"
        >
          {{ tx('全部', 'All', 'すべて', '전체') }}
        </button>
        <button
          v-for="cat in HALL_CATEGORIES"
          :key="cat"
          type="button"
          class="cat-pill"
          :class="{ active: category === cat }"
          @click="category = cat"
        >
          {{ hallCategoryLabelsMap[cat] }}
        </button>
      </div>
      <div class="hall-search-row">
        <input
          v-model="query"
          type="search"
          class="hall-search"
          maxlength="60"
          :placeholder="tx('搜索公开打卡，例如：早起、背单词、跑步…', 'Search public routines, e.g. early rise, vocabulary, jogging…', '公開習慣を検索（例：早起き、英単語、ランニング…）', '공개 습관 검색 (예: 아침 기상, 영단어, 러닝…)')"
          @input="onSearchInput"
        />
        <button type="button" class="button secondary" :disabled="hall.loading" @click="reload">
          {{ tx('刷新', 'Refresh', '更新', '새로고침') }}
        </button>
      </div>
    </div>

    <div class="hall-subbar">
      <div class="hall-sort-pills" role="group" :aria-label="tx('排序方式', 'Sort by', '並び替え', '정렬 기준')">
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'active' }" @click="sortBy = 'active'">{{ tx('今日活跃', 'Active Today', '今日の達成順', '오늘 활발한 순') }}</button>
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'members' }" @click="sortBy = 'members'">{{ tx('参与最多', 'Most Members', '参加者順', '참여자 많은 순') }}</button>
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'newest' }" @click="sortBy = 'newest'">{{ tx('最新发布', 'Newest', '新着順', '최신 등록 순') }}</button>
      </div>
      <label v-if="account.user" class="hall-joined-toggle">
        <input v-model="joinedOnly" type="checkbox" />
        <span>{{ tx('只看我已加入', 'Joined only', '参加中のみ', '내가 참여한 습관만') }}</span>
      </label>
    </div>

    <div v-if="!account.user" class="hall-guest-tip">
      <span>{{ tx('当前以游客身份浏览大厅；登录后即可一键加入公开打卡，或把自己的打卡发布到大厅一起坚持。', 'Browsing Habit Hall as a guest — sign in to join public routines in one click or publish your own.', 'ゲストとしてホールを閲覧中です。ログインすると公開習慣への参加や作成ができます。', '현재 게스트로 습관 홀을 둘러보고 있습니다. 로그인하면 원클릭으로 참여하거나 직접 공개 습관을 만들 수 있습니다.') }}</span>
      <button type="button" class="text-button" @click="goLogin">{{ tx('去登录云端账号 →', 'Sign In to Cloud Account →', 'ログイン画面へ →', '클라우드 계정 로그인 →') }}</button>
    </div>

    <p v-if="hall.error" class="form-error" role="alert">{{ hall.error }}</p>
    <p v-if="hall.notice" class="hall-notice" role="status">{{ hall.notice }}</p>

    <div v-if="hall.loading && !hall.hallItems.length" class="loading-state">{{ tx('正在逛打卡大厅…', 'Exploring Habit Hall…', 'ハビットホールを読み込み中…', '습관 홀을 둘러보는 중…') }}</div>

    <section v-else-if="!hall.hallItems.length" class="surface hall-empty">
      <AnimatedSprout :size="92" />
      <h2>{{ tx('大厅里暂时还没有这类公开打卡', 'No public routines here yet', 'このカテゴリの公開習慣はまだありません', '아직 등록된 공개 습관이 없습니다') }}</h2>
      <p class="muted">{{ tx('发起第一个公开打卡，把想坚持的小事分享出来，等志同道合的伙伴一起点亮吧。', 'Publish the first routine here and share a small daily habit for kindred companions to light up together.', '最初の公開習慣をつくって、同じ目標を持つ仲間と一緒に灯しましょう。', '첫 공개 습관을 만들어 꾸준히 하고 싶은 작은 일을 공유하고 동료들과 함께 불을 밝혀 보세요.') }}</p>
      <button type="button" class="button mt-3" @click="account.user ? emit('publish') : goLogin()">
        <UiIcon name="plus" /><span>{{ account.user ? tx('发起公开打卡', 'Publish to Hall', '公開習慣を作成', '공개 습관 만들기') : tx('登录后发起公开打卡', 'Sign In to Publish', 'ログインして公開習慣を作成', '로그인 후 공개 습관 만들기') }}</span>
      </button>
    </section>

    <div v-else class="hall-grid">
      <article
        v-for="item in hall.hallItems"
        :key="item.id"
        class="surface hall-card"
        :style="{ '--habit-accent': HABIT_COLOR_HEX[item.color] ?? '#285e89' }"
      >
        <header class="hall-card-head">
          <div class="hall-card-tags">
            <span class="hall-dot" aria-hidden="true"></span>
            <span class="hall-cat-tag">{{ hallCategoryLabelsMap[item.category] ?? tx('其他', 'Other', 'その他', '기타') }}</span>
            <span v-if="item.myRole === 'owner'" class="hall-role-tag">{{ tx('我发起的', 'Hosted', '主催', '내가 개설') }}</span>
            <span v-else-if="item.joined" class="hall-role-tag joined">{{ tx('已加入', 'Joined', '参加中', '참여 중') }}</span>
          </div>
          <span class="hall-cap muted">{{ fmtHallCapacity(item.memberCount, item.maxMembers) }}</span>
        </header>

        <h3 class="hall-card-title">{{ item.title }}</h3>
        <p v-if="item.note" class="muted hall-card-note">{{ item.note }}</p>

        <div class="hall-card-meta muted">
          <span>{{ tx(`发起人：${fmtHallDisplayName(item.ownerNickname, item.ownerUsername)}`, `Host: ${fmtHallDisplayName(item.ownerNickname, item.ownerUsername)}`, `主催：${fmtHallDisplayName(item.ownerNickname, item.ownerUsername)}`, `개설자: ${fmtHallDisplayName(item.ownerNickname, item.ownerUsername)}`) }}</span>
          <span>{{ tx(`今日 ${item.checkedInTodayCount} 人已点亮`, `${item.checkedInTodayCount} lit today`, `今日 ${item.checkedInTodayCount} 人達成`, `오늘 ${item.checkedInTodayCount}명 인증`) }}</span>
          <span v-if="item.joined">{{ tx(`我已坚持 ${item.myTotalDays} 天`, `My total: ${item.myTotalDays}d`, `累計 ${item.myTotalDays} 日`, `나의 누적 ${item.myTotalDays}일`) }}</span>
        </div>

        <footer class="hall-card-actions">
          <template v-if="item.joined">
            <span v-if="item.checkedInToday" class="checkin-pill done">{{ tx('✓ 今日已打卡', '✓ Checked in today', '✓ 今日達成済み', '✓ 오늘 인증 완료') }}</span>
            <button
              v-else
              type="button"
              class="checkin-pill"
              :disabled="hall.busy"
              @click="handleCheckIn(item)"
            >
              {{ tx('一键打卡', 'Check In', 'チェックイン', '원클릭 인증') }}
            </button>
          </template>
          <button
            v-else
            type="button"
            class="button join-btn"
            :disabled="hall.busy || isHallHabitFull(item)"
            @click="handleJoin(item)"
          >
            {{ isHallHabitFull(item) ? tx('人数已满', 'Full', '満員', '정원 마감') : tx('加入一起打卡', 'Join Routine', '参加して一緒に続ける', '함께 인증 참여') }}
          </button>

          <button
            type="button"
            class="text-button"
            :disabled="hall.busy"
            @click="hall.openDetail(item.id, day)"
          >
            {{ tx(`今日点亮墙 (${item.checkedInTodayCount})`, `Today’s Wall (${item.checkedInTodayCount})`, `今日のボード (${item.checkedInTodayCount})`, `오늘의 보드 (${item.checkedInTodayCount})`) }}
          </button>
        </footer>
      </article>
    </div>

    <div
      v-if="hall.activeDetail"
      class="dialog-backdrop"
      @click.self="hall.closeDetail()"
    >
      <div class="surface modal-card hall-detail-modal" role="dialog" aria-modal="true">
        <header class="hall-detail-head">
          <div>
            <div class="hall-card-tags">
              <span class="hall-cat-tag">{{ hallCategoryLabelsMap[hall.activeDetail.habit.category] ?? tx('其他', 'Other', 'その他', '기타') }}</span>
              <span class="hall-cat-tag">
                {{ hall.activeDetail.habit.visibility === 'public' ? tx('公开大厅', 'Public Hall', '公開ホール', '공개 홀') : tx('仅成员可见', 'Members Only', 'メンバー限定', '멤버 전용') }}
              </span>
            </div>
            <h2>{{ hall.activeDetail.habit.title }}</h2>
          </div>
          <button type="button" class="plain-icon" :aria-label="tx('关闭', 'Close', '閉じる', '닫기')" @click="hall.closeDetail()">×</button>
        </header>

        <p v-if="hall.activeDetail.habit.note" class="muted">{{ hall.activeDetail.habit.note }}</p>

        <div class="hall-detail-stats">
          <span>{{ fmtHallCapacity(hall.activeDetail.habit.memberCount, hall.activeDetail.habit.maxMembers) }}</span>
          <span>{{ tx(`今日 ${hall.activeDetail.habit.checkedInTodayCount} 人点亮`, `${hall.activeDetail.habit.checkedInTodayCount} lit today`, `今日 ${hall.activeDetail.habit.checkedInTodayCount} 人達成`, `오늘 ${hall.activeDetail.habit.checkedInTodayCount}명 인증`) }}</span>
          <span>{{ tx(`累计 ${hall.activeDetail.habit.totalCheckins} 次打卡`, `${hall.activeDetail.habit.totalCheckins} total check-ins`, `累計 ${hall.activeDetail.habit.totalCheckins} 回達成`, `누적 ${hall.activeDetail.habit.totalCheckins}회 인증`) }}</span>
        </div>

        <div class="hall-detail-primary">
          <template v-if="hall.activeDetail.habit.joined">
            <span v-if="hall.activeDetail.habit.checkedInToday" class="checkin-pill done">{{ tx('✓ 今日已点亮（不可取消）', '✓ Checked in today (locked)', '✓ 今日達成済み（取消不可）', '✓ 오늘 인증 완료 (취소 불가)') }}</span>
            <button
              v-else
              type="button"
              class="checkin-pill"
              :disabled="hall.busy"
              @click="handleCheckIn(hall.activeDetail.habit)"
            >
              {{ tx('一键打卡 · 点亮今日', 'Check In · Light Up Today', 'チェックイン · 今日を灯す', '원클릭 인증 · 오늘 밝히기') }}
            </button>
          </template>
          <button
            v-else
            type="button"
            class="button"
            :disabled="hall.busy || isHallHabitFull(hall.activeDetail.habit)"
            @click="handleJoin(hall.activeDetail.habit)"
          >
            {{ isHallHabitFull(hall.activeDetail.habit) ? tx('人数已满', 'Full', '満員', '정원 마감') : tx('加入一起打卡', 'Join Routine', '参加して一緒に続ける', '함께 인증 참여') }}
          </button>

          <div v-if="hall.activeDetail.habit.joined" class="hall-detail-manage">
            <template v-if="hall.activeDetail.habit.myRole === 'owner'">
              <button
                type="button"
                class="text-button"
                :disabled="hall.busy"
                @click="editingOwnerHabit ? (editingOwnerHabit = false) : startOwnerEdit(hall.activeDetail.habit)"
              >
                {{ editingOwnerHabit ? tx('取消编辑', 'Cancel Edit', '編集をやめる', '편집 취소') : tx('编辑信息', 'Edit Info', '情報を編集', '정보 편집') }}
              </button>
              <button
                type="button"
                class="text-button"
                :disabled="hall.busy"
                @click="handleToggleVisibility(hall.activeDetail.habit)"
              >
                {{ hall.activeDetail.habit.visibility === 'public' ? tx('设为不公开', 'Make Private', '非公開にする', '비공개로 전환') : tx('重新公开到大厅', 'Republish to Hall', 'ホールに再公開', '홀에 다시 공개') }}
              </button>
              <button
                type="button"
                class="text-button danger-text"
                :disabled="hall.busy"
                @click="handleDelete(hall.activeDetail.habit)"
              >
                {{ tx('删除', 'Delete', '削除', '삭제') }}
              </button>
            </template>
            <button
              v-else
              type="button"
              class="text-button danger-text"
              :disabled="hall.busy"
              @click="handleLeave(hall.activeDetail.habit)"
            >
              {{ tx('退出打卡', 'Leave Routine', '退出する', '참여 나가기') }}
            </button>
          </div>
        </div>

        <form
          v-if="editingOwnerHabit && hall.activeDetail.habit.myRole === 'owner'"
          class="owner-edit-box"
          @submit.prevent="saveOwnerEdit(hall.activeDetail.habit)"
        >
          <label class="owner-field">
            <span>{{ tx('标题', 'Title', 'タイトル', '제목') }}</span>
            <input v-model="editTitle" type="text" maxlength="100" required />
          </label>
          <label class="owner-field">
            <span>{{ tx('初心说明', 'Intention / Note', 'ひとこと説明', '취지 설명') }}</span>
            <textarea v-model="editNote" rows="2" maxlength="500"></textarea>
          </label>
          <div class="owner-row">
            <label class="owner-field">
              <span>{{ tx('分类', 'Category', 'カテゴリ', '카테고리') }}</span>
              <select v-model="editCategory">
                <option v-for="cat in HALL_CATEGORIES" :key="cat" :value="cat">{{ hallCategoryLabelsMap[cat] }}</option>
              </select>
            </label>
            <label class="owner-field">
              <span>{{ tx('色标', 'Color', 'カラー', '색상') }}</span>
              <select v-model="editColor">
                <option v-for="c in colorOptions" :key="c.key" :value="c.key">{{ c.label }}</option>
              </select>
            </label>
            <label class="owner-field">
              <span>{{ tx('人数上限', 'Member Limit', '定員', '정원 제한') }}</span>
              <select v-model.number="editMaxMembers">
                <option :value="50">{{ tx('50 人', '50 members', '50 人', '50명') }}</option>
                <option :value="100">{{ tx('100 人', '100 members', '100 人', '100명') }}</option>
                <option :value="0">{{ tx('不限人数', 'Unlimited', '上限なし', '인원 무제한') }}</option>
              </select>
            </label>
          </div>
          <div class="owner-edit-actions">
            <button type="submit" class="button" :disabled="hall.busy || !editTitle.trim()">{{ tx('保存修改', 'Save Changes', '変更を保存', '변경사항 저장') }}</button>
            <button type="button" class="button secondary" @click="editingOwnerHabit = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
          </div>
        </form>

        <section
          v-if="hall.activeDetail.habit.joined"
          class="hall-recent-strip"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[hall.activeDetail.habit.color] ?? '#285e89' }"
        >
          <div class="hall-recent-head">
            <h3>{{ tx('我的近 14 天轨迹', 'My Last 14 Days', '直近14日間の足跡', '나의 최근 14일 발자국') }}</h3>
            <small class="muted">{{ tx(`累计点亮 ${hall.activeDetail.habit.myTotalDays} 天`, `${hall.activeDetail.habit.myTotalDays} total days`, `累計 ${hall.activeDetail.habit.myTotalDays} 日達成`, `누적 ${hall.activeDetail.habit.myTotalDays}일 인증`) }}</small>
          </div>
          <div class="hall-recent-grid">
            <div
              v-for="d in last14Days"
              :key="d"
              class="hall-recent-cell"
              :class="{ checked: myCheckinSet.has(d), today: d === day }"
              :title="`${d}${myCheckinSet.has(d) ? tx(' · 已打卡', ' · Checked in', ' · 達成済み', ' · 인증됨') : ''}`"
            >
              <span>{{ Number(d.slice(-2)) }}</span>
            </div>
          </div>
        </section>

        <section class="hall-wall">
          <h3>{{ tx(`今日点亮墙（${hall.activeDetail.todayParticipants.length}）`, `Today’s Check-in Wall (${hall.activeDetail.todayParticipants.length})`, `今日の達成ボード（${hall.activeDetail.todayParticipants.length}）`, `오늘의 인증 보드 (${hall.activeDetail.todayParticipants.length})`) }}</h3>
          <p v-if="!hall.activeDetail.todayParticipants.length" class="muted">
            {{ tx('今天还没有伙伴点亮，成为第一个发出回响的人吧。', 'No one has checked in today yet — be the first to leave an echo!', '今日はまだ達成者がいません。最初の一歩を灯しましょう。', '아직 오늘 인증한 멤버가 없습니다. 첫 번째 울림을 남겨 보세요.') }}
          </p>
          <ul v-else class="hall-wall-list">
            <li v-for="p in hall.activeDetail.todayParticipants" :key="p.userId" class="hall-wall-row">
              <div>
                <strong>{{ fmtHallDisplayName(p.nickname, p.username) }}</strong>
                <small class="muted"> {{ formatTime(p.checkedAt) }} {{ tx('已打卡', 'checked in', '達成', '인증') }}</small>
              </div>
              <div class="hall-wall-echo">
                <span v-if="p.echoCount" class="echo-badge">✨ {{ p.echoCount }}</span>
                <button
                  v-if="hall.activeDetail.habit.joined && account.user && String(p.userId) !== String(account.user.id)"
                  type="button"
                  class="echo-btn"
                  :disabled="hall.busy || p.echoedByMe"
                  @click="hall.echoParticipant(hall.activeDetail.habit.id, p.userId, day)"
                >
                  {{ p.echoedByMe ? tx('已送回响', 'Echo Sent', '響き送信済み', '울림 보냄') : tx('✨ 给个回响', '✨ Send Echo', '✨ 響きを送る', '✨ 울림 보내기') }}
                </button>
              </div>
            </li>
          </ul>
        </section>
      </div>
    </div>
  </div>
</template>

<style scoped>
.hall-panel {
  margin-top: 14px;
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.hall-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px 14px;
}
.hall-cats {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.cat-pill {
  padding: 6px 13px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font-size: 13px;
  transition: background-color 0.15s ease, color 0.15s ease, border-color 0.15s ease;
}
.cat-pill.active {
  background: var(--accent-soft);
  border-color: color-mix(in srgb, var(--accent) 45%, transparent);
  color: var(--accent);
  font-weight: 600;
}
.hall-search-row {
  display: flex;
  align-items: center;
  gap: 8px;
  flex: 1 1 260px;
  max-width: 420px;
}
.hall-search {
  flex: 1;
  min-width: 0;
  height: 38px;
  padding: 0 12px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--ink);
  font-size: 13px;
}
.hall-guest-tip {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding: 11px 14px;
  border-radius: 12px;
  background: var(--accent-soft);
  font-size: 13px;
  color: var(--ink);
}
.hall-notice {
  margin: 0;
  font-size: 13px;
  color: var(--accent);
}
.hall-empty {
  padding: 36px 20px;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
  gap: 8px;
}
.hall-empty h2 {
  margin: 4px 0 0;
  font-family: var(--font-journal);
  font-size: 20px;
}
.hall-empty p {
  margin: 0;
  max-width: 460px;
  font-size: 13px;
}
.hall-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 300px), 1fr));
  gap: 14px;
}
.hall-subbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}
.hall-sort-pills {
  display: inline-flex;
  gap: 6px;
  flex-wrap: wrap;
}
.sort-chip {
  padding: 4px 10px;
  border-radius: 8px;
  border: 1px solid var(--line);
  background: transparent;
  color: var(--muted);
  font-size: 12px;
  cursor: pointer;
}
.sort-chip.active {
  background: var(--accent-soft);
  border-color: color-mix(in srgb, var(--accent) 45%, transparent);
  color: var(--accent);
  font-weight: 600;
}
.hall-joined-toggle {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 12px;
  color: var(--muted);
  cursor: pointer;
}
.owner-edit-box {
  display: grid;
  gap: 10px;
  padding: 12px 14px;
  border-radius: 12px;
  background: var(--page);
  border: 1px solid var(--line);
}
.owner-field {
  display: grid;
  gap: 4px;
  font-size: 12px;
  color: var(--muted);
}
.owner-field input,
.owner-field textarea,
.owner-field select {
  width: 100%;
  padding: 7px 10px;
  border-radius: 8px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--ink);
  font: inherit;
  font-size: 13px;
}
.owner-row {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(110px, 1fr));
  gap: 8px;
}
.owner-edit-actions {
  display: flex;
  gap: 8px;
}
.hall-recent-strip {
  padding: 12px 14px;
  border-radius: 12px;
  background: var(--page);
  border: 1px solid var(--line);
}
.hall-recent-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 8px;
}
.hall-recent-head h3 {
  margin: 0;
  font-size: 13px;
  font-weight: 600;
}
.hall-recent-grid {
  display: grid;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  gap: 6px;
}
.hall-recent-cell {
  height: 28px;
  border-radius: 7px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font-size: 11px;
  display: grid;
  place-items: center;
  font-variant-numeric: tabular-nums;
}
.hall-recent-cell.today {
  border-color: var(--habit-accent, var(--accent));
  font-weight: 600;
}
.hall-recent-cell.checked {
  background: var(--habit-accent, var(--accent));
  border-color: var(--habit-accent, var(--accent));
  color: #fff;
  font-weight: 600;
}
.hall-card {
  padding: 16px 18px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.hall-card-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}
.hall-card-tags {
  display: inline-flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
}
.hall-dot {
  width: 9px;
  height: 9px;
  border-radius: 50%;
  background: var(--habit-accent);
}
.hall-cat-tag,
.hall-role-tag {
  font-size: 11px;
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  color: var(--muted);
}
.hall-role-tag {
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  border-color: color-mix(in srgb, var(--habit-accent) 35%, transparent);
  color: var(--habit-accent);
  font-weight: 600;
}
.hall-cap {
  font-size: 12px;
  font-variant-numeric: tabular-nums;
}
.hall-card-title {
  margin: 0;
  font-size: 16px;
  font-weight: 600;
  color: var(--ink);
}
.hall-card-note {
  margin: 0;
  font-size: 13px;
  line-height: 1.55;
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.hall-card-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 14px;
  font-size: 12px;
}
.hall-card-actions {
  margin-top: auto;
  padding-top: 8px;
  border-top: 1px dashed var(--line);
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}
.join-btn {
  min-height: 34px;
  padding: 6px 14px;
  font-size: 13px;
}
.checkin-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 14px;
  border-radius: 999px;
  border: 1px solid var(--habit-accent, var(--accent));
  background: var(--habit-accent, var(--accent));
  color: var(--on-accent, #fff);
  font-size: 13px;
  font-weight: 600;
}
.checkin-pill.done {
  background: color-mix(in srgb, var(--habit-accent, var(--accent)) 14%, transparent);
  border-color: color-mix(in srgb, var(--habit-accent, var(--accent)) 45%, transparent);
  color: var(--habit-accent, var(--accent));
}
.hall-detail-modal {
  width: min(100%, 540px);
  max-height: 84dvh;
  overflow-y: auto;
  padding: 22px 24px;
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.hall-detail-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
}
.hall-detail-head h2 {
  margin: 6px 0 0;
  font-family: var(--font-journal);
  font-size: 22px;
}
.hall-detail-stats {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 16px;
  padding: 10px 14px;
  border-radius: 10px;
  background: var(--page);
  font-size: 13px;
  color: var(--muted);
}
.hall-detail-primary {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}
.hall-detail-manage {
  display: inline-flex;
  align-items: center;
  gap: 12px;
}
.danger-text {
  color: var(--warning) !important;
}
.hall-wall {
  border-top: 1px solid var(--line);
  padding-top: 14px;
}
.hall-wall h3 {
  margin: 0 0 10px;
  font-size: 14px;
  font-weight: 600;
}
.hall-wall-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.hall-wall-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  padding: 8px 10px;
  border-radius: 10px;
  background: var(--page);
  font-size: 13px;
}
.hall-wall-echo {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.echo-badge {
  font-size: 12px;
  color: var(--warm);
}
.echo-btn {
  padding: 4px 10px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--accent);
  font-size: 12px;
}
.echo-btn:disabled {
  opacity: 0.6;
  cursor: default;
}
</style>
