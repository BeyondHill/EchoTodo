import { watch } from 'vue';
import { createRouter, createWebHistory } from 'vue-router';
import type { RouteLocationNormalizedLoaded } from 'vue-router';
import { applyPageSeo } from './seo.ts';
import {
  LOCALE_LIST,
  publicLocaleFromPath,
  publicPathFor,
  resolveRootAutoLocaleRedirect,
  stripPublicLocalePrefix,
} from './i18n/core.ts';
import type { AppLocale } from './i18n/core.ts';
import {
  getBrowserDetectedLocale,
  getExplicitLocale,
  syncLocaleWithRoute,
  useLocaleState,
} from './i18n/useI18n.ts';

// Automatically upgrade legacy hash bookmarks (e.g. /#/today) to clean paths (/today)
if (
  typeof window !== 'undefined' &&
  window.location.pathname === '/' &&
  window.location.hash.startsWith('#/')
) {
  window.history.replaceState(null, '', window.location.hash.slice(1));
}

export const router = createRouter({
  history: createWebHistory(),
  scrollBehavior(to, _from, savedPosition) {
    if (savedPosition) return savedPosition;
    if (to.hash) return { el: to.hash, behavior: 'smooth' };
    return { top: 0 };
  },
  routes: [
    { path: '/', component: () => import('./views/LandingView.vue'), meta: { standalone: true } },
    { path: '/:locale(en|ja|ko)', component: () => import('./views/LandingView.vue'), meta: { standalone: true } },
    { path: '/welcome', redirect: '/' },
    { path: '/privacy', component: () => import('./views/PrivacyView.vue'), meta: { standalone: true } },
    { path: '/:locale(en|ja|ko)/privacy', component: () => import('./views/PrivacyView.vue'), meta: { standalone: true } },
    { path: '/articles', component: () => import('./views/ArticlesView.vue'), meta: { standalone: true } },
    { path: '/:locale(en|ja|ko)/articles', component: () => import('./views/ArticlesView.vue'), meta: { standalone: true } },
    { path: '/articles/:slug', component: () => import('./views/ArticleDetailView.vue'), meta: { standalone: true } },
    { path: '/:locale(en|ja|ko)/articles/:slug', component: () => import('./views/ArticleDetailView.vue'), meta: { standalone: true } },
    { path: '/habits', component: () => import('./views/HabitsView.vue') },
    { path: '/teams', component: () => import('./views/TeamsView.vue') },
    { path: '/focus', component: () => import('./views/FocusView.vue') },
    { path: '/review', component: () => import('./views/ReviewView.vue') },
    { path: '/projects', component: () => import('./views/ProjectsView.vue') },
    { path: '/projects/:id', component: () => import('./views/WorkspaceView.vue') },
    { path: '/done', redirect: { path: '/all', query: { status: 'done' } } },
    { path: '/:view(today|all|future|inbox|settings)', component: () => import('./views/WorkspaceView.vue') },
    { path: '/:pathMatch(.*)*', redirect: '/today' },
  ],
});

router.beforeEach((to, from) => {
  if (typeof window !== 'undefined') {
    const redirectPath = resolveRootAutoLocaleRedirect({
      pathname: to.path,
      isInitialNavigation: from.matched.length === 0,
      userAgent: window.navigator.userAgent,
      explicitLocale: getExplicitLocale(),
      browserLocale: getBrowserDetectedLocale(),
    });
    if (redirectPath && redirectPath !== to.path) {
      return { path: redirectPath, query: to.query, hash: to.hash, replace: true };
    }
  }
  syncLocaleWithRoute(to.path);
});

const WORKSPACE_TITLES: Record<AppLocale, Record<string, string>> = {
  'zh-CN': {
    '/today': '今天 · 回响 EchoTodo',
    '/all': '全部任务 · 回响 EchoTodo',
    '/future': '未来安排 · 回响 EchoTodo',
    '/inbox': '待安排 · 回响 EchoTodo',
    '/habits': '习惯打卡与心愿 · 回响 EchoTodo',
    '/teams': '小队协作 · 回响 EchoTodo',
    '/focus': '番茄钟 · 回响 EchoTodo',
    '/review': '每日回顾 · 回响 EchoTodo',
    '/projects': '项目管理 · 回响 EchoTodo',
    '/settings': '设置与账号 · 回响 EchoTodo',
    _default: '工作区 · 回响 EchoTodo',
  },
  en: {
    '/today': 'Today · EchoTodo',
    '/all': 'All Tasks · EchoTodo',
    '/future': 'Upcoming · EchoTodo',
    '/inbox': 'Inbox · EchoTodo',
    '/habits': 'Habits & Rewards · EchoTodo',
    '/teams': 'Squads · EchoTodo',
    '/focus': 'Pomodoro · EchoTodo',
    '/review': 'Daily Review · EchoTodo',
    '/projects': 'Projects · EchoTodo',
    '/settings': 'Settings & Account · EchoTodo',
    _default: 'Workspace · EchoTodo',
  },
  ja: {
    '/today': '今日 · EchoTodo',
    '/all': 'すべてのタスク · EchoTodo',
    '/future': '今後の予定 · EchoTodo',
    '/inbox': '未定ボックス · EchoTodo',
    '/habits': '習慣とご褒美 · EchoTodo',
    '/teams': '小隊チーム · EchoTodo',
    '/focus': 'ポモドーロ · EchoTodo',
    '/review': '毎日の振り返り · EchoTodo',
    '/projects': 'プロジェクト · EchoTodo',
    '/settings': '設定とアカウント · EchoTodo',
    _default: 'ワークスペース · EchoTodo',
  },
  ko: {
    '/today': '오늘 · EchoTodo',
    '/all': '전체 할 일 · EchoTodo',
    '/future': '다가오는 일정 · EchoTodo',
    '/inbox': '대기함 · EchoTodo',
    '/habits': '습관 & 소원 보상 · EchoTodo',
    '/teams': '소대 협업 · EchoTodo',
    '/focus': '뽀모도로 · EchoTodo',
    '/review': '일일 회고 · EchoTodo',
    '/projects': '프로젝트 · EchoTodo',
    '/settings': '설정 및 계정 · EchoTodo',
    _default: '워크스페이스 · EchoTodo',
  },
};

function buildAllLocaleAlternates(baseSubpath: string): Record<AppLocale, string> {
  return {
    'zh-CN': publicPathFor('zh-CN', baseSubpath),
    en: publicPathFor('en', baseSubpath),
    ja: publicPathFor('ja', baseSubpath),
    ko: publicPathFor('ko', baseSubpath),
  };
}

let seoUpdateToken = 0;

async function updateSeoForRoute(to: RouteLocationNormalizedLoaded) {
  const token = ++seoUpdateToken;
  const pubLoc = publicLocaleFromPath(to.path);
  if (pubLoc) {
    const base = stripPublicLocalePrefix(to.path);

    if (base.startsWith('/articles/')) {
      const slug = String(to.params.slug || '');
      const { findLocalizedArticle, hasArticleInLocale } = await import('./content/articles-i18n.ts');
      if (token !== seoUpdateToken) return;
      const found = findLocalizedArticle(pubLoc, slug);
      if (found) {
        const alternates: Partial<Record<AppLocale, string>> = {};
        for (const item of LOCALE_LIST) {
          if (hasArticleInLocale(item.code, found.slug)) {
            alternates[item.code] = publicPathFor(item.code, `/articles/${found.slug}`);
          }
        }
        applyPageSeo({
          title: found.seoTitle,
          description: found.summary,
          canonicalPath: publicPathFor(pubLoc, `/articles/${found.slug}`),
          keywords: found.keywords,
          ogType: 'article',
          locale: pubLoc,
          alternates,
        });
      }
      return;
    }

    const { MARKETING_COPY } = await import('./i18n/marketing.ts');
    if (token !== seoUpdateToken) return;
    const seoCopy = MARKETING_COPY[pubLoc].seo;

    if (base === '/') {
      applyPageSeo({
        ...seoCopy.home,
        canonicalPath: publicPathFor(pubLoc, '/'),
        locale: pubLoc,
        alternates: buildAllLocaleAlternates('/'),
      });
      return;
    }

    if (base === '/privacy') {
      applyPageSeo({
        ...seoCopy.privacy,
        canonicalPath: publicPathFor(pubLoc, '/privacy'),
        locale: pubLoc,
        alternates: buildAllLocaleAlternates('/privacy'),
      });
      return;
    }

    if (base === '/articles') {
      applyPageSeo({
        ...seoCopy.articles,
        canonicalPath: publicPathFor(pubLoc, '/articles'),
        locale: pubLoc,
        alternates: buildAllLocaleAlternates('/articles'),
      });
      return;
    }
    return;
  }

  const { locale } = useLocaleState();
  const map = WORKSPACE_TITLES[locale.value] ?? WORKSPACE_TITLES['zh-CN'];
  if (typeof document !== 'undefined') {
    document.title = map[to.path] || map._default;
  }
}

router.afterEach((to) => {
  void updateSeoForRoute(to);
});

watch(useLocaleState().locale, () => {
  void updateSeoForRoute(router.currentRoute.value);
});
