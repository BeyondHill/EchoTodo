<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import type { Project, ProjectStatus, Reward } from '../domain/model.ts';
import { featuredProjectReward } from '../domain/rewards.ts';
import { projectColorHex, projectHealthSummary } from '../domain/projects.ts';
import { localDate } from '../domain/views.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import { useTeams } from '../state/useTeams.ts';
import { useAccount } from '../state/useAccount.ts';
import UiIcon from '../components/UiIcon.vue';
import ProjectPanel from '../components/ProjectPanel.vue';
import InviteCollaborateDialog from '../components/InviteCollaborateDialog.vue';
import RewardBanner from '../components/RewardBanner.vue';
import RewardDialog from '../components/RewardDialog.vue';
import RedeemRewardDialog from '../components/RedeemRewardDialog.vue';
import BottomHorizonScene from '../components/BottomHorizonScene.vue';
import AnimatedSprout from '../components/AnimatedSprout.vue';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const store = useWorkspace();
const focus = usePomodoro();
const teams = useTeams();
const account = useAccount();
const route = useRoute();
const router = useRouter();
const { tx, projectStatusMap } = useWorkspaceI18n();

const nowTick = ref(Date.now());
let dayClock: ReturnType<typeof setInterval> | undefined;
const today = computed(() => localDate(new Date(nowTick.value)));
const statusFilter = ref<'all' | ProjectStatus>('active');
const form = ref(false);
const current = ref<Project>();
const collabProject = ref<Project | null>(null);
const rewardForm = ref(false);
const editingReward = ref<Reward | null>(null);
const rewardProjectId = ref<string | null>(null);
const redeemingReward = ref<Reward | null>(null);

const names = computed(() => projectStatusMap.value);

const filterTabs = computed<{ id: 'all' | ProjectStatus; label: string }[]>(() => [
  { id: 'active', label: projectStatusMap.value.active },
  { id: 'paused', label: projectStatusMap.value.paused },
  { id: 'completed', label: projectStatusMap.value.completed },
  { id: 'archived', label: projectStatusMap.value.archived },
  { id: 'all', label: tx('全部', 'All', 'すべて', '전체') },
]);

const focusRecords = computed(() => (focus.ready && !focus.error ? focus.state.records : []));

const allItems = computed(() =>
  store.state.projects.map((project) => ({
    project,
    reward: featuredProjectReward(store.state, project.id),
    health: projectHealthSummary(store.state, project, today.value, focusRecords.value),
    accent: projectColorHex(project.color),
  })),
);

const countsByStatus = computed(() => {
  const counts: Record<'all' | ProjectStatus, number> = {
    all: allItems.value.length,
    active: 0,
    paused: 0,
    completed: 0,
    archived: 0,
  };
  for (const item of allItems.value) {
    counts[item.project.status]++;
  }
  return counts;
});

const items = computed(() => {
  if (statusFilter.value === 'all') return allItems.value;
  return allItems.value.filter((i) => i.project.status === statusFilter.value);
});

onMounted(() => {
  dayClock = setInterval(() => {
    nowTick.value = Date.now();
  }, 30000);
  if (account.user) {
    void teams.refreshMyProjects(today.value);
  }
  if (countsByStatus.value.active === 0 && allItems.value.length > 0) {
    statusFilter.value = 'all';
  }
});
onUnmounted(() => {
  if (dayClock) clearInterval(dayClock);
});

function dueBadge(daysRemaining: number | null, status: ProjectStatus): { text: string; overdue: boolean } | null {
  if (daysRemaining === null || status === 'completed' || status === 'archived') return null;
  if (daysRemaining < 0)
    return {
      text: tx(`已逾期 ${Math.abs(daysRemaining)} 天`, `${Math.abs(daysRemaining)}d overdue`, `${Math.abs(daysRemaining)}日超過`, `${Math.abs(daysRemaining)}일 지남`),
      overdue: true,
    };
  if (daysRemaining === 0) return { text: tx('今天截止', 'Due today', '今日期限', '오늘 마감'), overdue: false };
  return { text: tx(`剩 ${daysRemaining} 天`, `${daysRemaining}d left`, `残り${daysRemaining}日`, `${daysRemaining}일 남음`), overdue: false };
}

function open(project?: Project) {
  current.value = project;
  form.value = true;
}

function openProjectReward(project: Project, reward?: Reward) {
  editingReward.value = reward ?? null;
  rewardProjectId.value = project.id;
  rewardForm.value = true;
}

watch(
  () => route.query.new,
  (value) => {
    if (value === '1') {
      open();
      void router.replace('/projects');
    }
  },
  { immediate: true },
);

function saved(id: string) {
  form.value = false;
  void router.push('/projects/' + encodeURIComponent(id));
}
</script>

<template>
  <div class="sketch-workspace projects-page">
    <header class="page-heading">
      <div>
        <h1>{{ tx('我的项目', 'My Projects', 'マイプロジェクト', '내 프로젝트') }}</h1>
        <p class="muted text-sm">{{ tx('个人目标与多人协作项目统一管理，支持看板、路线图与小队共创。', 'Organize personal goals and squad projects with checklist, Kanban, and roadmap views.', '個人目標もチーム制作もひとつに。リスト・カンバン・ロードマップで管理できます。', '개인 목표와 소대 협업 프로젝트를 리스트, 칸반, 로드맵으로 한곳에서 관리하세요.') }}</p>
      </div>
      <button class="button create-task" :aria-label="tx('新建项目', 'New Project', '新規プロジェクト', '새 프로젝트')" @click="open()">
        <UiIcon name="plus" /><span>{{ tx('新建项目', 'New Project', '新規プロジェクト', '새 프로젝트') }}</span>
      </button>
    </header>

    <div v-if="allItems.length" class="project-filter-bar" role="tablist" :aria-label="tx('按项目状态筛选', 'Filter by project status', 'プロジェクト状態で絞り込み', '프로젝트 상태별 필터')">
      <button
        v-for="tab in filterTabs"
        :key="tab.id"
        type="button"
        role="tab"
        class="filter-pill"
        :class="{ active: statusFilter === tab.id }"
        @click="statusFilter = tab.id"
      >
        <span>{{ tab.label }}</span>
        <small>{{ countsByStatus[tab.id] }}</small>
      </button>
    </div>

    <div v-if="items.length" class="projects-grid">
      <article
        v-for="{ project, reward, health, accent } in items"
        :key="project.id"
        class="project-card-v2"
        :style="{ '--proj-accent': accent }"
      >
        <RouterLink :to="'/projects/' + encodeURIComponent(project.id)" class="project-card-link">
          <div class="project-card-head">
            <span class="status-pill">{{ names[project.status] }}</span>
            <span
              v-if="dueBadge(health.daysRemaining, project.status)"
              class="due-pill"
              :class="{ overdue: dueBadge(health.daysRemaining, project.status)!.overdue }"
            >
              {{ dueBadge(health.daysRemaining, project.status)!.text }}
            </span>
          </div>
          <h2>{{ project.title }}</h2>
          <p v-if="project.description" class="project-desc">{{ project.description }}</p>

          <div class="project-metrics">
            <span>{{ tx(`${health.done} / ${health.total} 件完成`, `${health.done} / ${health.total} done`, `${health.done} / ${health.total} 完了`, `${health.done} / ${health.total} 완료`) }}</span>
            <span v-if="health.stagesTotal">{{ tx(`${health.stagesDone}/${health.stagesTotal} 阶段`, `${health.stagesDone}/${health.stagesTotal} stages`, `${health.stagesDone}/${health.stagesTotal} 段階`, `${health.stagesDone}/${health.stagesTotal} 단계`) }}</span>
            <span v-if="health.focusMinutes">{{ tx(`专注 ${health.focusMinutes} 分钟`, `${health.focusMinutes}m focus`, `集中 ${health.focusMinutes}分`, `집중 ${health.focusMinutes}분`) }}</span>
            <span v-if="health.overdue" class="overdue-text">{{ tx(`${health.overdue} 逾期`, `${health.overdue} overdue`, `${health.overdue} 超過`, `${health.overdue} 지연`) }}</span>
          </div>
          <progress :max="health.total || 1" :value="health.done" :aria-label="project.title"></progress>

          <p v-if="health.nextStepTask" class="next-step-hint">
            <small>{{ tx('下一步', 'Next', '次の一歩', '다음 단계') }}</small>
            <span>{{ health.nextStepTask.title }}</span>
          </p>
        </RouterLink>

        <div v-if="reward" class="project-reward-slot">
          <RewardBanner
            :reward="reward"
            :state="store.state"
            :saving="store.saving"
            compact
            editable
            @redeem="redeemingReward = $event"
            @edit="openProjectReward(project, $event)"
          />
        </div>
        <div class="project-card-foot">
          <button
            v-if="!reward && project.status !== 'archived'"
            type="button"
            class="text-button"
            :disabled="store.saving"
            @click="openProjectReward(project)"
          >
            🎁 {{ tx('设完工奖励', 'Set Reward', '達成ご褒美を設定', '완료 보상 설정') }}
          </button>
          <button
            v-if="project.status !== 'archived'"
            type="button"
            class="text-button"
            :disabled="store.saving"
            @click="collabProject = project"
          >
            👥 {{ tx('邀请协作', 'Collaborate', 'メンバー招待', '협업 초대') }}
          </button>
        </div>
        <button class="plain-icon card-edit-btn" :aria-label="project.title" @click="open(project)">
          <UiIcon name="edit" />
        </button>
      </article>
    </div>

    <div v-else-if="allItems.length" class="surface empty-filter-card muted">
      {{ tx('当前筛选下还没有项目。', 'No projects under this status filter.', 'この状態のプロジェクトはありません。', '해당 상태의 프로젝트가 없습니다.') }}
      <button type="button" class="text-button" @click="statusFilter = 'all'">{{ tx('查看全部项目', 'View all projects', 'すべて表示', '전체 보기') }}</button>
    </div>

    <div v-else class="quiet-empty">
      <AnimatedSprout :size="96" />
      <h2>{{ tx('还没有项目', 'No projects yet', 'まだプロジェクトがありません', '아직 프로젝트가 없습니다') }}</h2>
      <p>{{ tx('把同一个目标下的任务放在一起，可以从手帐模板开始。', 'Group related tasks under one calm goal, starting from a template or blank page.', '同じ目標のタスクをまとめて管理しましょう。テンプレートからも始められます。', '같은 목표의 할 일을 한곳에 모아 템플릿으로 가볍게 시작해 보세요.') }}</p>
      <button class="text-button" @click="open()">{{ tx('创建第一个项目', 'Create Your First Project', '最初のプロジェクトを作成', '첫 프로젝트 만들기') }}</button>
    </div>

    <section v-if="account.user && teams.myProjects.length" class="team-projects-summary">
      <div class="section-heading">
        <h2>{{ tx('小队协作项目', 'Squad Projects', '小隊の共同プロジェクト', '소대 협업 프로젝트') }}</h2>
        <RouterLink to="/teams" class="text-button">{{ tx('前往小队', 'Open Squads', '小隊へ', '소대로 이동') }}</RouterLink>
      </div>
      <div class="team-projects-grid">
        <RouterLink
          v-for="item in teams.myProjects"
          :key="`${item.teamId}-${item.project.id}`"
          :to="{ path: '/teams', query: { team: item.teamId, project: item.project.id } }"
          class="surface team-project-card"
          :style="{ '--proj-accent': projectColorHex(item.project.color) }"
        >
          <div class="team-proj-top">
            <span class="team-tag">{{ item.teamName }}</span>
            <small class="muted">{{ names[item.project.status] }}</small>
          </div>
          <h3>{{ item.project.title }}</h3>
          <p v-if="item.project.description" class="muted team-proj-desc">{{ item.project.description }}</p>
          <div class="team-proj-meta muted">
            <span>{{ tx(`${item.project.doneTasks} / ${item.project.totalTasks} 完成`, `${item.project.doneTasks} / ${item.project.totalTasks} done`, `${item.project.doneTasks} / ${item.project.totalTasks} 完了`, `${item.project.doneTasks} / ${item.project.totalTasks} 완료`) }}</span>
            <span v-if="item.project.doingTasks">{{ tx(`${item.project.doingTasks} 进行中`, `${item.project.doingTasks} in progress`, `${item.project.doingTasks} 進行中`, `${item.project.doingTasks} 진행 중`) }}</span>
            <span v-if="item.project.overdueTasks" class="overdue-text">{{ tx(`${item.project.overdueTasks} 逾期`, `${item.project.overdueTasks} overdue`, `${item.project.overdueTasks} 超過`, `${item.project.overdueTasks} 지연`) }}</span>
            <span v-if="item.project.dueOn">{{ tx(`截止 ${item.project.dueOn.slice(5)}`, `Due ${item.project.dueOn.slice(5)}`, `期限 ${item.project.dueOn.slice(5)}`, `마감 ${item.project.dueOn.slice(5)}`) }}</span>
          </div>
          <progress :max="item.project.totalTasks || 1" :value="item.project.doneTasks"></progress>
        </RouterLink>
      </div>
    </section>

    <ProjectPanel v-if="form" :project="current" @close="form = false" @saved="saved" />
    <InviteCollaborateDialog v-if="collabProject" :project="collabProject" @close="collabProject = null" />
    <RewardDialog
      v-if="rewardForm"
      :reward="editingReward"
      default-target-kind="project"
      :default-target-id="rewardProjectId"
      @close="rewardForm = false"
      @saved="rewardForm = false"
    />
    <RedeemRewardDialog
      v-if="redeemingReward"
      :reward="redeemingReward"
      @close="redeemingReward = null"
      @redeemed="redeemingReward = null"
    />
    <BottomHorizonScene scene="projects" position="center 34%" :height="230" />
  </div>
</template>

<style scoped>
.project-filter-bar {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 16px;
}
.filter-pill {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 6px 12px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font: inherit;
  font-size: 13px;
  cursor: pointer;
}
.filter-pill.active {
  border-color: var(--accent);
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 600;
}
.project-card-v2 {
  position: relative;
  border-left: 4px solid var(--proj-accent, var(--accent));
}
.project-card-head {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 6px;
  padding-right: 28px;
}
.status-pill,
.due-pill {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--proj-accent, var(--accent)) 14%, transparent);
  color: var(--proj-accent, var(--accent));
}
.due-pill {
  background: var(--page);
  color: var(--muted);
  border: 1px solid var(--line);
}
.due-pill.overdue,
.overdue-text {
  color: #c06a4b;
  border-color: color-mix(in srgb, #c06a4b 45%, transparent);
  font-weight: 600;
}
.project-desc {
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.project-metrics {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 12px;
  color: var(--muted);
  margin: 6px 0 4px;
}
.next-step-hint {
  margin: 8px 0 0;
  padding: 6px 9px;
  border-radius: 9px;
  background: var(--page);
  display: flex;
  align-items: center;
  gap: 6px;
  font-size: 12px;
}
.next-step-hint small {
  flex-shrink: 0;
  font-weight: 700;
  color: var(--proj-accent, var(--accent));
}
.next-step-hint span {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.project-reward-slot {
  margin-top: 10px;
}
.project-card-foot {
  margin-top: 8px;
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  justify-content: flex-start;
}
.empty-filter-card {
  padding: 26px 20px;
  text-align: center;
  font-size: 13.5px;
}
.team-projects-summary {
  margin-top: 28px;
  display: grid;
  gap: 12px;
}
.team-projects-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
  gap: 12px;
}
.team-project-card {
  padding: 15px 16px;
  display: grid;
  gap: 6px;
  text-decoration: none;
  color: inherit;
  border-left: 4px solid var(--proj-accent, var(--accent));
}
.team-proj-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
}
.team-tag {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
}
.team-project-card h3 {
  margin: 2px 0 0;
  font-size: 15px;
}
.team-proj-desc {
  margin: 0;
  font-size: 12.5px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.team-proj-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  font-size: 12px;
}
</style>
