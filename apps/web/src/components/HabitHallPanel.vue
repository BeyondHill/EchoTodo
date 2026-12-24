<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { HABIT_COLOR_HEX } from '../domain/habits.ts';
import { shiftDay } from '../domain/planner.ts';
import {
  HALL_CATEGORIES,
  HALL_CATEGORY_LABELS,
  hallCapacityText,
  hallDisplayName,
  isHallHabitFull,
} from '../domain/hall.ts';
import type { PublicHabitCategory, PublicHabitSummary } from '../domain/hall.ts';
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

const COLOR_OPTIONS: { key: string; label: string }[] = [
  { key: 'ocean', label: '海风蓝' },
  { key: 'amber', label: '暖光琥珀' },
  { key: 'terracotta', label: '陶土暖红' },
  { key: 'sage', label: '松叶绿' },
  { key: 'lavender', label: '晚风紫' },
];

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
  if (!window.confirm(`确认退出「${item.title}」？`)) return;
  await hall.leaveHabit(item.id);
}

async function handleToggleVisibility(item: PublicHabitSummary) {
  const next = item.visibility === 'public' ? 'private' : 'public';
  await hall.updateHabit(item.id, { visibility: next, day: props.day });
}

async function handleDelete(item: PublicHabitSummary) {
  if (!window.confirm(`确认删除公开打卡「${item.title}」？所有成员将不再看到此打卡。`)) return;
  await hall.deleteHabit(item.id);
}

function formatTime(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return d.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
}
</script>

<template>
  <div class="hall-panel">
    <div class="hall-toolbar">
      <div class="hall-cats" role="tablist" aria-label="打卡大厅分类">
        <button
          type="button"
          class="cat-pill"
          :class="{ active: category === '' }"
          @click="category = ''"
        >
          全部
        </button>
        <button
          v-for="cat in HALL_CATEGORIES"
          :key="cat"
          type="button"
          class="cat-pill"
          :class="{ active: category === cat }"
          @click="category = cat"
        >
          {{ HALL_CATEGORY_LABELS[cat] }}
        </button>
      </div>
      <div class="hall-search-row">
        <input
          v-model="query"
          type="search"
          class="hall-search"
          maxlength="60"
          placeholder="搜索公开打卡，例如：早起、背单词、跑步…"
          @input="onSearchInput"
        />
        <button type="button" class="button secondary" :disabled="hall.loading" @click="reload">
          刷新
        </button>
      </div>
    </div>

    <div class="hall-subbar">
      <div class="hall-sort-pills" role="group" aria-label="排序方式">
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'active' }" @click="sortBy = 'active'">今日活跃</button>
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'members' }" @click="sortBy = 'members'">参与最多</button>
        <button type="button" class="sort-chip" :class="{ active: sortBy === 'newest' }" @click="sortBy = 'newest'">最新发布</button>
      </div>
      <label v-if="account.user" class="hall-joined-toggle">
        <input v-model="joinedOnly" type="checkbox" />
        <span>只看我已加入</span>
      </label>
    </div>

    <div v-if="!account.user" class="hall-guest-tip">
      <span>当前以游客身份浏览大厅；登录后即可一键加入公开打卡，或把自己的打卡发布到大厅一起坚持。</span>
      <button type="button" class="text-button" @click="goLogin">去登录云端账号 →</button>
    </div>

    <p v-if="hall.error" class="form-error" role="alert">{{ hall.error }}</p>
    <p v-if="hall.notice" class="hall-notice" role="status">{{ hall.notice }}</p>

    <div v-if="hall.loading && !hall.hallItems.length" class="loading-state">正在逛打卡大厅…</div>

    <section v-else-if="!hall.hallItems.length" class="surface hall-empty">
      <AnimatedSprout :size="92" />
      <h2>大厅里暂时还没有这类公开打卡</h2>
      <p class="muted">发起第一个公开打卡，把想坚持的小事分享出来，等志同道合的伙伴一起点亮吧。</p>
      <button type="button" class="button mt-3" @click="account.user ? emit('publish') : goLogin()">
        <UiIcon name="plus" /><span>{{ account.user ? '发起公开打卡' : '登录后发起公开打卡' }}</span>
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
            <span class="hall-cat-tag">{{ HALL_CATEGORY_LABELS[item.category] ?? '其他' }}</span>
            <span v-if="item.myRole === 'owner'" class="hall-role-tag">我发起的</span>
            <span v-else-if="item.joined" class="hall-role-tag joined">已加入</span>
          </div>
          <span class="hall-cap muted">{{ hallCapacityText(item.memberCount, item.maxMembers) }}</span>
        </header>

        <h3 class="hall-card-title">{{ item.title }}</h3>
        <p v-if="item.note" class="muted hall-card-note">{{ item.note }}</p>

        <div class="hall-card-meta muted">
          <span>发起人：{{ hallDisplayName(item.ownerNickname, item.ownerUsername) }}</span>
          <span>今日 <b>{{ item.checkedInTodayCount }}</b> 人已点亮</span>
          <span v-if="item.joined">我已坚持 <b>{{ item.myTotalDays }}</b> 天</span>
        </div>

        <footer class="hall-card-actions">
          <template v-if="item.joined">
            <span v-if="item.checkedInToday" class="checkin-pill done">✓ 今日已打卡</span>
            <button
              v-else
              type="button"
              class="checkin-pill"
              :disabled="hall.busy"
              @click="handleCheckIn(item)"
            >
              一键打卡
            </button>
          </template>
          <button
            v-else
            type="button"
            class="button join-btn"
            :disabled="hall.busy || isHallHabitFull(item)"
            @click="handleJoin(item)"
          >
            {{ isHallHabitFull(item) ? '人数已满' : '加入一起打卡' }}
          </button>

          <button
            type="button"
            class="text-button"
            :disabled="hall.busy"
            @click="hall.openDetail(item.id, day)"
          >
            今日点亮墙 ({{ item.checkedInTodayCount }})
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
              <span class="hall-cat-tag">{{ HALL_CATEGORY_LABELS[hall.activeDetail.habit.category] ?? '其他' }}</span>
              <span class="hall-cat-tag">
                {{ hall.activeDetail.habit.visibility === 'public' ? '公开大厅' : '仅成员可见' }}
              </span>
            </div>
            <h2>{{ hall.activeDetail.habit.title }}</h2>
          </div>
          <button type="button" class="plain-icon" aria-label="关闭" @click="hall.closeDetail()">×</button>
        </header>

        <p v-if="hall.activeDetail.habit.note" class="muted">{{ hall.activeDetail.habit.note }}</p>

        <div class="hall-detail-stats">
          <span>{{ hallCapacityText(hall.activeDetail.habit.memberCount, hall.activeDetail.habit.maxMembers) }}</span>
          <span>今日 {{ hall.activeDetail.habit.checkedInTodayCount }} 人点亮</span>
          <span>累计 {{ hall.activeDetail.habit.totalCheckins }} 次打卡</span>
        </div>

        <div class="hall-detail-primary">
          <template v-if="hall.activeDetail.habit.joined">
            <span v-if="hall.activeDetail.habit.checkedInToday" class="checkin-pill done">✓ 今日已点亮（不可取消）</span>
            <button
              v-else
              type="button"
              class="checkin-pill"
              :disabled="hall.busy"
              @click="handleCheckIn(hall.activeDetail.habit)"
            >
              一键打卡 · 点亮今日
            </button>
          </template>
          <button
            v-else
            type="button"
            class="button"
            :disabled="hall.busy || isHallHabitFull(hall.activeDetail.habit)"
            @click="handleJoin(hall.activeDetail.habit)"
          >
            {{ isHallHabitFull(hall.activeDetail.habit) ? '人数已满' : '加入一起打卡' }}
          </button>

          <div v-if="hall.activeDetail.habit.joined" class="hall-detail-manage">
            <template v-if="hall.activeDetail.habit.myRole === 'owner'">
              <button
                type="button"
                class="text-button"
                :disabled="hall.busy"
                @click="editingOwnerHabit ? (editingOwnerHabit = false) : startOwnerEdit(hall.activeDetail.habit)"
              >
                {{ editingOwnerHabit ? '取消编辑' : '编辑信息' }}
              </button>
              <button
                type="button"
                class="text-button"
                :disabled="hall.busy"
                @click="handleToggleVisibility(hall.activeDetail.habit)"
              >
                {{ hall.activeDetail.habit.visibility === 'public' ? '设为不公开' : '重新公开到大厅' }}
              </button>
              <button
                type="button"
                class="text-button danger-text"
                :disabled="hall.busy"
                @click="handleDelete(hall.activeDetail.habit)"
              >
                删除
              </button>
            </template>
            <button
              v-else
              type="button"
              class="text-button danger-text"
              :disabled="hall.busy"
              @click="handleLeave(hall.activeDetail.habit)"
            >
              退出打卡
            </button>
          </div>
        </div>

        <form
          v-if="editingOwnerHabit && hall.activeDetail.habit.myRole === 'owner'"
          class="owner-edit-box"
          @submit.prevent="saveOwnerEdit(hall.activeDetail.habit)"
        >
          <label class="owner-field">
            <span>标题</span>
            <input v-model="editTitle" type="text" maxlength="100" required />
          </label>
          <label class="owner-field">
            <span>初心说明</span>
            <textarea v-model="editNote" rows="2" maxlength="500"></textarea>
          </label>
          <div class="owner-row">
            <label class="owner-field">
              <span>分类</span>
              <select v-model="editCategory">
                <option v-for="cat in HALL_CATEGORIES" :key="cat" :value="cat">{{ HALL_CATEGORY_LABELS[cat] }}</option>
              </select>
            </label>
            <label class="owner-field">
              <span>色标</span>
              <select v-model="editColor">
                <option v-for="c in COLOR_OPTIONS" :key="c.key" :value="c.key">{{ c.label }}</option>
              </select>
            </label>
            <label class="owner-field">
              <span>人数上限</span>
              <select v-model.number="editMaxMembers">
                <option :value="50">50 人</option>
                <option :value="100">100 人</option>
                <option :value="0">不限人数</option>
              </select>
            </label>
          </div>
          <div class="owner-edit-actions">
            <button type="submit" class="button" :disabled="hall.busy || !editTitle.trim()">保存修改</button>
            <button type="button" class="button secondary" @click="editingOwnerHabit = false">取消</button>
          </div>
        </form>

        <section
          v-if="hall.activeDetail.habit.joined"
          class="hall-recent-strip"
          :style="{ '--habit-accent': HABIT_COLOR_HEX[hall.activeDetail.habit.color] ?? '#285e89' }"
        >
          <div class="hall-recent-head">
            <h3>我的近 14 天轨迹</h3>
            <small class="muted">累计点亮 {{ hall.activeDetail.habit.myTotalDays }} 天</small>
          </div>
          <div class="hall-recent-grid">
            <div
              v-for="d in last14Days"
              :key="d"
              class="hall-recent-cell"
              :class="{ checked: myCheckinSet.has(d), today: d === day }"
              :title="`${d}${myCheckinSet.has(d) ? ' · 已打卡' : ''}`"
            >
              <span>{{ Number(d.slice(-2)) }}</span>
            </div>
          </div>
        </section>

        <section class="hall-wall">
          <h3>今日点亮墙（{{ hall.activeDetail.todayParticipants.length }}）</h3>
          <p v-if="!hall.activeDetail.todayParticipants.length" class="muted">
            今天还没有伙伴点亮，成为第一个发出回响的人吧。
          </p>
          <ul v-else class="hall-wall-list">
            <li v-for="p in hall.activeDetail.todayParticipants" :key="p.userId" class="hall-wall-row">
              <div>
                <strong>{{ hallDisplayName(p.nickname, p.username) }}</strong>
                <small class="muted"> {{ formatTime(p.checkedAt) }} 已打卡</small>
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
                  {{ p.echoedByMe ? '已送回响' : '✨ 给个回响' }}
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
