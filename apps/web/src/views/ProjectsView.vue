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

const store = useWorkspace();
const focus = usePomodoro();
const teams = useTeams();
const account = useAccount();
const route = useRoute();
const router = useRouter();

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

const names: Record<ProjectStatus, string> = {
  active: '进行中',
  paused: '暂歇',
  completed: '已完成',
  archived: '已归档',
};

const filterTabs: { id: 'all' | ProjectStatus; label: string }[] = [
  { id: 'active', label: '进行中' },
  { id: 'paused', label: '暂歇' },
  { id: 'completed', label: '已完成' },
  { id: 'archived', label: '已归档' },
  { id: 'all', label: '全部' },
];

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
  if (daysRemaining < 0) return { text: `已逾期 ${Math.abs(daysRemaining)} 天`, overdue: true };
  if (daysRemaining === 0) return { text: '今天截止', overdue: false };
  return { text: `剩 ${daysRemaining} 天`, overdue: false };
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
        <h1>我的项目</h1>
        <p class="muted text-sm">个人目标与多人协作项目统一管理，支持看板、路线图与小队共创。</p>
      </div>
      <button class="button create-task" aria-label="新建项目" @click="open()">
        <UiIcon name="plus" /><span>新建项目</span>
      </button>
    </header>

    <div v-if="allItems.length" class="project-filter-bar" role="tablist" aria-label="按项目状态筛选">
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
            <span>{{ health.done }} / {{ health.total }} 件完成</span>
            <span v-if="health.stagesTotal">{{ health.stagesDone }}/{{ health.stagesTotal }} 阶段</span>
            <span v-if="health.focusMinutes">专注 {{ health.focusMinutes }} 分钟</span>
            <span v-if="health.overdue" class="overdue-text">{{ health.overdue }} 逾期</span>
          </div>
          <progress :max="health.total || 1" :value="health.done" :aria-label="project.title + '进度'"></progress>

          <p v-if="health.nextStepTask" class="next-step-hint">
            <small>下一步</small>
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
            🎁 设完工奖励
          </button>
          <button
            v-if="project.status !== 'archived'"
            type="button"
            class="text-button"
            :disabled="store.saving"
            @click="collabProject = project"
          >
            👥 邀请协作
          </button>
        </div>
        <button class="plain-icon card-edit-btn" :aria-label="'编辑项目 ' + project.title" @click="open(project)">
          <UiIcon name="edit" />
        </button>
      </article>
    </div>

    <div v-else-if="allItems.length" class="surface empty-filter-card muted">
      当前「{{ filterTabs.find((t) => t.id === statusFilter)?.label }}」下还没有项目。
      <button type="button" class="text-button" @click="statusFilter = 'all'">查看全部项目</button>
    </div>

    <div v-else class="quiet-empty">
      <AnimatedSprout :size="96" />
      <h2>还没有项目</h2>
      <p>把同一个目标下的任务放在一起，可以从手帐模板开始。</p>
      <button class="text-button" @click="open()">创建第一个项目</button>
    </div>

    <section v-if="account.user && teams.myProjects.length" class="team-projects-summary">
      <div class="section-heading">
        <h2>小队协作项目</h2>
        <RouterLink to="/teams" class="text-button">前往小队</RouterLink>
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
            <span>{{ item.project.doneTasks }} / {{ item.project.totalTasks }} 完成</span>
            <span v-if="item.project.doingTasks">{{ item.project.doingTasks }} 进行中</span>
            <span v-if="item.project.overdueTasks" class="overdue-text">{{ item.project.overdueTasks }} 逾期</span>
            <span v-if="item.project.dueOn">截止 {{ item.project.dueOn.slice(5) }}</span>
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
