<script setup lang="ts">
import { computed, ref } from 'vue';
import { SEO_ARTICLES } from '../content/articles.ts';
import type { SeoArticle } from '../content/articles.ts';
import { useTheme } from '../state/useTheme.ts';
import sproutIcon from '../assets/sprout.svg';
import coastDay from '../assets/coast-day.webp';
import coastNight from '../assets/coast-night.webp';
import focusDay from '../assets/scenes/focus-day.jpg';
import focusNight from '../assets/scenes/focus-night.jpg';
import projectsDay from '../assets/scenes/projects-day.jpg';
import projectsNight from '../assets/scenes/projects-night.jpg';
import habitsDay from '../assets/scenes/habits-day.jpg';
import habitsNight from '../assets/scenes/habits-night.jpg';
import reviewDay from '../assets/scenes/review-day.jpg';
import reviewNight from '../assets/scenes/review-night.jpg';

const { resolved, choose } = useTheme();
const isDark = computed(() => resolved.value === 'dark');

const categories = ['全部', '桌面效率', '手帐方法', '项目与协作', '专注与复盘'] as const;
const activeCategory = ref<(typeof categories)[number]>('全部');
const query = ref('');

const filteredArticles = computed(() => {
  const q = query.value.trim().toLowerCase();
  return SEO_ARTICLES.filter((a) => {
    if (activeCategory.value !== '全部' && a.category !== activeCategory.value) return false;
    if (!q) return true;
    return (
      a.title.toLowerCase().includes(q) ||
      a.summary.toLowerCase().includes(q) ||
      a.keywords.some((k) => k.toLowerCase().includes(q))
    );
  });
});

function coverFor(sceneKey: SeoArticle['sceneKey']): string {
  const dark = isDark.value;
  switch (sceneKey) {
    case 'focus':
      return dark ? focusNight : focusDay;
    case 'projects':
      return dark ? projectsNight : projectsDay;
    case 'habits':
      return dark ? habitsNight : habitsDay;
    case 'review':
      return dark ? reviewNight : reviewDay;
    default:
      return dark ? coastNight : coastDay;
  }
}

function toggleTheme() {
  choose(isDark.value ? 'light' : 'dark');
}
</script>

<template>
  <div class="editorial-root">
    <header class="editorial-topbar">
      <div class="editorial-topbar-inner">
        <RouterLink to="/" class="editorial-brand">
          <img :src="sproutIcon" width="34" height="34" alt="" />
          <strong>回响</strong>
          <span>手帐专栏</span>
        </RouterLink>

        <nav class="editorial-nav" aria-label="专栏导航">
          <RouterLink to="/">官网首页</RouterLink>
          <RouterLink to="/articles" class="is-current">专栏文章</RouterLink>
          <RouterLink :to="{ path: '/', hash: '#downloads' }">客户端下载</RouterLink>
        </nav>

        <div class="editorial-actions">
          <button type="button" class="theme-chip" @click="toggleTheme">
            {{ isDark ? '☀ 晴日' : '☾ 星夜' }}
          </button>
          <RouterLink to="/today" class="enter-app-btn">打开网页版 →</RouterLink>
        </div>
      </div>
    </header>

    <main class="editorial-container">
      <section class="column-hero">
        <span class="column-kicker">ECHO JOURNAL · 效率与生活方法论</span>
        <h1>回响手帐专栏</h1>
        <p>
          探讨不制造焦虑的日常秩序：如何用桌面悬浮便签、四象限日程、手绘番茄钟与睡前一句话复盘，把想做的事一件件稳稳落地。
        </p>

        <div class="column-controls">
          <div class="category-bar" role="tablist" aria-label="文章分类">
            <button
              v-for="cat in categories"
              :key="cat"
              type="button"
              role="tab"
              :aria-selected="activeCategory === cat"
              :class="{ active: activeCategory === cat }"
              @click="activeCategory = cat"
            >
              {{ cat }}
            </button>
          </div>
          <input
            v-model="query"
            type="search"
            class="column-search"
            placeholder="搜索文章或关键词（如：悬浮便签、四象限、考研、农历）…"
            aria-label="搜索专栏文章"
          />
        </div>
        <small class="column-count">共收录 {{ filteredArticles.length }} 篇原创指南</small>
      </section>

      <section class="articles-grid" aria-label="专栏文章列表">
        <article
          v-for="(article, index) in filteredArticles"
          :key="article.slug"
          class="article-card"
          :class="{ 'is-featured': index === 0 && activeCategory === '全部' && !query.trim() }"
        >
          <RouterLink :to="`/articles/${article.slug}`" class="article-card-link">
            <div class="article-cover">
              <img :src="coverFor(article.sceneKey)" :alt="article.title" loading="lazy" />
              <span class="article-cat-badge">{{ article.category }}</span>
            </div>
            <div class="article-body">
              <div class="article-meta">
                <time :datetime="article.publishedAt">{{ article.publishedAt }}</time>
                <span>·</span>
                <span>阅读约 {{ article.readingMinutes }} 分钟</span>
              </div>
              <h2>{{ article.title }}</h2>
              <p>{{ article.summary }}</p>
              <div class="article-keywords">
                <span v-for="kw in article.keywords.slice(0, 3)" :key="kw"># {{ kw }}</span>
              </div>
              <span class="read-more">阅读全文 →</span>
            </div>
          </RouterLink>
        </article>
      </section>

      <section class="column-cta-banner">
        <div>
          <h2>准备好开启自己的回响手帐了吗？</h2>
          <p>支持 Windows 桌面置顶悬浮便签客户端与免安装 Web 网页版，同一账号实时云同步。</p>
        </div>
        <div class="column-cta-btns">
          <RouterLink :to="{ path: '/', hash: '#downloads' }" class="cta-solid">⬇ 下载 Windows 客户端</RouterLink>
          <RouterLink to="/today" class="cta-ghost">✨ 直接进入网页版</RouterLink>
        </div>
      </section>
    </main>

    <footer class="editorial-footer">
      <div class="editorial-container footer-row">
        <span>回响 EchoTodo · 凡有所行，皆有回响</span>
        <div class="footer-links">
          <RouterLink to="/">官网首页</RouterLink>
          <RouterLink to="/articles">专栏目录</RouterLink>
          <RouterLink to="/today">网页工作区</RouterLink>
        </div>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.editorial-root {
  min-height: 100dvh;
  background: var(--page);
  color: var(--ink);
  background-image: radial-gradient(circle, var(--dot) 0.85px, transparent 1px);
  background-size: 20px 20px;
}

.editorial-container {
  width: min(1080px, calc(100% - 40px));
  margin-inline: auto;
}

.editorial-topbar {
  position: sticky;
  top: 0;
  z-index: 40;
  backdrop-filter: blur(14px);
  background: color-mix(in srgb, var(--page) 84%, transparent);
  border-bottom: 1px solid var(--line);
}

.editorial-topbar-inner {
  width: min(1080px, calc(100% - 40px));
  height: 62px;
  margin-inline: auto;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
}

.editorial-brand {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  text-decoration: none;
  color: var(--ink);
}

.editorial-brand strong {
  font: 700 22px/1 var(--font-journal);
}

.editorial-brand span {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-size: 11.5px;
  font-weight: 600;
}

.editorial-nav {
  display: flex;
  align-items: center;
  gap: 18px;
}

.editorial-nav a {
  text-decoration: none;
  color: var(--muted);
  font-size: 13.5px;
  font-weight: 500;
}

.editorial-nav a:hover,
.editorial-nav a.is-current {
  color: var(--accent);
  font-weight: 600;
}

.editorial-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}

.theme-chip {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  padding: 5px 12px;
  border-radius: 999px;
  font-size: 12.5px;
  cursor: pointer;
}

.enter-app-btn {
  padding: 6px 15px;
  border-radius: 999px;
  background: var(--accent);
  color: var(--on-accent);
  font-size: 13px;
  font-weight: 600;
  text-decoration: none;
}

.column-hero {
  padding: 46px 0 30px;
  text-align: center;
  max-width: 680px;
  margin-inline: auto;
}

.column-kicker {
  font-size: 11.5px;
  font-weight: 700;
  letter-spacing: 0.14em;
  color: var(--accent);
}

.column-hero h1 {
  margin: 10px 0 12px;
  font: 700 clamp(30px, 3.6vw, 42px) / 1.25 var(--font-journal);
}

.column-hero p {
  margin: 0 0 22px;
  font-size: 15px;
  line-height: 1.75;
  color: var(--muted);
}

.column-controls {
  display: grid;
  gap: 12px;
  justify-items: center;
}

.column-search {
  width: min(420px, 100%);
  padding: 8px 14px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--ink);
  font-size: 13px;
}

.column-search:focus {
  outline: none;
  border-color: var(--accent);
}

.column-count {
  display: inline-block;
  margin-top: 10px;
  font-size: 12px;
  color: var(--muted);
}

.category-bar {
  display: inline-flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 8px;
}

.category-bar button {
  padding: 6px 14px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font-size: 13px;
  cursor: pointer;
  transition: all 0.15s;
}

.category-bar button.active {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--on-accent);
  font-weight: 600;
}

.articles-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 22px;
  padding-bottom: 44px;
}

.article-card {
  border-radius: 18px;
  overflow: hidden;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  transition: transform 0.18s ease, border-color 0.18s ease;
}

.article-card:hover {
  transform: translateY(-3px);
  border-color: color-mix(in srgb, var(--accent) 45%, var(--line));
}

.article-card.is-featured {
  grid-column: 1 / -1;
}

.article-card-link {
  display: grid;
  text-decoration: none;
  color: inherit;
  height: 100%;
}

.article-card.is-featured .article-card-link {
  grid-template-columns: minmax(0, 1.05fr) minmax(0, 0.95fr);
}

.article-cover {
  position: relative;
  height: 200px;
  overflow: hidden;
}

.article-card.is-featured .article-cover {
  height: 100%;
  min-height: 250px;
}

.article-cover img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 42%;
}

.article-cat-badge {
  position: absolute;
  top: 12px;
  left: 12px;
  padding: 4px 11px;
  border-radius: 999px;
  background: rgba(18, 30, 48, 0.68);
  border: 1px solid rgba(255, 255, 255, 0.3);
  color: #fff;
  font-size: 11.5px;
  font-weight: 600;
  backdrop-filter: blur(6px);
}

.article-body {
  padding: 20px 22px 22px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.article-meta {
  display: flex;
  align-items: center;
  gap: 7px;
  font-size: 12px;
  color: var(--muted);
}

.article-body h2 {
  margin: 0;
  font-size: 19px;
  font-weight: 700;
  line-height: 1.42;
}

.article-card.is-featured .article-body h2 {
  font-size: 22px;
}

.article-body p {
  margin: 0;
  font-size: 13.8px;
  line-height: 1.7;
  color: var(--muted);
}

.article-keywords {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-top: 2px;
}

.article-keywords span {
  font-size: 11.5px;
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  color: var(--muted);
}

.read-more {
  margin-top: auto;
  padding-top: 4px;
  font-size: 13px;
  font-weight: 700;
  color: var(--accent);
}

.column-cta-banner {
  margin: 0 0 54px;
  padding: 26px 30px;
  border-radius: 18px;
  background: color-mix(in srgb, var(--accent) 9%, var(--surface));
  border: 1px solid color-mix(in srgb, var(--accent) 32%, var(--line));
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 18px;
}

.column-cta-banner h2 {
  margin: 0 0 6px;
  font: 700 22px/1.3 var(--font-journal);
}

.column-cta-banner p {
  margin: 0;
  font-size: 13.8px;
  color: var(--muted);
}

.column-cta-btns {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
}

.cta-solid,
.cta-ghost {
  padding: 10px 18px;
  border-radius: 12px;
  font-size: 13.5px;
  font-weight: 700;
  text-decoration: none;
}

.cta-solid {
  background: var(--accent);
  color: var(--on-accent);
}

.cta-ghost {
  background: var(--surface);
  border: 1px solid var(--line);
  color: var(--ink);
}

.editorial-footer {
  border-top: 1px solid var(--line);
  padding: 22px 0 28px;
  background: var(--sidebar);
}

.footer-row {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 12px;
  font-size: 13px;
  color: var(--muted);
}

.footer-links {
  display: flex;
  gap: 16px;
}

.footer-links a {
  color: var(--muted);
  text-decoration: none;
}

.footer-links a:hover {
  color: var(--accent);
}

@media (max-width: 820px) {
  .editorial-nav {
    display: none;
  }
  .articles-grid,
  .article-card.is-featured .article-card-link {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
