<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue';
import { useRoute } from 'vue-router';
import { HABIT_COLORS, HABIT_COLOR_HEX } from '../domain/habits.ts';
import type { HabitColor } from '../domain/model.ts';
import type { TeamReward } from '../domain/teams.ts';
import { memberDisplayName } from '../domain/teams.ts';
import { localDate } from '../domain/views.ts';
import { useAccount } from '../state/useAccount.ts';
import { useTeams } from '../state/useTeams.ts';
import UiIcon from '../components/UiIcon.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import AnimatedSprout from '../components/AnimatedSprout.vue';
import TeamProjectsBoard from '../components/TeamProjectsBoard.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const route = useRoute();
const account = useAccount();
const teams = useTeams();
const { tx, habitColorLabelsMap } = useWorkspaceI18n();
const nowTick = ref(Date.now());
let dayClock: ReturnType<typeof setInterval> | undefined;
const today = computed(() => localDate(new Date(nowTick.value)));
const activeTab = ref<'habits' | 'projects' | 'tasks' | 'rewards' | 'echoes'>('habits');
const initialProjectId = ref<string | undefined>(undefined);
const myUserId = computed(() => account.user?.id ?? '');

const createDialogOpen = ref(false);
const editingTeamId = ref<string | null>(null);
const teamName = ref('');
const teamMotto = ref('');

const joinDialogOpen = ref(false);
const inviteCodeInput = ref('');

const habitDialogOpen = ref(false);
const habitTitle = ref('');
const habitNote = ref('');
const habitColor = ref<HabitColor>('sage');

const quickTaskTitle = ref('');
const quickAssignToMe = ref(true);

const rewardDialogOpen = ref(false);
const rewardKind = ref<'habit_checkins' | 'tasks_done'>('habit_checkins');
const rewardHabitId = ref<string>('');
const rewardTarget = ref(20);
const rewardTitle = ref('');
const rewardNote = ref('');

const redeemingReward = ref<TeamReward | null>(null);
const redeemNote = ref('');
const copiedCode = ref(false);

onMounted(() => {
  dayClock = setInterval(() => {
    nowTick.value = Date.now();
  }, 30000);
  const qTeam = typeof route.query.team === 'string' ? route.query.team : undefined;
  const qProject = typeof route.query.project === 'string' ? route.query.project : undefined;
  if (qProject) {
    initialProjectId.value = qProject;
    activeTab.value = 'projects';
  }
  if (account.user) {
    void teams.refreshAll(today.value, qTeam);
  }
});
onUnmounted(() => {
  if (dayClock) clearInterval(dayClock);
});

function openCreateTeam(edit = false) {
  const current = edit ? teams.activeTeam?.team : null;
  editingTeamId.value = current?.id ?? null;
  teamName.value = current?.name ?? '';
  teamMotto.value = current?.motto ?? '';
  createDialogOpen.value = true;
}

async function submitTeam() {
  const ok = editingTeamId.value
    ? await teams.updateTeam(editingTeamId.value, teamName.value, teamMotto.value, today.value)
    : await teams.createTeam(teamName.value, teamMotto.value, today.value);
  if (ok) createDialogOpen.value = false;
}

async function submitJoin() {
  const ok = await teams.joinTeam(inviteCodeInput.value, today.value);
  if (ok) {
    inviteCodeInput.value = '';
    joinDialogOpen.value = false;
  }
}

async function copyInviteCode(code: string) {
  try {
    await navigator.clipboard.writeText(code);
    copiedCode.value = true;
    setTimeout(() => {
      copiedCode.value = false;
    }, 2000);
  } catch {
    /* ignore clipboard permission issues */
  }
}

async function submitHabit() {
  const teamId = teams.activeTeam?.team.id;
  if (!teamId) return;
  const ok = await teams.createHabit(
    teamId,
    { title: habitTitle.value, note: habitNote.value, color: habitColor.value },
    today.value,
  );
  if (ok) {
    habitTitle.value = '';
    habitNote.value = '';
    habitDialogOpen.value = false;
  }
}

async function submitQuickTask() {
  const teamId = teams.activeTeam?.team.id;
  if (!teamId || !quickTaskTitle.value.trim()) return;
  const ok = await teams.createTask(
    teamId,
    {
      title: quickTaskTitle.value,
      scheduledOn: today.value,
      assignToMe: quickAssignToMe.value,
    },
    today.value,
  );
  if (ok) quickTaskTitle.value = '';
}

function openRewardDialog() {
  rewardKind.value = 'habit_checkins';
  rewardHabitId.value = '';
  rewardTarget.value = 20;
  rewardTitle.value = '';
  rewardNote.value = '';
  rewardDialogOpen.value = true;
}

async function submitReward() {
  const teamId = teams.activeTeam?.team.id;
  if (!teamId) return;
  const ok = await teams.createReward(
    teamId,
    {
      title: rewardTitle.value,
      note: rewardNote.value,
      targetKind: rewardKind.value,
      habitId: rewardKind.value === 'habit_checkins' && rewardHabitId.value ? rewardHabitId.value : null,
      targetCount: Math.trunc(Number(rewardTarget.value)),
    },
    today.value,
  );
  if (ok) rewardDialogOpen.value = false;
}

function openRedeem(reward: TeamReward) {
  redeemingReward.value = reward;
  redeemNote.value = reward.note;
}

async function confirmRedeem() {
  const teamId = teams.activeTeam?.team.id;
  const reward = redeemingReward.value;
  if (!teamId || !reward) return;
  const ok = await teams.redeemReward(teamId, reward.id, redeemNote.value, today.value);
  if (ok) redeemingReward.value = null;
}

async function confirmLeaveOrDelete(isDelete: boolean) {
  const team = teams.activeTeam?.team;
  if (!team) return;
  const promptText = isDelete
    ? tx(`确认解散小队「${team.name}」？小队数据将不再展示。`, `Disband squad “${team.name}”? Squad data will no longer be shown.`, `小隊「${team.name}」を解散しますか？データは表示されなくなります。`, `소대 「${team.name}」을(를) 해산할까요? 소대 데이터가 더 이상 표시되지 않습니다.`)
    : tx(`确认退出小队「${team.name}」？`, `Leave squad “${team.name}”?`, `小隊「${team.name}」から退出しますか？`, `소대 「${team.name}」에서 나가시겠습니까?`);
  if (!window.confirm(promptText)) return;
  await teams.leaveOrDeleteTeam(team.id, isDelete, today.value);
}
</script>

<template>
  <div class="sketch-workspace teams-page">
    <header class="page-heading">
      <div>
        <p class="eyebrow">{{ tx('念念不忘，必有回响', 'EVERY ACTION LEAVES AN ECHO', '日々の歩みに、やさしい響きを', '작은 실천마다 따뜻한 울림이') }}</p>
        <h1>{{ tx('小队', 'Squads', '小隊チーム', '소대(팀)') }}</h1>
        <p class="muted text-sm">{{ tx('好友与团队的专属空间，聚合组队打卡、协作项目、共享任务与共同心愿。', 'Cozy 2–12 person squads with 6-digit invite codes for shared habits, projects, tasks, and wish rewards.', '6桁の招待コードで集まる2〜12人の空間。習慣チェック・共同プロジェクト・ご褒美を共有できます。', '6자리 초대코드로 모이는 2~12명 전용 공간. 함께하는 습관, 협업 프로젝트, 공동 보상을 나눕니다.') }}</p>
      </div>
      <div v-if="account.user" class="heading-actions">
        <button class="button secondary" :disabled="teams.busy" @click="joinDialogOpen = true">
          {{ tx('输入邀请码加入', 'Join via Code', '招待コードで参加', '초대코드로 참여') }}
        </button>
        <button class="button" :disabled="teams.busy" @click="openCreateTeam(false)">
          <UiIcon name="plus" /><span>{{ tx('新建小队', 'New Squad', '小隊を作成', '새 소대 만들기') }}</span>
        </button>
      </div>
    </header>

    <section v-if="!account.user" class="surface teams-guest">
      <AnimatedSprout :size="90" />
      <h2>{{ tx('小队回响 · 结伴同行', 'Squads · Grow Together Without Pressure', '小隊チーム · 仲間とゆるく続ける', '소대 울림 · 부담 없이 함께 성장하기') }}</h2>
      <p class="muted">
        {{ tx('登录后即可用 6 位邀请码创建或加入 2～12 人小队，和朋友一起一键打卡、认领共享任务、攒齐共同心愿。游客模式的本机记录不受影响。', 'Sign in (username + password, no phone needed) to create or join a 2–12 person squad with a 6-character code. Your local guest workspace stays safe.', 'ログインすると6桁コードで2〜12人の小隊を作成・参加し、習慣やタスクを仲間と共有できます。', '로그인하면 6자리 초대코드로 2~12명의 소대를 만들거나 참여해 친구·스터디원과 습관과 프로젝트를 함께할 수 있습니다.') }}
      </p>
      <RouterLink to="/settings" class="button mt-4">{{ tx('前往登录云端账号', 'Sign In to Cloud Account', 'ログイン画面へ', '클라우드 계정 로그인하기') }}</RouterLink>
    </section>

    <template v-else>
      <p v-if="teams.error" class="form-error mb-3" role="alert">{{ teams.error }}</p>
      <p v-if="teams.notice" class="muted mb-3" role="status">{{ teams.notice }}</p>

      <div v-if="teams.loading && !teams.teams.length" class="loading-state">{{ tx('正在读取小队…', 'Loading squads…', '小隊を読み込み中…', '소대 불러오는 중…') }}</div>

      <section v-else-if="!teams.teams.length" class="surface teams-guest">
        <AnimatedSprout :size="90" />
        <h2>{{ tx('还没有加入任何小队', 'No squads joined yet', 'まだ小隊に参加していません', '아직 참여 중인 소대가 없습니다') }}</h2>
        <p class="muted">{{ tx('新建一个打卡或协作小队并分享 6 位邀请码，或输入朋友发来的邀请码立即入队。', 'Create a squad and share your 6-character invite code, or enter a friend’s code to join.', '小隊を作成して6桁コードを共有するか、受け取った招待コードを入力して参加しましょう。', '새 소대를 만들어 6자리 초대코드를 공유하거나 친구에게 받은 코드를 입력해 바로 합류하세요.') }}</p>
        <div class="teams-empty-actions">
          <button class="button" :disabled="teams.busy" @click="openCreateTeam(false)">{{ tx('新建小队', 'New Squad', '小隊を作成', '새 소대 만들기') }}</button>
          <button class="button secondary" :disabled="teams.busy" @click="joinDialogOpen = true">{{ tx('输入邀请码加入', 'Join via Code', '招待コードで参加', '초대코드로 참여') }}</button>
        </div>
      </section>

      <template v-else>
        <div class="team-selector">
          <button
            v-for="item in teams.teams"
            :key="item.id"
            type="button"
            class="team-pill"
            :class="{ active: teams.activeTeam?.team.id === item.id }"
            @click="teams.selectTeam(item.id, today)"
          >
            <span>{{ item.name }}</span>
            <small>{{ tx(`${item.memberCount}人`, `${item.memberCount}`, `${item.memberCount}人`, `${item.memberCount}명`) }}</small>
            <i v-if="item.unlockedRewardCount" class="reward-dot" :aria-label="tx('有待兑现心愿', 'Unlocked reward ready', '交換可能なご褒美あり', '교환 가능한 보상 있음')"></i>
          </button>
          <button type="button" class="text-button" :disabled="teams.loading" @click="teams.refreshAll(today)">
            {{ tx('刷新', 'Refresh', '更新', '새로고침') }}
          </button>
        </div>

        <template v-if="teams.activeTeam">
          <section class="surface team-header-card">
            <div class="team-header-top">
              <div>
                <div class="team-title-row">
                  <h2>{{ teams.activeTeam.team.name }}</h2>
                  <span class="role-badge">{{ teams.activeTeam.team.myRole === 'owner' ? tx('队长', 'Leader', 'リーダー', '리더') : tx('队员', 'Member', 'メンバー', '멤버') }}</span>
                </div>
                <p v-if="teams.activeTeam.team.motto" class="muted team-motto">
                  {{ teams.activeTeam.team.motto }}
                </p>
              </div>
              <div class="team-header-actions">
                <button
                  type="button"
                  class="invite-chip"
                  @click="copyInviteCode(teams.activeTeam.team.inviteCode)"
                >
                  {{ tx('邀请码', 'Code', '招待コード', '초대코드') }} <b>{{ teams.activeTeam.team.inviteCode }}</b> · {{ copiedCode ? tx('已复制', 'Copied', 'コピー済み', '복사됨') : tx('复制', 'Copy', 'コピー', '복사') }}
                </button>
                <template v-if="teams.activeTeam.team.myRole === 'owner'">
                  <button type="button" class="text-button" @click="openCreateTeam(true)">{{ tx('编辑', 'Edit', '編集', '편집') }}</button>
                  <button
                    type="button"
                    class="text-button"
                    :disabled="teams.busy"
                    @click="teams.rotateInviteCode(teams.activeTeam.team.id, today)"
                  >
                    {{ tx('刷新码', 'Rotate Code', 'コード再発行', '코드 재발급') }}
                  </button>
                  <button type="button" class="text-button danger-text" @click="confirmLeaveOrDelete(true)">
                    {{ tx('解散', 'Disband', '解散', '해산') }}
                  </button>
                </template>
                <button v-else type="button" class="text-button danger-text" @click="confirmLeaveOrDelete(false)">
                  {{ tx('退出小队', 'Leave Squad', '小隊を退出', '소대 나가기') }}
                </button>
              </div>
            </div>
            <div class="team-members-row">
              <span v-for="m in teams.activeTeam.members" :key="m.userId" class="member-chip">
                {{ m.role === 'owner' ? '★' : '•' }} {{ memberDisplayName(m) }}
                <button
                  v-if="teams.activeTeam.team.myRole === 'owner' && m.role !== 'owner'"
                  type="button"
                  class="member-kick"
                  :aria-label="tx(`移除 ${memberDisplayName(m)}`, `Remove ${memberDisplayName(m)}`, `${memberDisplayName(m)} を外す`, `${memberDisplayName(m)} 내보내기`)"
                  @click="teams.removeMember(teams.activeTeam.team.id, m.userId, today)"
                >
                  ×
                </button>
              </span>
            </div>
          </section>

          <div class="team-subtabs" role="tablist">
            <button type="button" role="tab" :class="{ active: activeTab === 'habits' }" @click="activeTab = 'habits'">
              {{ tx('结伴打卡', 'Habits', '共同習慣', '함께 습관') }}（{{ teams.activeTeam.habits.length }}）
            </button>
            <button type="button" role="tab" :class="{ active: activeTab === 'projects' }" @click="activeTab = 'projects'">
              {{ tx('协作项目', 'Projects', 'プロジェクト', '협업 프로젝트') }}（{{ teams.activeTeam.projects?.length ?? 0 }}）
            </button>
            <button type="button" role="tab" :class="{ active: activeTab === 'tasks' }" @click="activeTab = 'tasks'">
              {{ tx('一起做', 'Shared Tasks', '共有タスク', '공동 할 일') }}（{{ teams.activeTeam.team.pendingTaskCount }}）
            </button>
            <button type="button" role="tab" :class="{ active: activeTab === 'rewards' }" @click="activeTab = 'rewards'">
              🎁 {{ tx('共同心愿', 'Rewards', '共同ご褒美', '공동 보상') }}（{{ teams.activeTeam.rewards.length }}）
              <span v-if="teams.activeTeam.team.unlockedRewardCount" class="tab-badge">
                {{ teams.activeTeam.team.unlockedRewardCount }}
              </span>
            </button>
            <button type="button" role="tab" :class="{ active: activeTab === 'echoes' }" @click="activeTab = 'echoes'">
              {{ tx('回响动态', 'Echoes', 'アクティビティ', '울림 소식') }}（{{ teams.activeTeam.echoes.length }}）
            </button>
          </div>

          <section v-if="activeTab === 'habits'" class="team-section">
            <div class="section-bar">
              <span class="muted">
                {{ tx(`今日 ${teams.activeTeam.team.checkedInTodayCount} / ${teams.activeTeam.team.memberCount} 人已点亮 · 仅支持当天打卡，不可取消`, `${teams.activeTeam.team.checkedInTodayCount} / ${teams.activeTeam.team.memberCount} lit today · Same-day check-in only`, `今日 ${teams.activeTeam.team.checkedInTodayCount} / ${teams.activeTeam.team.memberCount} 人達成 · 当日のみ記録`, `오늘 ${teams.activeTeam.team.checkedInTodayCount} / ${teams.activeTeam.team.memberCount}명 인증 · 당일 인증만 가능`) }}
              </span>
              <button class="button secondary" :disabled="teams.busy" @click="habitDialogOpen = true">
                {{ tx('＋ 新建组队习惯', '+ New Squad Habit', '＋ 共同習慣を作成', '＋ 새 소대 습관') }}
              </button>
            </div>
            <p v-if="!teams.activeTeam.habits.length" class="surface empty-card muted">
              {{ tx('还没有组队习惯，新建一个和搭子每天一起点亮吧。', 'No squad habits yet — create one to light up each day together.', 'まだ共同習慣がありません。仲間と毎日灯す習慣をつくりましょう。', '아직 소대 습관이 없습니다. 동료들과 매일 함께 밝힐 습관을 만들어 보세요.') }}
            </p>
            <article
              v-for="habit in teams.activeTeam.habits"
              :key="habit.id"
              class="surface team-habit-card"
              :style="{ '--habit-accent': HABIT_COLOR_HEX[habit.color] }"
            >
              <div class="team-habit-top">
                <div>
                  <div class="team-habit-title">
                    <i class="habit-dot"></i>
                    <h3>{{ habit.title }}</h3>
                  </div>
                  <p v-if="habit.note" class="muted habit-note">{{ habit.note }}</p>
                </div>
                <div class="team-habit-actions">
                  <span v-if="habit.myCheckedToday" class="checkin-pill done">{{ tx('✓ 今日已打卡', '✓ Checked in today', '✓ 今日達成済み', '✓ 오늘 인증 완료') }}</span>
                  <button
                    v-else
                    type="button"
                    class="checkin-pill"
                    :disabled="teams.busy"
                    @click="teams.checkInHabit(teams.activeTeam.team.id, habit.id, today)"
                  >
                    {{ tx('一键打卡', 'Check In', 'チェックイン', '원클릭 인증') }}
                  </button>
                  <button
                    v-if="teams.activeTeam.team.myRole === 'owner' || habit.createdBy === myUserId"
                    type="button"
                    class="text-button danger-text"
                    :disabled="teams.busy"
                    @click="teams.deleteHabit(teams.activeTeam.team.id, habit.id, today)"
                  >
                    {{ tx('删除', 'Delete', '削除', '삭제') }}
                  </button>
                </div>
              </div>
              <p class="muted habit-meta">
                {{ tx(`今日点亮 ${habit.todayCheckins.length} / ${teams.activeTeam.team.memberCount} 人 · 小队累计 ${habit.totalCheckins} 人次 · 我累计 ${habit.myTotalDays} 天`, `Lit today ${habit.todayCheckins.length} / ${teams.activeTeam.team.memberCount} · Squad total ${habit.totalCheckins} · Mine ${habit.myTotalDays}d`, `今日 ${habit.todayCheckins.length} / ${teams.activeTeam.team.memberCount} 人達成 · 小隊累計 ${habit.totalCheckins} 回 · 自分 ${habit.myTotalDays} 日`, `오늘 ${habit.todayCheckins.length} / ${teams.activeTeam.team.memberCount}명 인증 · 소대 누적 ${habit.totalCheckins}회 · 나의 누적 ${habit.myTotalDays}일`) }}
              </p>
              <div v-if="habit.todayCheckins.length" class="checkin-wall">
                <span v-for="c in habit.todayCheckins" :key="c.userId" class="checkin-member-chip">
                  ✓ {{ memberDisplayName(c) }}
                  <span v-if="c.userId === myUserId" class="muted">
                    {{ c.echoCount ? `✨ ${c.echoCount}` : '' }}
                  </span>
                  <button
                    v-else
                    type="button"
                    class="echo-btn"
                    :class="{ echoed: c.echoedByMe }"
                    :disabled="c.echoedByMe || teams.busy"
                    @click="teams.echoCheckin(teams.activeTeam.team.id, habit.id, c.userId, today)"
                  >
                    {{ c.echoedByMe ? tx(`✨ 已回响 (${c.echoCount})`, `✨ Echoed (${c.echoCount})`, `✨ 送信済み (${c.echoCount})`, `✨ 울림 보냄 (${c.echoCount})`) : tx(`✨ 给个回响${c.echoCount ? ` (${c.echoCount})` : ''}`, `✨ Send Echo${c.echoCount ? ` (${c.echoCount})` : ''}`, `✨ 響きを送る${c.echoCount ? ` (${c.echoCount})` : ''}`, `✨ 울림 보내기${c.echoCount ? ` (${c.echoCount})` : ''}`) }}
                  </button>
                </span>
              </div>
            </article>
          </section>

          <TeamProjectsBoard
            v-else-if="activeTab === 'projects'"
            :detail="teams.activeTeam"
            :today="today"
            :my-user-id="myUserId"
            :initial-project-id="initialProjectId"
          />

          <section v-else-if="activeTab === 'tasks'" class="team-section">
            <form class="surface quick-team-task" @submit.prevent="submitQuickTask">
              <input
                v-model="quickTaskTitle"
                type="text"
                maxlength="200"
                :placeholder="tx('添加一件小队共同任务，回车保存…', 'Add a shared squad task, press Enter to save…', '小隊の共有タスクを追加（Enterで保存）…', '소대 공동 할 일 추가 (Enter로 저장)…')"
                :disabled="teams.busy"
              />
              <label class="claim-toggle">
                <input v-model="quickAssignToMe" type="checkbox" />
                <span>{{ tx('我来认领', 'Claim for me', '自分が担当', '내가 맡기') }}</span>
              </label>
              <button type="submit" class="button" :disabled="teams.busy || !quickTaskTitle.trim()">{{ tx('添加', 'Add', '追加', '추가') }}</button>
            </form>
            <p v-if="!teams.activeTeam.tasks.length" class="surface empty-card muted">
              {{ tx('还没有共享任务。认领后的任务会自动显示在「今天」页的小队待办条里。', 'No shared tasks yet. Tasks you claim appear automatically in your Squad Tasks strip on Today.', '共有タスクはまだありません。担当になったタスクは「今日」画面にも表示されます。', '아직 공동 할 일이 없습니다. 내가 맡은 할 일은 「오늘」 화면의 소대 할 일 바에 자동 표시됩니다.') }}
            </p>
            <div v-else class="team-task-list">
              <article
                v-for="task in teams.activeTeam.tasks"
                :key="task.id"
                class="surface team-task-row"
                :class="{ done: task.status === 'done' }"
              >
                <input
                  type="checkbox"
                  :checked="task.status === 'done'"
                  :disabled="teams.busy"
                  @change="teams.updateTask(teams.activeTeam.team.id, task.id, { status: task.status === 'done' ? 'todo' : 'done' }, today)"
                />
                <div class="team-task-main">
                  <strong>{{ task.title }}</strong>
                  <div class="team-task-meta muted">
                    <span v-if="task.projectTitle">{{ tx(`项目：${task.projectTitle}`, `Project: ${task.projectTitle}`, `プロジェクト：${task.projectTitle}`, `프로젝트: ${task.projectTitle}`) }}</span>
                    <span v-if="task.stageTitle">{{ task.stageTitle }}</span>
                    <span v-if="task.status === 'doing'">{{ tx('进行中', 'In Progress', '進行中', '진행 중') }}</span>
                    <span v-if="task.assigneeName">{{ tx(`认领：${task.assigneeName}`, `Claimed: ${task.assigneeName}`, `担当：${task.assigneeName}`, `담당: ${task.assigneeName}`) }}</span>
                    <span v-if="task.status === 'done' && task.completedByName">{{ tx(`已完成 · ${task.completedByName}`, `Done · ${task.completedByName}`, `完了 · ${task.completedByName}`, `완료 · ${task.completedByName}`) }}</span>
                    <span v-if="task.dueOn">{{ tx(`截止 ${task.dueOn}`, `Due ${task.dueOn}`, `期限 ${task.dueOn}`, `마감 ${task.dueOn}`) }}</span>
                    <span v-else-if="task.scheduledOn">{{ task.scheduledOn }}</span>
                  </div>
                </div>
                <div class="team-task-actions">
                  <button
                    v-if="task.status !== 'done'"
                    type="button"
                    class="text-button"
                    :disabled="teams.busy"
                    @click="teams.updateTask(teams.activeTeam.team.id, task.id, { status: task.status === 'doing' ? 'todo' : 'doing' }, today)"
                  >
                    {{ task.status === 'doing' ? tx('暂停', 'Pause', '一時停止', '일시중지') : tx('开始做', 'Start', '着手する', '시작하기') }}
                  </button>
                  <button
                    v-if="task.status !== 'done'"
                    type="button"
                    class="text-button"
                    :disabled="teams.busy"
                    @click="teams.updateTask(teams.activeTeam.team.id, task.id, task.assigneeUserId === myUserId ? { unclaim: true } : { claim: true }, today)"
                  >
                    {{ task.assigneeUserId === myUserId ? tx('取消认领', 'Unclaim', '担当解除', '담당 해제') : tx('我来认领', 'Claim', '担当する', '내가 맡기') }}
                  </button>
                  <button
                    v-if="teams.activeTeam.team.myRole === 'owner' || task.createdBy === myUserId"
                    type="button"
                    class="text-button danger-text"
                    :disabled="teams.busy"
                    @click="teams.deleteTask(teams.activeTeam.team.id, task.id, today)"
                  >
                    {{ tx('删除', 'Delete', '削除', '삭제') }}
                  </button>
                </div>
              </article>
            </div>
          </section>

          <section v-else-if="activeTab === 'rewards'" class="team-section">
            <div class="section-bar">
              <span class="muted">{{ tx('全队一起攒进度，达成后兑现共同心愿', 'Pool progress together across the squad and redeem shared wishes', '小隊全員で達成を積み重ねて、共同のご褒美を叶えましょう', '소대원 모두가 함께 진도를 모아 공동 소원을 달성해 보세요') }}</span>
              <button class="button secondary" :disabled="teams.busy" @click="openRewardDialog">
                {{ tx('＋ 设定小队心愿', '+ Set Squad Wish', '＋ 共同ご褒美を設定', '＋ 소대 소원 설정') }}
              </button>
            </div>
            <p v-if="!teams.activeTeam.rewards.length" class="surface empty-card muted">
              {{ tx('还没有小队共同心愿。比如“全队累计点亮 30 人次 → 周末一起吃顿火锅”。', 'No shared squad wishes yet — e.g. “30 total squad check-ins → Weekend hotpot dinner together!”', 'まだ共同のご褒美がありません（例：「小隊で累計30回達成 → 週末にみんなで食事会」）。', '아직 소대 공동 소원이 없습니다. 예: “소대 누적 30회 인증 → 주말에 다 같이 맛있는 식사!”') }}
            </p>
            <article
              v-for="reward in teams.activeTeam.rewards"
              :key="reward.id"
              class="surface team-reward-card"
              :class="{ unlocked: reward.unlocked && reward.status === 'active' }"
            >
              <div class="team-reward-top">
                <div>
                  <span class="reward-tag" :class="{ redeemed: reward.status === 'redeemed' }">
                    {{
                      reward.status === 'redeemed'
                        ? tx(`已兑现 · ${reward.redeemedOn ?? ''}`, `Redeemed · ${reward.redeemedOn ?? ''}`, `交換済み · ${reward.redeemedOn ?? ''}`, `교환됨 · ${reward.redeemedOn ?? ''}`)
                        : reward.unlocked
                          ? tx('✨ 已达成可兑现', '✨ Ready to Redeem', '✨ 達成・交換可能', '✨ 달성 · 교환 가능')
                          : tx('🎁 共同心愿', '🎁 Shared Wish', '🎁 共同ご褒美', '🎁 공동 소원')
                    }}
                  </span>
                  <h3>{{ reward.title }}</h3>
                  <p class="muted habit-meta">
                    {{
                      reward.targetKind === 'tasks_done'
                        ? tx(`共享任务已完成 ${reward.currentCount} / ${reward.targetCount} 件`, `Shared tasks done: ${reward.currentCount} / ${reward.targetCount}`, `共有タスク完了 ${reward.currentCount} / ${reward.targetCount} 件`, `공동 할 일 완료 ${reward.currentCount} / ${reward.targetCount}개`)
                        : tx(`全队累计点亮 ${reward.currentCount} / ${reward.targetCount} 人次`, `Squad check-ins: ${reward.currentCount} / ${reward.targetCount}`, `小隊累計達成 ${reward.currentCount} / ${reward.targetCount} 回`, `소대 누적 인증 ${reward.currentCount} / ${reward.targetCount}회`)
                    }}
                  </p>
                  <p v-if="reward.note" class="muted habit-meta">
                    {{ reward.status === 'redeemed' ? `“${reward.note}”` : reward.note }}
                  </p>
                </div>
                <div class="team-habit-actions">
                  <button
                    v-if="reward.status === 'active' && reward.unlocked"
                    type="button"
                    class="redeem-btn"
                    :disabled="teams.busy"
                    @click="openRedeem(reward)"
                  >
                    {{ tx('✨ 兑现心愿', '✨ Redeem Wish', '✨ ご褒美を交換', '✨ 소원 교환') }}
                  </button>
                  <button
                    v-if="teams.activeTeam.team.myRole === 'owner' || reward.createdBy === myUserId"
                    type="button"
                    class="text-button danger-text"
                    :disabled="teams.busy"
                    @click="teams.deleteReward(teams.activeTeam.team.id, reward.id, today)"
                  >
                    {{ tx('删除', 'Delete', '削除', '삭제') }}
                  </button>
                </div>
              </div>
              <div v-if="reward.status === 'active'" class="reward-track">
                <div
                  class="reward-fill"
                  :style="{ width: `${Math.min(100, Math.round((reward.currentCount / Math.max(1, reward.targetCount)) * 100))}%` }"
                ></div>
              </div>
            </article>
          </section>

          <section v-else class="surface team-echoes">
            <p v-if="!teams.activeTeam.echoes.length" class="muted">{{ tx('小队还没有动态。', 'No squad activity yet.', 'まだアクティビティはありません。', '아직 소대 활동 소식이 없습니다.') }}</p>
            <div v-for="e in teams.activeTeam.echoes" :key="e.id" class="echo-row">
              <strong>{{ e.actorName }}</strong>
              <span>{{ e.message }}</span>
            </div>
          </section>
        </template>
      </template>
    </template>

    <div v-if="createDialogOpen" class="dialog-backdrop" @click.self="createDialogOpen = false">
      <div class="surface modal-card" role="dialog" aria-modal="true">
        <h2>{{ editingTeamId ? tx('编辑小队信息', 'Edit Squad Info', '小隊情報を編集', '소대 정보 편집') : tx('新建回响小队', 'Create Echo Squad', '新しい小隊を作成', '새 울림 소대 만들기') }}</h2>
        <form class="modal-form" @submit.prevent="submitTeam">
          <label class="field">
            <span>{{ tx('小队名称', 'Squad Name', '小隊名', '소대 이름') }}</span>
            <input v-model="teamName" maxlength="60" :placeholder="tx('例如：早起喝水小分队', 'e.g., Morning Hydration Crew', '例：朝活・白湯チーム', '예: 아침 물 마시기 소대')" required />
          </label>
          <label class="field">
            <span>{{ tx('小队口号（可选）', 'Squad Motto (optional)', '合言葉・モットー（任意）', '소대 다짐 (선택)') }}</span>
            <textarea v-model="teamMotto" rows="2" maxlength="200" :placeholder="tx('写一句共同约定', 'A gentle promise you share…', 'みんなの合言葉をひとこと', '함께 나누는 약속 한마디')"></textarea>
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="createDialogOpen = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="teams.busy">{{ tx('保存', 'Save', '保存', '저장') }}</button>
          </div>
        </form>
      </div>
    </div>

    <div v-if="joinDialogOpen" class="dialog-backdrop" @click.self="joinDialogOpen = false">
      <div class="surface modal-card" role="dialog" aria-modal="true">
        <h2>{{ tx('输入邀请码加入小队', 'Join Squad via Invite Code', '招待コードで小隊に参加', '초대코드로 소대 참여') }}</h2>
        <form class="modal-form" @submit.prevent="submitJoin">
          <label class="field">
            <span>{{ tx('6 位小队邀请码', '6-Character Squad Invite Code', '6桁の招待コード', '6자리 소대 초대코드') }}</span>
            <input v-model="inviteCodeInput" maxlength="12" :placeholder="tx('例如：E7K9M2', 'e.g., E7K9M2', '例：E7K9M2', '예: E7K9M2')" required />
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="joinDialogOpen = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="teams.busy">{{ tx('加入小队', 'Join Squad', '参加する', '소대 합류') }}</button>
          </div>
        </form>
      </div>
    </div>

    <div v-if="habitDialogOpen" class="dialog-backdrop" @click.self="habitDialogOpen = false">
      <div class="surface modal-card" role="dialog" aria-modal="true">
        <h2>{{ tx('新建组队习惯', 'New Squad Habit', '共同習慣を作成', '새 소대 습관 만들기') }}</h2>
        <form class="modal-form" @submit.prevent="submitHabit">
          <label class="field">
            <span>{{ tx('习惯名称', 'Habit Name', '習慣の名前', '습관 이름') }}</span>
            <input v-model="habitTitle" maxlength="100" :placeholder="tx('例如：早起喝温水', 'e.g., Drink warm water in the morning', '例：朝起きたら白湯を飲む', '예: 아침 미지근한 물 마시기')" required />
          </label>
          <label class="field">
            <span>{{ tx('说明（可选）', 'Note (optional)', '説明（任意）', '설명 (선택)') }}</span>
            <input v-model="habitNote" maxlength="500" />
          </label>
          <div class="color-row">
            <button
              v-for="c in HABIT_COLORS"
              :key="c"
              type="button"
              class="color-chip"
              :class="{ selected: habitColor === c }"
              @click="habitColor = c"
            >
              {{ habitColorLabelsMap[c] }}
            </button>
          </div>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="habitDialogOpen = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="teams.busy">{{ tx('添加', 'Add', '追加', '추가') }}</button>
          </div>
        </form>
      </div>
    </div>

    <div v-if="rewardDialogOpen && teams.activeTeam" class="dialog-backdrop" @click.self="rewardDialogOpen = false">
      <div class="surface modal-card" role="dialog" aria-modal="true">
        <h2>{{ tx('设定小队共同心愿', 'Set Shared Squad Wish', '小隊の共同ご褒美を設定', '소대 공동 소원 설정') }}</h2>
        <form class="modal-form" @submit.prevent="submitReward">
          <div class="switch-row">
            <button type="button" :aria-pressed="rewardKind === 'habit_checkins'" @click="rewardKind = 'habit_checkins'">
              {{ tx('全队累计打卡人次', 'Squad Habit Check-ins', '小隊の累計達成回数', '소대 누적 습관 인증 수') }}
            </button>
            <button type="button" :aria-pressed="rewardKind === 'tasks_done'" @click="rewardKind = 'tasks_done'">
              {{ tx('共享任务完成件数', 'Shared Tasks Completed', '共有タスクの完了件数', '공동 할 일 완료 개수') }}
            </button>
          </div>
          <label v-if="rewardKind === 'habit_checkins' && teams.activeTeam.habits.length" class="field">
            <span>{{ tx('统计范围', 'Scope', '集計対象', '집계 범위') }}</span>
            <select v-model="rewardHabitId">
              <option value="">{{ tx('全队全部组队习惯', 'All squad habits', 'すべての共同習慣', '소대의 모든 공동 습관') }}</option>
              <option v-for="h in teams.activeTeam.habits" :key="h.id" :value="h.id">{{ h.title }}</option>
            </select>
          </label>
          <label class="field">
            <span>{{ rewardKind === 'tasks_done' ? tx('目标完成任务件数', 'Target Completed Tasks', '目標の完了タスク数', '목표 완료 할 일 수') : tx('目标累计打卡人次', 'Target Cumulative Check-ins', '目標の累計達成回数', '목표 누적 인증 횟수') }}</span>
            <input v-model.number="rewardTarget" type="number" min="1" max="10000" required />
          </label>
          <label class="field">
            <span>{{ tx('达成后一起兑现什么心愿？', 'What shared wish will you celebrate together?', '達成したらみんなで何を叶えますか？', '달성하면 다 같이 어떤 소원을 이룰까요?') }}</span>
            <input v-model="rewardTitle" maxlength="100" :placeholder="tx('例如：周末一起去吃顿火锅', 'e.g., Weekend hotpot dinner together', '例：週末にみんなで美味しい火鍋を食べに行く', '예: 주말에 다 같이 훠궈 먹으러 가기')" required />
          </label>
          <label class="field">
            <span>{{ tx('备注（可选）', 'Notes (optional)', 'メモ（任意）', '메모 (선택)') }}</span>
            <textarea v-model="rewardNote" rows="2" maxlength="500"></textarea>
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="rewardDialogOpen = false">{{ tx('取消', 'Cancel', 'キャンセル', '취소') }}</button>
            <button type="submit" class="button" :disabled="teams.busy">{{ tx('保存心愿', 'Save Wish', 'ご褒美を保存', '소원 저장') }}</button>
          </div>
        </form>
      </div>
    </div>

    <div v-if="redeemingReward" class="dialog-backdrop" @click.self="redeemingReward = null">
      <div class="surface modal-card" role="dialog" aria-modal="true">
        <h2>{{ tx('✨ 兑现小队共同心愿', '✨ Redeem Shared Squad Wish', '✨ 小隊の共同ご褒美を交換', '✨ 소대 공동 소원 교환') }}</h2>
        <p><strong>{{ redeemingReward.title }}</strong></p>
        <form class="modal-form" @submit.prevent="confirmRedeem">
          <label class="field">
            <span>{{ tx('全队兑现感言（可选）', 'Squad Celebration Note (optional)', 'みんなの感想メモ（任意）', '소대 교환 소감 (선택)') }}</span>
            <textarea v-model="redeemNote" rows="3" maxlength="500" :placeholder="tx('记录这份属于大家的回响', 'Record this shared echo together…', 'みんなの達成の思い出を書き留めましょう', '모두가 함께 만든 따뜻한 울림을 기록해 보세요')"></textarea>
          </label>
          <div class="modal-actions">
            <button type="button" class="button secondary" @click="redeemingReward = null">{{ tx('稍后再兑', 'Later', 'あとにする', '나중에 교환') }}</button>
            <button type="submit" class="button redeem-btn" :disabled="teams.busy">{{ tx('确认兑现', 'Confirm & Redeem', '交換を確定', '교환 확정') }}</button>
          </div>
        </form>
      </div>
    </div>
    <BottomHorizonScene scene="habits" position="center 55%" :height="220" />
  </div>
</template>

<style scoped>
.teams-guest {
  padding: 42px 24px;
  text-align: center;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 10px;
}
.teams-guest h2 {
  margin: 0;
  font-family: var(--font-journal);
}
.teams-guest p {
  margin: 0;
  max-width: 460px;
}
.teams-empty-actions {
  display: flex;
  gap: 10px;
  margin-top: 8px;
}
.team-selector {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin-bottom: 14px;
}
.team-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 7px 14px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--ink);
  font: inherit;
  font-size: 13px;
  cursor: pointer;
}
.team-pill.active {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.reward-dot {
  width: 7px;
  height: 7px;
  border-radius: 999px;
  background: #d49c2c;
}
.team-header-card {
  padding: 18px 20px;
  display: grid;
  gap: 12px;
  margin-bottom: 16px;
}
.team-header-top {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  flex-wrap: wrap;
  gap: 12px;
}
.team-title-row {
  display: flex;
  align-items: center;
  gap: 8px;
}
.team-title-row h2 {
  margin: 0;
  font-family: var(--font-journal);
}
.role-badge {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
}
.team-motto {
  margin: 4px 0 0;
  font-size: 13px;
}
.team-header-actions {
  display: inline-flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
}
.invite-chip {
  padding: 6px 12px;
  border-radius: 10px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12.5px;
  cursor: pointer;
}
.team-members-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.member-chip {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 4px 10px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  font-size: 12px;
}
.member-kick {
  border: 0;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  padding: 0 2px;
}
.team-subtabs {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 6px;
  padding: 4px;
  border-radius: 12px;
  background: var(--surface);
  border: 1px solid var(--line);
  margin-bottom: 14px;
}
.team-subtabs button {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 7px 13px;
  border: 0;
  border-radius: 8px;
  background: transparent;
  color: var(--muted);
  font: inherit;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
}
.team-subtabs button.active {
  background: var(--accent-soft);
  color: var(--accent);
}
.tab-badge {
  min-width: 18px;
  height: 18px;
  padding: 0 5px;
  border-radius: 999px;
  background: #b57f24;
  color: #fff;
  font-size: 11px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.team-section {
  display: grid;
  gap: 12px;
}
.section-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 10px;
  font-size: 13px;
}
.empty-card {
  padding: 22px;
  margin: 0;
}
.team-habit-card,
.team-reward-card {
  padding: 16px 18px;
  display: grid;
  gap: 10px;
}
.team-reward-card.unlocked {
  border-color: color-mix(in srgb, #b57f24 55%, var(--line));
  background: color-mix(in srgb, #f5c96b 12%, var(--surface));
}
.team-habit-top,
.team-reward-top {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
  flex-wrap: wrap;
}
.team-habit-title {
  display: flex;
  align-items: center;
  gap: 8px;
}
.team-habit-title h3,
.team-reward-top h3 {
  margin: 0;
  font-family: var(--font-journal);
  font-size: 17px;
}
.habit-dot {
  width: 10px;
  height: 10px;
  border-radius: 999px;
  background: var(--habit-accent);
}
.habit-note,
.habit-meta {
  margin: 4px 0 0;
  font-size: 12.5px;
}
.team-habit-actions {
  display: inline-flex;
  align-items: center;
  gap: 10px;
}
.checkin-pill {
  padding: 7px 14px;
  border-radius: 999px;
  border: 1px solid var(--habit-accent);
  background: var(--habit-accent);
  color: #fff;
  font: inherit;
  font-size: 12.5px;
  font-weight: 600;
  cursor: pointer;
}
.checkin-pill.done {
  background: color-mix(in srgb, var(--habit-accent) 14%, transparent);
  color: var(--habit-accent);
  cursor: default;
}
.checkin-wall {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.checkin-member-chip {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 5px 10px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  font-size: 12px;
}
.echo-btn {
  border: 0;
  background: transparent;
  color: var(--habit-accent);
  font: inherit;
  font-size: 11.5px;
  font-weight: 600;
  cursor: pointer;
}
.echo-btn.echoed {
  color: #b57f24;
  cursor: default;
}
.quick-team-task {
  padding: 10px 14px;
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
}
.quick-team-task input[type='text'] {
  flex: 1 1 220px;
}
.claim-toggle {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 12.5px;
}
.team-task-list {
  display: grid;
  gap: 8px;
}
.team-task-row {
  padding: 12px 14px;
  display: flex;
  align-items: center;
  gap: 12px;
}
.team-task-row.done strong {
  text-decoration: line-through;
  color: var(--muted);
}
.team-task-main {
  flex: 1;
  min-width: 0;
}
.team-task-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  font-size: 12px;
  margin-top: 2px;
}
.team-task-actions {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.reward-tag {
  display: inline-block;
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, #b57f24 16%, transparent);
  color: #9d6a14;
  margin-bottom: 4px;
}
.reward-tag.redeemed {
  background: color-mix(in srgb, #4d7c60 15%, transparent);
  color: #4d7c60;
}
.redeem-btn {
  padding: 7px 14px;
  border-radius: 999px;
  border: 1px solid #b57f24;
  background: #b57f24;
  color: #fff;
  font: inherit;
  font-size: 12.5px;
  font-weight: 600;
  cursor: pointer;
}
.reward-track {
  height: 6px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  overflow: hidden;
}
.reward-fill {
  height: 100%;
  background: #c58a24;
  border-radius: 999px;
}
.team-echoes {
  padding: 16px 18px;
  display: grid;
  gap: 10px;
}
.echo-row {
  display: flex;
  gap: 8px;
  font-size: 13px;
  padding-bottom: 8px;
  border-bottom: 1px dashed var(--line);
}
.echo-row:last-child {
  padding-bottom: 0;
  border-bottom: 0;
}
.danger-text {
  color: var(--danger, #b84239);
}
.dialog-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(20, 32, 48, 0.34);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 20px;
  z-index: 75;
}
.modal-card {
  width: min(460px, 100%);
  padding: 22px 24px;
}
.modal-card h2 {
  margin: 0 0 14px;
  font-family: var(--font-journal);
}
.modal-form {
  display: grid;
  gap: 12px;
}
.color-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.color-chip {
  padding: 5px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.color-chip.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.modal-actions {
  display: flex;
  justify-content: flex-end;
  gap: 10px;
  margin-top: 6px;
}
</style>
