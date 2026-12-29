import { createRouter, createWebHistory } from 'vue-router';
import LandingView from './views/LandingView.vue';
import ArticlesView from './views/ArticlesView.vue';
import ArticleDetailView from './views/ArticleDetailView.vue';
import ProjectsView from './views/ProjectsView.vue';
import WorkspaceView from './views/WorkspaceView.vue';
import ReviewView from './views/ReviewView.vue';
import FocusView from './views/FocusView.vue';
import HabitsView from './views/HabitsView.vue';
import TeamsView from './views/TeamsView.vue';
import { findArticleBySlug } from './content/articles.ts';
import { applyPageSeo, DEFAULT_HOME_SEO } from './seo.ts';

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
    { path: '/', component: LandingView, meta: { standalone: true } },
    { path: '/welcome', redirect: '/' },
    { path: '/articles', component: ArticlesView, meta: { standalone: true } },
    { path: '/articles/:slug', component: ArticleDetailView, meta: { standalone: true } },
    { path: '/habits', component: HabitsView },
    { path: '/teams', component: TeamsView },
    { path: '/focus', component: FocusView },
    { path: '/review', component: ReviewView },
    { path: '/projects', component: ProjectsView },
    { path: '/projects/:id', component: WorkspaceView },
    { path: '/done', redirect: { path: '/all', query: { status: 'done' } } },
    { path: '/:view(today|all|future|inbox|settings)', component: WorkspaceView },
    { path: '/:pathMatch(.*)*', redirect: '/today' },
  ],
});

const WORKSPACE_TITLES: Record<string, string> = {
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
};

router.afterEach((to) => {
  if (to.path === '/') {
    applyPageSeo(DEFAULT_HOME_SEO);
    return;
  }
  if (to.path === '/articles') {
    applyPageSeo({
      title: '回响手帐专栏 - 待办清单、桌面悬浮便签与温和效率指南 | 回响 EchoTodo',
      description:
        '回响（EchoTodo）手帐效率专栏：分享 Windows 桌面右上角悬浮便签、不惩罚习惯打卡、四象限与看板项目管理、番茄钟专注与睡前复盘方法。',
      canonicalPath: '/articles',
      keywords: ['待办清单指南', '桌面悬浮便签教程', '手帐式时间管理', '四象限工作法', '番茄工作法复盘'],
    });
    return;
  }
  if (to.path.startsWith('/articles/')) {
    const found = findArticleBySlug(String(to.params.slug || ''));
    if (found) {
      applyPageSeo({
        title: found.seoTitle,
        description: found.summary,
        canonicalPath: `/articles/${found.slug}`,
        keywords: found.keywords,
        ogType: 'article',
      });
    }
    return;
  }
  const wsTitle = WORKSPACE_TITLES[to.path] || '工作区 · 回响 EchoTodo';
  if (typeof document !== 'undefined') {
    document.title = wsTitle;
  }
});
