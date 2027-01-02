<script setup lang="ts">
import LanguageSwitcher from './components/LanguageSwitcher.vue';
import type { Task } from './domain/model.ts';
import { computed, defineAsyncComponent, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useWorkspace } from './state/useWorkspace.ts';
import { selectTasks, localDate } from './domain/views.ts';
import { unlockedRewardsCount } from './domain/rewards.ts';
import { projectColorHex } from './domain/projects.ts';
import UiIcon from './components/UiIcon.vue';
import type { IconName } from './components/UiIcon.vue';
import { startTheme, useTheme } from './state/useTheme.ts';
import { usePomodoro } from './state/usePomodoro.ts';
import { useAccount } from './state/useAccount.ts';
import { useTeams } from './state/useTeams.ts';
import { useHabitHall } from './state/useHabitHall.ts';
import { useJournal } from './state/useJournal.ts';
import { useWorkspaceI18n } from './i18n/workspace.ts';

const TdConfigProvider = defineAsyncComponent(() => import('./components/TdConfigProvider.vue'));
const SearchDialog = defineAsyncComponent(() => import('./components/SearchDialog.vue'));
const EchoInboxDialog = defineAsyncComponent(() => import('./components/EchoInboxDialog.vue'));
const TaskReminders = defineAsyncComponent(() => import('./components/TaskReminders.vue'));
const TaskForm = defineAsyncComponent(() => import('./components/TaskForm.vue'));
const FocusBar = defineAsyncComponent(() => import('./components/FocusBar.vue'));
const EntertainmentNotice = defineAsyncComponent(() => import('./components/EntertainmentNotice.vue'));

const store = useWorkspace();
const account = useAccount();
const teams = useTeams();
const habitHall = useHabitHall();
const journal = useJournal();
const route = useRoute();
const focus = usePomodoro();
const { locale, tx, homeMarketingPath } = useWorkspaceI18n();

const searching = ref(false);
const inboxOpen = ref(false);
const mobileMenuOpen = ref(false);
const editing = shallowRef<Task>();
const shortcut = navigator.platform.includes('Mac') ? '⌘ K' : 'Ctrl K';

watch(
  () => account.sessionId,
  () => {
    searching.value = false;
    inboxOpen.value = false;
    mobileMenuOpen.value = false;
    editing.value = undefined;
  },
);

function openTask(task: Task) {
  searching.value = false;
  editing.value = task;
}

const isLanding = computed(() => Boolean(route.meta.standalone || route.meta.landing));

function searchKey(e: KeyboardEvent) {
  if (isLanding.value) return;
  if (e.isComposing || e.altKey || e.shiftKey || !(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== 'k') return;
  if (!store.ready || document.querySelector('[aria-modal="true"]')) return;
  e.preventDefault();
  searching.value = true;
}

onMounted(() => window.addEventListener('keydown', searchKey));
onUnmounted(() => window.removeEventListener('keydown', searchKey));

let stopFocus: (() => void) | undefined;
let stopAccount: (() => void) | undefined;
let stopWorkspace: (() => void) | undefined;

const inbox = computed(() => selectTasks(store.state.tasks, 'inbox', localDate()).length);
const unlockedRewards = computed(() => unlockedRewardsCount(store.state));
const projects = computed(() => store.state.projects.filter((p) => p.status !== 'archived'));

const stopTheme = startTheme();
onUnmounted(stopTheme);
const { resolved, choose } = useTheme();

type Link = { path: string; icon: IconName; label: string };

const navigation = computed<Link[]>(() => [
  { path: '/today', icon: 'sun', label: tx('今天', 'Today', '今日', '오늘') },
  { path: '/all', icon: 'list', label: tx('全部任务', 'All Tasks', 'すべてのタスク', '전체 할 일') },
  { path: '/future', icon: 'calendar', label: tx('未来安排', 'Upcoming', '今後の予定', '다가오는 일정') },
  { path: '/inbox', icon: 'inbox', label: tx('待安排', 'Inbox', '未定ボックス', '대기함') },
]);

const tools = computed<Link[]>(() => [
  { path: '/habits', icon: 'done', label: tx('打卡', 'Habits', '習慣チェック', '습관 인증') },
  { path: '/focus', icon: 'focus', label: tx('番茄钟', 'Pomodoro', 'ポモドーロ', '뽀모도로') },
  { path: '/review', icon: 'review', label: tx('每日回顾', 'Daily Review', '毎日の振り返り', '일일 회고') },
]);

const mobile = computed<Link[]>(() => [
  navigation.value[0]!,
  { path: '/habits', icon: 'done', label: tx('打卡', 'Habits', '習慣', '습관') },
  { path: '/focus', icon: 'focus', label: tx('专注', 'Focus', '集中', '집중') },
  { path: '/review', icon: 'review', label: tx('回顾', 'Review', '振り返り', '회고') },
  { path: '/settings', icon: 'grid', label: tx('我的', 'Me', '設定', '내 정보') },
]);

const mobileActive = computed(() =>
  ['/today', '/habits', '/focus', '/review'].includes(route.path) ? route.path : '/settings',
);

const saveLabel = computed(() =>
  store.loading
    ? tx('读取中…', 'Loading…', '読み込み中…', '불러오는 중…')
    : store.saving
      ? tx('保存中…', 'Saving…', '保存中…', '저장 중…')
      : store.error
        ? tx('尚未同步', 'Not synced', '未同期', '동기화 안 됨')
        : store.mode === 'migration'
          ? tx('等待迁移', 'Awaiting migration', '移行待ち', '이전 확인 대기')
          : store.notice ||
            (store.mode === 'cloud'
              ? tx('已保存到云端', 'Saved to cloud', 'クラウドに保存済み', '클라우드에 저장됨')
              : tx('已保存在本机', 'Saved locally', 'この端末に保存済み', '이 기기에 저장됨')),
);

watch(
  () => route.path,
  () => {
    searching.value = false;
    mobileMenuOpen.value = false;
    window.scrollTo(0, 0);
  },
);

onMounted(() => {
  stopFocus = focus.startRuntime();
  stopWorkspace = store.startRuntime();
  stopAccount = account.startRuntime();
  void store.reload();
  if (account.user) {
    void teams.refreshMyTasks(localDate());
    void habitHall.refreshMine(localDate());
    void journal.refreshInbox(localDate());
  }
});

onUnmounted(() => {
  stopFocus?.();
  stopAccount?.();
  stopWorkspace?.();
});
</script>

<template>
  <RouterView v-if="isLanding" />
  <TdConfigProvider v-else :locale="locale">
    <div class="app-shell sketch-shell" :class="{ 'reduce-motion': store.state.settings.reduceMotion }">
      <aside class="desktop-nav">
        <RouterLink
          to="/today"
          class="wordmark"
          :title="tx('回响 · 凡有所行，皆有回响', 'EchoTodo · Every action leaves an echo.', 'EchoTodo · 日々の歩みに、やさしい響きを。', 'EchoTodo · 작은 실천마다 따뜻한 울림이 남습니다.')"
        >
          <img src="./assets/sprout.svg" width="38" height="38" alt="" />
          <span class="wordmark-copy">
            <strong>{{ tx('回响', 'EchoTodo', 'EchoTodo', 'EchoTodo') }}</strong>
            <small>{{
              tx(
                '凡有所行，皆有回响',
                'Every step leaves an echo',
                '日々の歩みに、響きを',
                '작은 실천, 따뜻한 울림',
              )
            }}</small>
          </span>
        </RouterLink>

        <button
          class="sidebar-search"
          :disabled="!store.ready"
          :aria-label="tx('全局搜索', 'Quick Search', '全体検索', '전체 검색')"
          @click="searching = true"
        >
          <UiIcon name="search" />{{ tx('搜索', 'Search', '検索', '검색') }}<kbd>{{ shortcut }}</kbd>
        </button>

        <nav
          v-for="(items, index) in [navigation, tools]"
          :key="index"
          :aria-label="index ? tx('效率工具', 'Tools', 'ツール', '도구') : tx('任务导航', 'Lists', 'リスト', '목록')"
        >
          <h2>{{ index ? tx('工具', 'Tools', 'ツール', '도구') : tx('清单', 'Lists', 'リスト', '목록') }}</h2>
          <RouterLink v-for="item in items" :key="item.path" :to="item.path" class="side-item">
            <UiIcon :name="item.icon" />{{ item.label }}
            <span v-if="item.path === '/inbox' && inbox" class="nav-count">{{ inbox }}</span>
            <span v-if="item.path === '/habits' && unlockedRewards" class="nav-count">{{ unlockedRewards }}</span>
            <span
              v-if="item.path === '/focus' && focus.state.session && focus.state.session.status !== 'completed'"
              class="nav-focus-pill"
              :class="{ 'is-paused': focus.state.session.status === 'paused' }"
            >
              <span>{{ focus.timeLabel }}</span>
              <button
                type="button"
                class="nav-focus-toggle"
                :aria-label="
                  focus.state.session.status === 'running'
                    ? tx('暂停专注', 'Pause timer', '一時停止', '일시정지')
                    : tx('继续专注', 'Resume timer', '再開', '계속하기')
                "
                :title="
                  focus.state.session.status === 'running'
                    ? tx('暂停', 'Pause', '一時停止', '일시정지')
                    : tx('继续', 'Resume', '再開', '계속')
                "
                @click.prevent.stop="focus.state.session.status === 'running' ? focus.pause() : focus.resume()"
              >
                {{ focus.state.session.status === 'running' ? '⏸' : '▶' }}
              </button>
            </span>
          </RouterLink>
        </nav>

        <nav :aria-label="tx('项目与协作导航', 'Projects & Squads', 'プロジェクトと協力', '프로젝트 및 협업')">
          <h2>
            <RouterLink to="/projects">{{ tx('项目与协作', 'Projects & Squads', 'プロジェクト', '프로젝트 & 협업') }}</RouterLink>
            <RouterLink to="/projects?new=1" :aria-label="tx('新建项目', 'New project', '新規プロジェクト', '새 프로젝트')">
              <UiIcon name="plus" />
            </RouterLink>
          </h2>
          <RouterLink to="/projects" class="side-item">
            <UiIcon name="projects" />{{ tx('我的项目', 'My Projects', 'マイプロジェクト', '내 프로젝트') }}
          </RouterLink>
          <RouterLink to="/teams" class="side-item">
            <UiIcon name="team" />{{ tx('小队', 'Squads', '小隊チーム', '소대(팀)') }}
          </RouterLink>
          <RouterLink
            v-for="p in projects"
            :key="p.id"
            :to="'/projects/' + encodeURIComponent(p.id)"
            class="side-item sub-item"
          >
            <i :style="{ background: projectColorHex(p.color) }"></i>
            <span class="truncate">{{ p.title }}</span>
          </RouterLink>
        </nav>

        <div class="nav-sketch" aria-hidden="true"></div>

        <div class="nav-foot">
          <button v-if="account.user" type="button" class="side-item echo-inbox-trigger" @click="inboxOpen = true">
            <UiIcon name="bell" />
            <span>{{ tx('回响动态', 'Echo Activity', 'アクティビティ', '울림 소식') }}</span>
            <span
              v-if="journal.unreadCount"
              class="echo-unread-dot"
              :title="`${journal.unreadCount}`"
            >
              {{ journal.unreadCount }}
            </span>
          </button>

          <RouterLink :to="homeMarketingPath" class="side-item">
            <UiIcon name="next" /><span class="truncate">{{ tx('官网与客户端下载', 'Website & Download', '公式サイト・DL', '공식 사이트 · 앱') }}</span>
          </RouterLink>

          <div class="nav-foot-actions">
            <RouterLink to="/settings" class="side-item">
              <UiIcon name="settings" /><span class="truncate">{{ tx('设置', 'Settings', '設定', '설정') }}</span>
            </RouterLink>
            <LanguageSwitcher icon-only up />
            <button
              class="plain-icon"
              :title="
                resolved === 'dark'
                  ? tx('切到浅色模式', 'Switch to light mode', 'ライトモードへ', '라이트 모드로 전환')
                  : tx('切到深色模式', 'Switch to dark mode', 'ダークモードへ', '다크 모드로 전환')
              "
              :aria-label="
                resolved === 'dark'
                  ? tx('切到浅色模式', 'Switch to light mode', 'ライトモードへ', '라이트 모드로 전환')
                  : tx('切到深色模式', 'Switch to dark mode', 'ダークモードへ', '다크 모드로 전환')
              "
              @click="choose(resolved === 'dark' ? 'light' : 'dark')"
            >
              <UiIcon :name="resolved === 'dark' ? 'sun' : 'moon'" />
            </button>
          </div>

          <span class="save-label" aria-live="polite">
            <i :class="{ warn: store.error || store.mode === 'migration' }"></i>
            {{ account.user ? '@' + account.user.username + ' · ' : '' }}{{ saveLabel }}
          </span>
        </div>
      </aside>

      <header class="mobile-topbar">
        <button
          type="button"
          class="plain-icon"
          :aria-label="tx('展开导航菜单', 'Open menu', 'メニューを開く', '메뉴 열기')"
          @click="mobileMenuOpen = true"
        >
          <UiIcon name="list" />
        </button>
        <RouterLink to="/today" class="mobile-brand">
          <img src="./assets/sprout.svg" width="26" height="26" alt="" />
          <strong>{{ tx('回响', 'EchoTodo', 'EchoTodo', 'EchoTodo') }}</strong>
        </RouterLink>
        <div class="mobile-topbar-actions">
          <button
            v-if="account.user"
            type="button"
            class="plain-icon mobile-inbox-btn"
            :aria-label="tx('回响动态', 'Echo Activity', 'アクティビティ', '울림 소식')"
            @click="inboxOpen = true"
          >
            <UiIcon name="bell" />
            <span v-if="journal.unreadCount" class="mobile-unread-pip"></span>
          </button>
          <button
            type="button"
            class="plain-icon"
            :aria-label="tx('全局搜索', 'Search', '検索', '검색')"
            :disabled="!store.ready"
            @click="searching = true"
          >
            <UiIcon name="search" />
          </button>
          <button
            type="button"
            class="plain-icon"
            :aria-label="tx('切换主题', 'Toggle theme', 'テーマ切替', '테마 전환')"
            @click="choose(resolved === 'dark' ? 'light' : 'dark')"
          >
            <UiIcon :name="resolved === 'dark' ? 'sun' : 'moon'" />
          </button>
        </div>
      </header>

      <div v-if="mobileMenuOpen" class="mobile-drawer-backdrop" @click.self="mobileMenuOpen = false">
        <aside class="mobile-drawer" :aria-label="tx('移动导航抽屉', 'Navigation drawer', 'ナビゲーション', '메뉴 서랍')">
          <div class="mobile-drawer-head">
            <span class="mobile-brand">
              <img src="./assets/sprout.svg" width="28" height="28" alt="" />
              <strong>{{ tx('回响 EchoTodo', 'EchoTodo', 'EchoTodo', 'EchoTodo') }}</strong>
            </span>
            <button
              type="button"
              class="plain-icon"
              :aria-label="tx('关闭菜单', 'Close menu', '閉じる', '닫기')"
              @click="mobileMenuOpen = false"
            >
              ×
            </button>
          </div>
          <div class="px-3 pb-2">
            <LanguageSwitcher mode="pills" show-auto compact />
          </div>
          <nav class="mobile-drawer-nav">
            <RouterLink v-for="item in navigation" :key="item.path" :to="item.path" class="side-item">
              <UiIcon :name="item.icon" />{{ item.label }}
              <span v-if="item.path === '/inbox' && inbox" class="nav-count">{{ inbox }}</span>
            </RouterLink>
            <RouterLink v-for="item in tools" :key="item.path" :to="item.path" class="side-item">
              <UiIcon :name="item.icon" />{{ item.label }}
              <span v-if="item.path === '/habits' && unlockedRewards" class="nav-count">{{ unlockedRewards }}</span>
            </RouterLink>
            <RouterLink to="/projects" class="side-item">
              <UiIcon name="projects" />{{ tx('我的项目', 'My Projects', 'マイプロジェクト', '내 프로젝트') }}
            </RouterLink>
            <RouterLink to="/teams" class="side-item">
              <UiIcon name="team" />{{ tx('小队', 'Squads', '小隊チーム', '소대(팀)') }}
            </RouterLink>
            <RouterLink
              v-for="p in projects"
              :key="p.id"
              :to="'/projects/' + encodeURIComponent(p.id)"
              class="side-item sub-item"
            >
              <i :style="{ background: projectColorHex(p.color) }"></i>
              <span class="truncate">{{ p.title }}</span>
            </RouterLink>
            <RouterLink to="/settings" class="side-item">
              <UiIcon name="settings" />{{ tx('设置与账号', 'Settings & Account', '設定とアカウント', '설정 및 계정') }}
            </RouterLink>
            <RouterLink :to="homeMarketingPath" class="side-item">
              <UiIcon name="next" />{{ tx('官网与客户端下载', 'Website & Download', '公式サイト・DL', '공식 사이트 · 다운로드') }}
            </RouterLink>
          </nav>
        </aside>
      </div>

      <nav class="mobile-tabs" :aria-label="tx('主导航', 'Main navigation', 'メインナビ', '메인 내비게이션')">
        <RouterLink
          v-for="item in mobile"
          :key="item.path"
          :to="item.path"
          :class="{ selected: mobileActive === item.path.split('?')[0] }"
        >
          <UiIcon :name="item.icon" />{{ item.label }}
        </RouterLink>
      </nav>

      <main class="main-area">
        <button
          class="mobile-search plain-icon"
          :aria-label="tx('全局搜索', 'Search', '検索', '검색')"
          :disabled="!store.ready"
          @click="searching = true"
        >
          <UiIcon name="search" />
        </button>

        <div v-if="store.error" class="error-banner" role="alert">
          <span>{{ store.error }}</span>
          <button class="button secondary" :disabled="store.saving || store.loading" @click="store.reload">
            {{ tx('刷新数据 / 重试', 'Reload / Retry', '再読み込み', '새로고침 / 재시도') }}
          </button>
        </div>

        <TaskReminders v-if="store.ready && store.mode !== 'migration'" :key="account.sessionId" @edit="openTask" />
        <FocusBar />
        <EntertainmentNotice />

        <div v-if="store.loading && !store.ready" class="loading-state" role="status">
          {{ tx('正在打开你的待办清单…', 'Opening your journal…', '手帳を開いています…', '다이어리를 여는 중…') }}
        </div>
        <RouterView v-else-if="store.ready || route.path === '/settings'" :key="account.sessionId" />
        <div v-else class="empty-state">
          <h1>{{ tx('暂时无法读取工作区', 'Unable to open workspace', 'ワークスペースを読み込めません', '워크스페이스를 불러올 수 없습니다') }}</h1>
          <p>
            {{
              tx(
                '没有覆盖原来的记录。检查网络或浏览器存储权限后重试。',
                'Your existing data was not overwritten. Check your connection or browser storage permissions and try again.',
                '既存のデータは保護されています。通信環境やブラウザの保存権限を確認して再試行してください。',
                '기존 기록은 안전하게 유지됩니다. 네트워크나 브라우저 저장소 권한을 확인한 뒤 다시 시도해 주세요.',
              )
            }}
          </p>
        </div>

        <div v-if="store.notice || store.saving" role="status" class="mobile-save">{{ saveLabel }}</div>
      </main>

      <SearchDialog v-if="searching && store.ready" @close="searching = false" @edit="openTask" />
      <EchoInboxDialog v-if="inboxOpen && account.user" @close="inboxOpen = false" />
      <TaskForm v-if="editing" :task="editing" :projects="store.state.projects" @close="editing = undefined" @saved="editing = undefined" />
    </div>
  </TdConfigProvider>
</template>

<style scoped>
.nav-focus-pill {
  margin-left: auto;
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 1px 4px 1px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--accent) 16%, var(--surface));
  border: 1px solid color-mix(in srgb, var(--accent) 36%, var(--line));
  color: var(--accent);
  font-size: 11px;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}
.nav-focus-pill.is-paused {
  opacity: 0.78;
}
.nav-focus-toggle {
  border: none;
  background: none;
  color: inherit;
  cursor: pointer;
  padding: 1px 3px;
  border-radius: 99px;
  font-size: 10px;
  line-height: 1;
}
.nav-focus-toggle:hover {
  background: color-mix(in srgb, var(--accent) 22%, transparent);
}
.nav-lang-row {
  padding: 4px 4px 2px;
}
</style>
