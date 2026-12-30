<script setup lang="ts">
import { computed, watch } from 'vue';
import { useRoute } from 'vue-router';
import { findLocalizedArticle, getArticlesForLocale, hasArticleInLocale } from '../content/articles-i18n.ts';
import type { LocalizedSeoArticle } from '../content/articles-i18n.ts';
import { LOCALE_LIST, publicPathFor } from '../i18n/core.ts';
import type { AppLocale } from '../i18n/core.ts';
import { MARKETING_COPY } from '../i18n/marketing.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { applyPageSeo } from '../seo.ts';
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

const route = useRoute();
const { locale } = useLocaleState();
const { resolved, choose } = useTheme();
const isDark = computed(() => resolved.value === 'dark');

const copy = computed(() => MARKETING_COPY[locale.value]);
const ed = computed(() => copy.value.editorial);
const homePath = computed(() => publicPathFor(locale.value, '/'));
const articlesPath = computed(() => publicPathFor(locale.value, '/articles'));
const privacyPath = computed(() => publicPathFor(locale.value, '/privacy'));

const article = computed(() => findLocalizedArticle(locale.value, String(route.params.slug || '')));

const relatedArticles = computed(() =>
  getArticlesForLocale(locale.value)
    .filter((a) => a.slug !== article.value?.slug)
    .slice(0, 3),
);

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

watch(
  [article, locale],
  ([current, loc]) => {
    if (!current) return;
    const alternates: Partial<Record<AppLocale, string>> = {};
    for (const item of LOCALE_LIST) {
      if (hasArticleInLocale(item.code, current.slug)) {
        alternates[item.code] = publicPathFor(item.code, `/articles/${current.slug}`);
      }
    }
    applyPageSeo({
      title: current.seoTitle,
      description: current.summary,
      canonicalPath: publicPathFor(loc, `/articles/${current.slug}`),
      keywords: current.keywords,
      ogType: 'article',
      locale: loc,
      alternates,
    });
  },
  { immediate: true },
);

function toggleTheme() {
  choose(isDark.value ? 'light' : 'dark');
}

function jumpTo(id: string) {
  document.getElementById(id)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
}
</script>

<template>
  <div class="reader-root">
    <header class="reader-topbar">
      <div class="reader-topbar-inner">
        <RouterLink :to="homePath" class="reader-brand">
          <img :src="sproutIcon" width="34" height="34" alt="" />
          <strong>{{ copy.brandName }}</strong>
          <span>{{ ed.badge }}</span>
        </RouterLink>

        <nav class="reader-nav" :aria-label="copy.nav.guideAria">
          <RouterLink :to="homePath">{{ ed.homeLink }}</RouterLink>
          <RouterLink :to="articlesPath">{{ ed.articlesLink }}</RouterLink>
          <RouterLink :to="{ path: homePath, hash: '#downloads' }">{{ ed.downloadsLink }}</RouterLink>
        </nav>

        <div class="reader-actions">
          <LanguageSwitcher compact />
          <button type="button" class="theme-chip" @click="toggleTheme">
            {{ isDark ? copy.nav.themeLight : copy.nav.themeDark }}
          </button>
          <RouterLink to="/today" class="enter-app-btn">{{ ed.openWebBtn }}</RouterLink>
        </div>
      </div>
    </header>

    <main v-if="article" class="reader-container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <RouterLink :to="homePath">{{ ed.homeLink }}</RouterLink>
        <span>/</span>
        <RouterLink :to="articlesPath">{{ ed.articlesLink }}</RouterLink>
        <span>/</span>
        <span aria-current="page">{{ article.category }}</span>
      </nav>

      <article class="article-layout">
        <div class="article-main">
          <header class="article-header">
            <div class="article-meta-row">
              <span class="cat-pill">{{ article.category }}</span>
              <time :datetime="article.publishedAt">{{ ed.publishedOn(article.publishedAt) }}</time>
              <span>·</span>
              <span>{{ ed.readingTime(article.readingMinutes) }}</span>
            </div>
            <h1>{{ article.title }}</h1>
            <p class="article-lead">{{ article.summary }}</p>
          </header>

          <figure class="article-hero-figure">
            <img :src="coverFor(article.sceneKey)" :alt="article.title" />
          </figure>

          <!-- Key Takeaways Stationery Box -->
          <section class="takeaways-box" :aria-label="ed.takeawaysTitle">
            <strong>{{ ed.takeawaysTitle }}</strong>
            <ul>
              <li v-for="(item, idx) in article.takeaways" :key="idx">{{ item }}</li>
            </ul>
          </section>

          <!-- Article Body Sections -->
          <div class="article-prose">
            <section
              v-for="sec in article.sections"
              :id="sec.id"
              :key="sec.id"
              class="prose-section"
            >
              <h2>{{ sec.heading }}</h2>
              <p v-for="(para, pIdx) in sec.paragraphs" :key="pIdx">{{ para }}</p>
              <ul v-if="sec.bullets?.length">
                <li v-for="(b, bIdx) in sec.bullets" :key="bIdx">{{ b }}</li>
              </ul>
              <blockquote v-if="sec.quote">{{ sec.quote }}</blockquote>
            </section>
          </div>

          <footer class="article-tags-foot">
            <span v-for="kw in article.keywords" :key="kw" class="kw-tag"># {{ kw }}</span>
          </footer>

          <!-- Bottom Product CTA -->
          <section class="article-bottom-cta">
            <div>
              <h3>{{ ed.ctaHeading }}</h3>
              <p>{{ ed.ctaDesc }}</p>
            </div>
            <div class="cta-buttons">
              <RouterLink :to="{ path: homePath, hash: '#downloads' }" class="btn-solid">{{ ed.ctaDlWin }}</RouterLink>
              <RouterLink to="/today" class="btn-outline">{{ ed.ctaOpenWeb }}</RouterLink>
            </div>
          </section>
        </div>

        <!-- Sticky Sidebar: Table of Contents & Product Card -->
        <aside class="article-sidebar">
          <div class="toc-card">
            <strong>{{ ed.tocTitle }}</strong>
            <nav :aria-label="ed.tocTitle">
              <button
                v-for="sec in article.sections"
                :key="sec.id"
                type="button"
                @click="jumpTo(sec.id)"
              >
                {{ sec.heading }}
              </button>
            </nav>
          </div>

          <div class="side-promo-card">
            <div class="promo-head">
              <img :src="sproutIcon" width="28" height="28" alt="" />
              <div>
                <strong>EchoTodo</strong>
                <small>{{ ed.sidePromoSub }}</small>
              </div>
            </div>
            <p>{{ ed.sidePromoDesc }}</p>
            <RouterLink :to="{ path: homePath, hash: '#downloads' }" class="side-dl-link">{{ ed.sideDlWin }}</RouterLink>
            <RouterLink to="/today" class="side-web-link">{{ ed.sideOpenWeb }}</RouterLink>
          </div>
        </aside>
      </article>

      <!-- Related Articles -->
      <section class="related-section" :aria-label="ed.relatedHeading">
        <div class="related-head">
          <h2>{{ ed.relatedHeading }}</h2>
          <RouterLink :to="articlesPath">{{ ed.viewAllArticles }}</RouterLink>
        </div>
        <div class="related-grid">
          <RouterLink
            v-for="rel in relatedArticles"
            :key="rel.slug"
            :to="publicPathFor(locale, `/articles/${rel.slug}`)"
            class="related-card"
          >
            <span class="rel-cat">{{ rel.category }}</span>
            <h3>{{ rel.title }}</h3>
            <small>{{ rel.publishedAt }} · {{ ed.readingTime(rel.readingMinutes) }}</small>
          </RouterLink>
        </div>
      </section>
    </main>

    <main v-else class="reader-container not-found-box">
      <h1>{{ ed.notFoundTitle }}</h1>
      <p>{{ ed.notFoundDesc }}</p>
      <RouterLink :to="articlesPath" class="enter-app-btn">{{ ed.backToHub }}</RouterLink>
    </main>

    <footer class="reader-footer">
      <div class="reader-container footer-row">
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
.reader-root {
  min-height: 100dvh;
  background: var(--page);
  color: var(--ink);
  background-image: radial-gradient(circle, var(--dot) 0.85px, transparent 1px);
  background-size: 20px 20px;
}

.reader-container {
  width: min(1080px, calc(100% - 40px));
  margin-inline: auto;
}

.reader-topbar {
  position: sticky;
  top: 0;
  z-index: 40;
  backdrop-filter: blur(14px);
  background: color-mix(in srgb, var(--page) 85%, transparent);
  border-bottom: 1px solid var(--line);
}

.reader-topbar-inner {
  width: min(1080px, calc(100% - 40px));
  height: 62px;
  margin-inline: auto;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
}

.reader-brand {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  text-decoration: none;
  color: var(--ink);
  white-space: nowrap;
  flex-shrink: 0;
}

.reader-brand strong {
  font: 700 22px/1 var(--font-journal);
}

.reader-brand span {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-size: 11.5px;
  font-weight: 600;
}

.reader-nav {
  display: flex;
  gap: 18px;
}

.reader-nav a {
  text-decoration: none;
  color: var(--muted);
  font-size: 13.5px;
  font-weight: 500;
  white-space: nowrap;
}

.reader-nav a:hover {
  color: var(--accent);
}

.reader-actions {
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
  display: inline-flex;
  padding: 6px 15px;
  border-radius: 999px;
  background: var(--accent);
  color: var(--on-accent);
  font-size: 13px;
  font-weight: 600;
  text-decoration: none;
  white-space: nowrap;
}

.breadcrumb {
  padding: 24px 0 16px;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  font-size: 12.5px;
  color: var(--muted);
}

.breadcrumb a {
  color: var(--muted);
  text-decoration: none;
}

.breadcrumb a:hover {
  color: var(--accent);
}

.article-layout {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 268px;
  gap: 32px;
  align-items: start;
}

.article-main {
  padding: 28px 34px 34px;
  border-radius: 20px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
}

.article-meta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  font-size: 12.5px;
  color: var(--muted);
  margin-bottom: 12px;
}

.cat-pill {
  padding: 2px 10px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 700;
}

.article-header h1 {
  margin: 0 0 14px;
  font: 700 clamp(24px, 2.8vw, 33px) / 1.35 var(--font-journal);
}

.article-lead {
  margin: 0;
  font-size: 15.5px;
  line-height: 1.78;
  color: var(--muted);
}

.article-hero-figure {
  margin: 22px 0;
  border-radius: 14px;
  overflow: hidden;
  height: 250px;
  border: 1px solid var(--line);
}

.article-hero-figure img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 44%;
}

.takeaways-box {
  margin: 0 0 26px;
  padding: 16px 20px;
  border-radius: 14px;
  background: color-mix(in srgb, var(--butter, #ffe59e) 18%, var(--page));
  border: 1px solid color-mix(in srgb, var(--warm, #b87d1c) 30%, var(--line));
}

.takeaways-box strong {
  display: block;
  font-size: 13.5px;
  color: var(--ink);
  margin-bottom: 8px;
}

.takeaways-box ul {
  margin: 0;
  padding-left: 18px;
  display: grid;
  gap: 6px;
  font-size: 13.8px;
  line-height: 1.68;
  color: var(--ink);
}

.article-prose {
  display: grid;
  gap: 26px;
}

.prose-section {
  scroll-margin-top: 82px;
}

.prose-section h2 {
  margin: 0 0 12px;
  font: 700 21px/1.38 var(--font-journal);
  color: var(--ink);
}

.prose-section p {
  margin: 0 0 13px;
  font-size: 15.5px;
  line-height: 1.86;
  color: color-mix(in srgb, var(--ink) 90%, var(--muted));
}

.prose-section ul {
  margin: 8px 0 14px;
  padding-left: 20px;
  display: grid;
  gap: 8px;
  font-size: 15px;
  line-height: 1.78;
}

.prose-section blockquote {
  margin: 14px 0 4px;
  padding: 12px 16px;
  border-left: 3.5px solid var(--accent);
  background: var(--page);
  border-radius: 0 10px 10px 0;
  font-family: var(--font-journal);
  font-size: 16.5px;
  line-height: 1.65;
  color: var(--ink);
}

.article-tags-foot {
  margin-top: 26px;
  padding-top: 18px;
  border-top: 1px dashed var(--line);
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}

.kw-tag {
  padding: 3px 10px;
  border-radius: 999px;
  background: var(--page);
  border: 1px solid var(--line);
  font-size: 12px;
  color: var(--muted);
}

.article-bottom-cta {
  margin-top: 26px;
  padding: 20px 22px;
  border-radius: 16px;
  background: color-mix(in srgb, var(--accent) 10%, var(--page));
  border: 1px solid color-mix(in srgb, var(--accent) 32%, var(--line));
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
}

.article-bottom-cta h3 {
  margin: 0 0 4px;
  font-size: 16.5px;
  font-weight: 700;
}

.article-bottom-cta p {
  margin: 0;
  font-size: 13px;
  color: var(--muted);
}

.cta-buttons {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}

.btn-solid,
.btn-outline {
  padding: 9px 15px;
  border-radius: 10px;
  font-size: 13px;
  font-weight: 700;
  text-decoration: none;
}

.btn-solid {
  background: var(--accent);
  color: var(--on-accent);
}

.btn-outline {
  background: var(--surface);
  border: 1px solid var(--line);
  color: var(--ink);
}

/* Sticky Sidebar */
.article-sidebar {
  position: sticky;
  top: 82px;
  display: grid;
  gap: 16px;
}

.toc-card,
.side-promo-card {
  padding: 16px 18px;
  border-radius: 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
}

.toc-card strong {
  display: block;
  font-size: 13px;
  margin-bottom: 10px;
  color: var(--ink);
}

.toc-card nav {
  display: grid;
  gap: 6px;
}

.toc-card button {
  border: none;
  background: none;
  padding: 5px 8px;
  border-radius: 8px;
  text-align: left;
  font-size: 12.8px;
  line-height: 1.45;
  color: var(--muted);
  cursor: pointer;
}

.toc-card button:hover {
  background: var(--hover);
  color: var(--accent);
}

.promo-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 8px;
}

.promo-head strong {
  display: block;
  font-size: 14.5px;
}

.promo-head small {
  font-size: 11.5px;
  color: var(--muted);
}

.side-promo-card p {
  margin: 0 0 12px;
  font-size: 12.8px;
  line-height: 1.6;
  color: var(--muted);
}

.side-dl-link,
.side-web-link {
  display: block;
  text-align: center;
  padding: 8px 12px;
  border-radius: 10px;
  font-size: 12.5px;
  font-weight: 700;
  text-decoration: none;
}

.side-dl-link {
  background: var(--accent);
  color: var(--on-accent);
  margin-bottom: 7px;
}

.side-web-link {
  background: var(--page);
  border: 1px solid var(--line);
  color: var(--ink);
}

/* Related Articles */
.related-section {
  padding: 44px 0 54px;
}

.related-head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  margin-bottom: 16px;
}

.related-head h2 {
  margin: 0;
  font: 700 22px/1.3 var(--font-journal);
}

.related-head a {
  font-size: 13px;
  color: var(--accent);
  text-decoration: none;
  font-weight: 600;
}

.related-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 16px;
}

.related-card {
  padding: 16px 18px;
  border-radius: 15px;
  background: var(--surface);
  border: 1px solid var(--line);
  text-decoration: none;
  color: inherit;
  display: flex;
  flex-direction: column;
  gap: 8px;
  transition: border-color 0.15s, transform 0.15s;
}

.related-card:hover {
  border-color: var(--accent);
  transform: translateY(-2px);
}

.rel-cat {
  font-size: 11.5px;
  font-weight: 700;
  color: var(--accent);
}

.related-card h3 {
  margin: 0;
  font-size: 15px;
  line-height: 1.48;
}

.related-card small {
  margin-top: auto;
  font-size: 11.5px;
  color: var(--muted);
}

.not-found-box {
  padding: 80px 0;
  text-align: center;
}

.reader-footer {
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

@media (max-width: 920px) {
  .reader-nav {
    display: none;
  }
  .article-layout,
  .related-grid {
    grid-template-columns: minmax(0, 1fr);
  }
  .article-main {
    padding: 20px 18px 24px;
  }
  .article-sidebar {
    position: static;
  }
}
</style>
