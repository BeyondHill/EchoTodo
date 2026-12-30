<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { getArticlesForLocale } from '../content/articles-i18n.ts';
import type { LocalizedSeoArticle } from '../content/articles-i18n.ts';
import { publicPathFor } from '../i18n/core.ts';
import { MARKETING_COPY } from '../i18n/marketing.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { useTheme } from '../state/useTheme.ts';
import LanguageSwitcher from '../components/LanguageSwitcher.vue';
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

const { locale } = useLocaleState();
const { resolved, choose } = useTheme();
const isDark = computed(() => resolved.value === 'dark');

const copy = computed(() => MARKETING_COPY[locale.value]);
const ed = computed(() => copy.value.editorial);
const homePath = computed(() => publicPathFor(locale.value, '/'));
const articlesPath = computed(() => publicPathFor(locale.value, '/articles'));
const privacyPath = computed(() => publicPathFor(locale.value, '/privacy'));
const articles = computed(() => getArticlesForLocale(locale.value));

const categories = computed(() => [ed.value.allCategory, ...ed.value.categories]);
const activeCategory = ref<string>(ed.value.allCategory);
const query = ref('');

watch(locale, () => {
  activeCategory.value = ed.value.allCategory;
});

const filteredArticles = computed(() => {
  const q = query.value.trim().toLowerCase();
  const allCat = ed.value.allCategory;
  return articles.value.filter((a) => {
    if (activeCategory.value !== allCat && a.category !== activeCategory.value) return false;
    if (!q) return true;
    return (
      a.title.toLowerCase().includes(q) ||
      a.summary.toLowerCase().includes(q) ||
      a.keywords.some((k) => k.toLowerCase().includes(q))
    );
  });
});

function coverFor(sceneKey: LocalizedSeoArticle['sceneKey']): string {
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
        <RouterLink :to="homePath" class="editorial-brand">
          <img :src="sproutIcon" width="34" height="34" alt="" />
          <strong>{{ copy.brandName }}</strong>
          <span>{{ ed.badge }}</span>
        </RouterLink>

        <nav class="editorial-nav" :aria-label="copy.nav.guideAria">
          <RouterLink :to="homePath">{{ ed.homeLink }}</RouterLink>
          <RouterLink :to="articlesPath" class="is-current">{{ ed.articlesLink }}</RouterLink>
          <RouterLink :to="{ path: homePath, hash: '#downloads' }">{{ ed.downloadsLink }}</RouterLink>
        </nav>

        <div class="editorial-actions">
          <LanguageSwitcher compact />
          <button type="button" class="theme-chip" @click="toggleTheme">
            {{ isDark ? copy.nav.themeLight : copy.nav.themeDark }}
          </button>
          <RouterLink to="/today" class="enter-app-btn">{{ ed.openWebBtn }}</RouterLink>
        </div>
      </div>
    </header>

    <main class="editorial-container">
      <section class="column-hero">
        <span class="column-kicker">{{ ed.kicker }}</span>
        <h1>{{ ed.heading }}</h1>
        <p>{{ ed.lead }}</p>

        <div class="column-controls">
          <div class="category-bar" role="tablist" aria-label="Categories">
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
            :placeholder="ed.searchPlaceholder"
            :aria-label="ed.searchAria"
          />
        </div>
        <small class="column-count">{{ ed.countLabel(filteredArticles.length) }}</small>
      </section>

      <section class="articles-grid" :aria-label="ed.articlesLink">
        <article
          v-for="(article, index) in filteredArticles"
          :key="article.slug"
          class="article-card"
          :class="{ 'is-featured': index === 0 && activeCategory === ed.allCategory && !query.trim() }"
        >
          <RouterLink :to="publicPathFor(locale, `/articles/${article.slug}`)" class="article-card-link">
            <div class="article-cover">
              <img :src="coverFor(article.sceneKey)" :alt="article.title" loading="lazy" />
              <span class="article-cat-badge">{{ article.category }}</span>
            </div>
            <div class="article-body">
              <div class="article-meta">
                <time :datetime="article.publishedAt">{{ article.publishedAt }}</time>
                <span>·</span>
                <span>{{ ed.readingTime(article.readingMinutes) }}</span>
              </div>
              <h2>{{ article.title }}</h2>
              <p>{{ article.summary }}</p>
              <div class="article-keywords">
                <span v-for="kw in article.keywords.slice(0, 3)" :key="kw"># {{ kw }}</span>
              </div>
              <span class="read-more">{{ ed.readFull }}</span>
            </div>
          </RouterLink>
        </article>
      </section>

      <section class="column-cta-banner">
        <div>
          <h2>{{ ed.ctaHeading }}</h2>
          <p>{{ ed.ctaDesc }}</p>
        </div>
        <div class="column-cta-btns">
          <RouterLink :to="{ path: homePath, hash: '#downloads' }" class="cta-solid">{{ ed.ctaDlWin }}</RouterLink>
          <RouterLink to="/today" class="cta-ghost">{{ ed.ctaOpenWeb }}</RouterLink>
        </div>
      </section>
    </main>

    <footer class="editorial-footer">
      <div class="editorial-container footer-row">
        <span>{{ copy.footer.brandTitle }} {{ copy.footer.motto }}</span>
        <div class="footer-links">
          <RouterLink :to="homePath">{{ ed.homeLink }}</RouterLink>
          <RouterLink :to="articlesPath">{{ ed.articlesLink }}</RouterLink>
          <RouterLink :to="privacyPath">{{ copy.footer.privacy }}</RouterLink>
          <RouterLink to="/today">{{ copy.footer.workspace }}</RouterLink>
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
  white-space: nowrap;
  flex-shrink: 0;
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
  white-space: nowrap;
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
  flex-wrap: nowrap;
  flex-shrink: 0;
}

.theme-chip {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  padding: 5px 12px;
  border-radius: 999px;
  font-size: 12.5px;
  white-space: nowrap;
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
  white-space: nowrap;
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
