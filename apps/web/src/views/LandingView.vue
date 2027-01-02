<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import { getArticlesForLocale } from '../content/articles-i18n.ts';
import { LOCALE_MAP, publicPathFor } from '../i18n/core.ts';
import type { AppLocale } from '../i18n/core.ts';
import { MARKETING_COPY } from '../i18n/marketing.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { useTheme } from '../state/useTheme.ts';
import { useAccount } from '../state/useAccount.ts';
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

interface DownloadManifest {
  version: string;
  releasedAt?: string;
  setupUrl?: string;
  setupSize?: string;
  portableUrl?: string;
  portableSize?: string;
}

const router = useRouter();
const { locale, browserSuggestedLocale, setLocale } = useLocaleState();
const { resolved, choose } = useTheme();
const account = useAccount();
const isDark = computed(() => resolved.value === 'dark');

const copy = computed(() => MARKETING_COPY[locale.value]);
const homePath = computed(() => publicPathFor(locale.value, '/'));
const articlesPath = computed(() => publicPathFor(locale.value, '/articles'));
const privacyPath = computed(() => publicPathFor(locale.value, '/privacy'));
const localizedArticles = computed(() => getArticlesForLocale(locale.value));
const dismissSuggest = ref(false);

async function acceptSuggestedLocale(target: AppLocale) {
  setLocale(target, true);
  const nextPath = publicPathFor(target, '/');
  await router.push(nextPath);
}

const heroBg = computed(() => (isDark.value ? coastNight : coastDay));
const sceneFocus = computed(() => (isDark.value ? focusNight : focusDay));
const sceneProjects = computed(() => (isDark.value ? projectsNight : projectsDay));
const sceneHabits = computed(() => (isDark.value ? habitsNight : habitsDay));
const sceneReview = computed(() => (isDark.value ? reviewNight : reviewDay));

// Interactive hero demo tasks so visitors can feel EchoTodo's micro-feedback right on the landing page
const demoChecks = reactive<[boolean, boolean, boolean]>([true, false, false]);
const demoColors = ['#3b73a5', '#3b73a5', '#588a69'] as const;
const demoImportant = [true, true, false] as const;
const demoTasks = computed(() =>
  copy.value.demo.tasks.map((item, idx) => ({
    id: `d${idx + 1}`,
    idx: idx as 0 | 1 | 2,
    title: item.title,
    tag: item.tag,
    color: demoColors[idx]!,
    important: demoImportant[idx]!,
    done: demoChecks[idx]!,
  })),
);
const demoHabitChecked = ref(false);
const demoDoneCount = computed(() => demoChecks.filter(Boolean).length);

const manifest = ref<DownloadManifest>({
  version: 'v0.3.1',
  setupUrl: '/downloads/EchoTodo-Setup-latest.exe',
  setupSize: '',
  portableUrl: '/downloads/EchoTodo-Windows-x64-latest.zip',
  portableSize: '',
});
const manifestLoaded = ref(false);
const downloadNotice = ref('');
const checkingDownload = ref<'setup' | 'portable' | null>(null);

onMounted(async () => {
  try {
    const res = await fetch('/downloads/latest.json', { cache: 'no-cache' });
    if (res.ok) {
      const contentType = res.headers.get('content-type') || '';
      if (contentType.includes('application/json')) {
        const data = (await res.json()) as Partial<DownloadManifest>;
        if (data.version) {
          manifest.value = {
            version: data.version,
            releasedAt: data.releasedAt,
            setupUrl: data.setupUrl || '/downloads/EchoTodo-Setup-latest.exe',
            setupSize: data.setupSize || '',
            portableUrl: data.portableUrl || '/downloads/EchoTodo-Windows-x64-latest.zip',
            portableSize: data.portableSize || '',
          };
          manifestLoaded.value = true;
        }
      }
    }
  } catch {
    // Silent fallback when latest.json is not yet published
  }
});

async function triggerDownload(kind: 'setup' | 'portable') {
  downloadNotice.value = '';
  const url = kind === 'setup' ? manifest.value.setupUrl : manifest.value.portableUrl;
  if (!url) return;

  checkingDownload.value = kind;
  try {
    const head = await fetch(url, { method: 'HEAD', cache: 'no-cache' });
    const ct = head.headers.get('content-type') || '';
    // Guard against SPA html fallback if nginx hasn't mounted /downloads yet
    if (head.ok && !ct.includes('text/html')) {
      const link = document.createElement('a');
      link.href = url;
      link.setAttribute('download', '');
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      return;
    }
    downloadNotice.value =
      kind === 'setup' ? copy.value.hero.setupPendingNotice : copy.value.hero.portablePendingNotice;
  } catch {
    downloadNotice.value = copy.value.hero.networkFallbackNotice;
  } finally {
    checkingDownload.value = null;
  }
}

function toggleTheme() {
  choose(isDark.value ? 'light' : 'dark');
}

function scrollToSection(id: string) {
  document.getElementById(id)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
}
</script>

<template>
  <div class="landing-root">
    <!-- Optional 1-click browser language banner when visiting `/` from an overseas browser -->
    <div
      v-if="browserSuggestedLocale && !dismissSuggest"
      class="locale-suggest-bar"
      role="region"
      aria-label="Language suggestion"
    >
      <div class="landing-container locale-suggest-inner">
        <span>🌐 {{ MARKETING_COPY[browserSuggestedLocale].suggestBanner(LOCALE_MAP[browserSuggestedLocale].nativeName) }}</span>
        <div class="locale-suggest-btns">
          <button type="button" class="suggest-go" @click="acceptSuggestedLocale(browserSuggestedLocale)">
            {{ MARKETING_COPY[browserSuggestedLocale].suggestAction }}
          </button>
          <button type="button" class="suggest-close" aria-label="Dismiss" @click="dismissSuggest = true">×</button>
        </div>
      </div>
    </div>

    <!-- Top Glass Navigation -->
    <header class="landing-topbar">
      <div class="landing-topbar-inner">
        <RouterLink :to="homePath" class="landing-brand" :aria-label="copy.nav.homeAria">
          <img :src="sproutIcon" width="36" height="36" alt="" />
          <div class="landing-brand-text">
            <strong>{{ copy.brandName }}</strong>
            <span>{{ copy.brandSub }}</span>
          </div>
        </RouterLink>

        <nav class="landing-nav-links" :aria-label="copy.nav.guideAria">
          <button type="button" @click="scrollToSection('features')">{{ copy.nav.features }}</button>
          <button type="button" @click="scrollToSection('desktop-mini')">{{ copy.nav.desktopMini }}</button>
          <RouterLink :to="articlesPath" class="landing-nav-anchor">{{ copy.nav.journal }}</RouterLink>
          <button type="button" @click="scrollToSection('downloads')">{{ copy.nav.downloads }}</button>
        </nav>

        <div class="landing-nav-actions">
          <LanguageSwitcher compact />
          <button
            type="button"
            class="landing-theme-btn"
            :title="isDark ? copy.nav.themeLightTitle : copy.nav.themeDarkTitle"
            :aria-label="isDark ? copy.nav.themeLightTitle : copy.nav.themeDarkTitle"
            @click="toggleTheme"
          >
            {{ isDark ? copy.nav.themeLight : copy.nav.themeDark }}
          </button>
          <RouterLink to="/today" class="landing-enter-pill">
            {{
              account.user
                ? copy.nav.enterWorkspaceUser(account.user.nickname || account.user.username)
                : copy.nav.openWebApp
            }}
          </RouterLink>
        </div>
      </div>
    </header>

    <!-- Section 1: Hero Showcase -->
    <section class="landing-hero">
      <div class="hero-backdrop" aria-hidden="true">
        <img :src="heroBg" alt="" />
        <div class="hero-backdrop-wash"></div>
      </div>

      <div class="landing-container hero-grid">
        <div class="hero-copy">
          <div class="hero-eyebrow">
            <span class="eyebrow-dot"></span>
            <span>{{ copy.hero.eyebrow }}</span>
          </div>

          <h1 class="hero-title">
            {{ copy.hero.titleMain }}
            <span>{{ copy.hero.titleSub }}</span>
          </h1>

          <p class="hero-desc">{{ copy.hero.desc }}</p>

          <div class="hero-cta-group">
            <button
              type="button"
              class="cta-btn cta-primary"
              :disabled="checkingDownload !== null"
              @click="triggerDownload('setup')"
            >
              <svg viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
                <path d="M2.5 4.3 9 3.4v6.1H2.5V4.3Zm7.5-1 8-1.1v7.3h-8V3.3ZM2.5 10.5H9v6.1l-6.5-.9v-5.2Zm7.5 0h8v7.3l-8-1.1v-6.2Z" />
              </svg>
              <div class="cta-btn-copy">
                <strong>{{ checkingDownload === 'setup' ? copy.hero.dlPreparing : copy.hero.dlWinTitle }}</strong>
                <small>{{ copy.hero.dlWinSub(manifest.version) }}</small>
              </div>
            </button>

            <RouterLink to="/today" class="cta-btn cta-secondary">
              <div class="cta-btn-copy">
                <strong>{{ copy.hero.openWebTitle }}</strong>
                <small>{{ copy.hero.openWebSub }}</small>
              </div>
            </RouterLink>
          </div>

          <div class="hero-sub-links">
            <button
              type="button"
              class="sub-link-btn"
              :disabled="checkingDownload !== null"
              @click="triggerDownload('portable')"
            >
              {{ copy.hero.dlPortable }}
            </button>
            <span class="sub-divider">·</span>
            <button type="button" class="sub-link-btn" @click="scrollToSection('downloads')">
              {{ copy.hero.otherPlatforms }}
            </button>
          </div>

          <div v-if="downloadNotice" class="landing-download-notice" role="status">
            <span>{{ downloadNotice }}</span>
            <RouterLink to="/today" class="notice-go-web">{{ copy.hero.tryWebNow }}</RouterLink>
          </div>
        </div>

        <!-- Interactive Live Journal + Floating Sticky Note Mockup -->
        <div class="hero-stage" :aria-label="copy.demo.stageAria">
          <div class="mock-main-window">
            <div class="mock-coast-banner" :style="{ backgroundImage: `url(${heroBg})` }">
              <div class="mock-coast-overlay">
                <div class="mock-coast-top">
                  <div>
                    <strong>{{ copy.demo.todayTitle }}</strong>
                    <span>{{ copy.demo.todayDateMeta }}</span>
                  </div>
                  <span class="mock-echo-chip">{{ copy.demo.echoChip }}</span>
                </div>
              </div>
            </div>

            <div class="mock-body">
              <div class="mock-habit-bar">
                <span class="mock-section-tag">{{ copy.demo.habitTag }}</span>
                <button
                  type="button"
                  class="mock-habit-pill"
                  :class="{ checked: demoHabitChecked }"
                  @click="demoHabitChecked = !demoHabitChecked"
                >
                  <span>{{ demoHabitChecked ? '✓' : '○' }}</span>
                  {{ copy.demo.habitTitle }}
                  <small>{{ demoHabitChecked ? copy.demo.habitDone : copy.demo.habitTry }}</small>
                </button>
              </div>

              <div class="mock-list-head">
                <span>{{ copy.demo.listHead }}</span>
                <small>{{ copy.demo.listProgress(demoDoneCount, demoTasks.length) }}</small>
              </div>

              <ul class="mock-task-list">
                <li
                  v-for="item in demoTasks"
                  :key="item.id"
                  :class="{ 'is-done': item.done }"
                  @click="demoChecks[item.idx] = !demoChecks[item.idx]"
                >
                  <span class="mock-check" :class="{ checked: item.done }">
                    <template v-if="item.done">✓</template>
                  </span>
                  <div class="mock-task-main">
                    <span class="mock-task-title">{{ item.title }}</span>
                    <div class="mock-task-badges">
                      <span class="mock-proj-pill" :style="{ '--p-color': item.color }">
                        <i></i>{{ item.tag }}
                      </span>
                      <span v-if="item.important && !item.done" class="mock-star-pill">{{ copy.demo.importantBadge }}</span>
                    </div>
                  </div>
                </li>
              </ul>
            </div>
          </div>

          <!-- Overlapping Top-Right Desktop Floating Sticky Note Preview -->
          <div class="mock-floating-note" aria-hidden="true">
            <div class="mock-note-accent"></div>
            <div class="mock-note-head">
              <img :src="sproutIcon" width="18" height="18" alt="" />
              <strong>{{ copy.demo.todayTitle }}</strong>
              <span class="mock-note-count">{{ demoDoneCount }}/{{ demoTasks.length }}</span>
              <span class="mock-note-pins">📌 88%</span>
            </div>
            <div class="mock-note-focus">{{ copy.demo.miniFocus }}</div>
            <div class="mock-note-input">{{ copy.demo.miniInput }}</div>
            <div class="mock-note-caption">{{ copy.demo.miniCaption }}</div>
          </div>
        </div>
      </div>
    </section>

    <!-- Section 2: Desktop Exclusive Highlight + 4 Core Feature Stories -->
    <section id="features" class="landing-section">
      <div class="landing-container">
        <div class="section-intro">
          <span class="section-kicker">{{ copy.features.kicker }}</span>
          <h2>{{ copy.features.heading }}</h2>
          <p>{{ copy.features.subheading }}</p>
        </div>

        <div class="feature-bento">
          <!-- Feature 1 -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneReview" :alt="copy.features.cards[0].alt" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">{{ copy.features.cards[0].tag }}</span>
              <h3>{{ copy.features.cards[0].title }}</h3>
              <p>
                {{ copy.features.cards[0].descPrefix }}<code>{{ copy.features.cards[0].codeSample }}</code>{{ copy.features.cards[0].descSuffix }}
              </p>
            </div>
          </article>

          <!-- Feature 2: Desktop Floating Note -->
          <article id="desktop-mini" class="bento-card is-highlighted">
            <div class="bento-art">
              <img :src="heroBg" :alt="copy.features.cards[1].alt" loading="lazy" />
              <span class="desktop-exclusive-badge">{{ copy.features.desktopBadge }}</span>
            </div>
            <div class="bento-content">
              <span class="bento-tag">{{ copy.features.cards[1].tag }}</span>
              <h3>{{ copy.features.cards[1].title }}</h3>
              <p>
                {{ copy.features.cards[1].descPrefix }}<code>{{ copy.features.cards[1].codeSample }}</code>{{ copy.features.cards[1].descSuffix }}
              </p>
            </div>
          </article>

          <!-- Feature 3: Projects & Teams -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneProjects" :alt="copy.features.cards[2].alt" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">{{ copy.features.cards[2].tag }}</span>
              <h3>{{ copy.features.cards[2].title }}</h3>
              <p>{{ copy.features.cards[2].desc }}</p>
            </div>
          </article>

          <!-- Feature 4: Pomodoro & Yesterday's Echo -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneFocus" :alt="copy.features.cards[3].alt" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">{{ copy.features.cards[3].tag }}</span>
              <h3>{{ copy.features.cards[3].title }}</h3>
              <p>{{ copy.features.cards[3].desc }}</p>
            </div>
          </article>
        </div>
      </div>
    </section>

    <!-- Section 3: Three Gentle Promises -->
    <section id="philosophy" class="landing-section philosophy-section">
      <div class="landing-container">
        <div class="section-intro">
          <span class="section-kicker">{{ copy.promises.kicker }}</span>
          <h2>{{ copy.promises.heading }}</h2>
          <p>{{ copy.promises.subheading }}</p>
        </div>

        <div class="promise-grid">
          <div v-for="(item, idx) in copy.promises.items" :key="idx" class="promise-card">
            <span class="promise-num">{{ item.pill }}</span>
            <h3>{{ item.title }}</h3>
            <p>{{ item.desc }}</p>
          </div>
        </div>
      </div>
    </section>

    <!-- Section 3.5: SEO Journal Articles Preview -->
    <section id="articles-preview" class="landing-section">
      <div class="landing-container">
        <div class="articles-preview-head">
          <div>
            <span class="section-kicker">{{ copy.articlesPreview.kicker }}</span>
            <h2>{{ copy.articlesPreview.heading }}</h2>
          </div>
          <RouterLink :to="articlesPath" class="view-all-articles">
            {{ copy.articlesPreview.viewAll(localizedArticles.length) }}
          </RouterLink>
        </div>

        <div class="landing-articles-grid">
          <RouterLink
            v-for="art in localizedArticles.slice(0, 4)"
            :key="art.slug"
            :to="publicPathFor(locale, `/articles/${art.slug}`)"
            class="landing-article-card"
          >
            <div class="la-meta">
              <span class="la-cat">{{ art.category }}</span>
              <span>{{ copy.articlesPreview.readingMins(art.readingMinutes) }}</span>
            </div>
            <h3>{{ art.title }}</h3>
            <p>{{ art.summary }}</p>
            <span class="la-read">{{ copy.articlesPreview.readArticle }}</span>
          </RouterLink>
        </div>
      </div>
    </section>

    <!-- Section 4: Multi-Platform Download Hub -->
    <section id="downloads" class="landing-section downloads-section">
      <div class="downloads-bg-art" aria-hidden="true">
        <img :src="sceneHabits" alt="" loading="lazy" />
        <div class="downloads-bg-fade"></div>
      </div>

      <div class="landing-container downloads-inner">
        <div class="section-intro">
          <span class="section-kicker">{{ copy.downloads.kicker }}</span>
          <h2>{{ copy.downloads.heading }}</h2>
          <p>{{ copy.downloads.subheading }}</p>
        </div>

        <div class="platform-grid">
          <!-- Windows Featured Card -->
          <article class="platform-card is-featured">
            <div class="platform-head">
              <div class="platform-icon win">
                <svg viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
                  <path d="M2.5 4.3 9 3.4v6.1H2.5V4.3Zm7.5-1 8-1.1v7.3h-8V3.3ZM2.5 10.5H9v6.1l-6.5-.9v-5.2Zm7.5 0h8v7.3l-8-1.1v-6.2Z" />
                </svg>
              </div>
              <div>
                <div class="platform-title-row">
                  <h3>{{ copy.downloads.win.title }}</h3>
                  <span class="recommend-pill">{{ copy.downloads.win.badge(manifest.version) }}</span>
                </div>
                <small>{{ copy.downloads.win.osNote }}</small>
              </div>
            </div>

            <ul class="platform-perks">
              <li v-for="(perk, idx) in copy.downloads.win.perks" :key="idx">{{ perk }}</li>
            </ul>

            <div class="win-download-buttons">
              <button
                type="button"
                class="dl-btn dl-primary"
                :disabled="checkingDownload !== null"
                @click="triggerDownload('setup')"
              >
                <strong>{{ copy.downloads.win.setupBtn }}</strong>
                <small>{{
                  copy.downloads.win.setupSub(
                    manifestLoaded && manifest.setupSize ? manifest.setupSize : copy.downloads.win.setupDefaultSize,
                  )
                }}</small>
              </button>

              <button
                type="button"
                class="dl-btn dl-outline"
                :disabled="checkingDownload !== null"
                @click="triggerDownload('portable')"
              >
                <strong>{{ copy.downloads.win.portableBtn }}</strong>
                <small>{{
                  copy.downloads.win.portableSub(
                    manifestLoaded && manifest.portableSize
                      ? manifest.portableSize
                      : copy.downloads.win.portableDefaultSize,
                  )
                }}</small>
              </button>
            </div>
            <p class="win-trust-note">{{ copy.downloads.win.trustNote }}</p>
          </article>

          <!-- Web App Card -->
          <article class="platform-card">
            <div class="platform-head">
              <div class="platform-icon web">🌐</div>
              <div>
                <div class="platform-title-row">
                  <h3>{{ copy.downloads.web.title }}</h3>
                  <span class="ready-pill">{{ copy.downloads.web.badge }}</span>
                </div>
                <small>{{ copy.downloads.web.osNote }}</small>
              </div>
            </div>

            <ul class="platform-perks">
              <li v-for="(perk, idx) in copy.downloads.web.perks" :key="idx">{{ perk }}</li>
            </ul>

            <div class="platform-bottom">
              <RouterLink to="/today" class="dl-btn dl-web">
                <strong>{{ copy.downloads.web.btn }}</strong>
                <small>{{ copy.downloads.web.sub }}</small>
              </RouterLink>
            </div>
          </article>

          <!-- macOS Card -->
          <article class="platform-card is-upcoming">
            <div class="platform-head">
              <div class="platform-icon apple">⌘</div>
              <div>
                <div class="platform-title-row">
                  <h3>{{ copy.downloads.mac.title }}</h3>
                  <span class="soon-pill">{{ copy.downloads.mac.badge }}</span>
                </div>
                <small>{{ copy.downloads.mac.osNote }}</small>
              </div>
            </div>
            <p class="upcoming-desc">{{ copy.downloads.mac.desc }}</p>
          </article>

          <!-- iOS Card -->
          <article class="platform-card is-upcoming">
            <div class="platform-head">
              <div class="platform-icon ios">📱</div>
              <div>
                <div class="platform-title-row">
                  <h3>{{ copy.downloads.ios.title }}</h3>
                  <span class="soon-pill">{{ copy.downloads.ios.badge }}</span>
                </div>
                <small>{{ copy.downloads.ios.osNote }}</small>
              </div>
            </div>
            <p class="upcoming-desc">{{ copy.downloads.ios.desc }}</p>
          </article>
        </div>

        <div v-if="downloadNotice" class="landing-download-notice centered-notice" role="status">
          <span>{{ downloadNotice }}</span>
          <RouterLink to="/today" class="notice-go-web">{{ copy.hero.tryWebNow }}</RouterLink>
        </div>
      </div>
    </section>

    <!-- Footer -->
    <footer class="landing-footer">
      <div class="landing-container footer-inner">
        <div class="footer-brand">
          <img :src="sproutIcon" width="28" height="28" alt="" />
          <strong>{{ copy.footer.brandTitle }}</strong>
          <span>{{ copy.footer.motto }}</span>
        </div>
        <div class="footer-links">
          <RouterLink to="/today">{{ copy.footer.workspace }}</RouterLink>
          <RouterLink :to="articlesPath">{{ copy.footer.articles }}</RouterLink>
          <RouterLink :to="privacyPath">{{ copy.footer.privacy }}</RouterLink>
          <button type="button" @click="scrollToSection('features')">{{ copy.footer.features }}</button>
          <button type="button" @click="scrollToSection('downloads')">{{ copy.footer.downloads }}</button>
          <button type="button" @click="toggleTheme">
            {{ isDark ? copy.footer.lightTheme : copy.footer.darkTheme }}
          </button>
        </div>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.landing-root {
  min-height: 100dvh;
  background: var(--page);
  color: var(--ink);
  background-image: radial-gradient(circle, var(--dot) 0.85px, transparent 1px);
  background-size: 20px 20px;
}

.landing-container {
  width: min(1160px, calc(100% - 40px));
  margin-inline: auto;
}

/* Top Glass Navbar */
.landing-topbar {
  position: sticky;
  top: 0;
  z-index: 50;
  backdrop-filter: blur(14px);
  background: color-mix(in srgb, var(--page) 82%, transparent);
  border-bottom: 1px solid color-mix(in srgb, var(--line) 75%, transparent);
}

.landing-topbar-inner {
  width: min(1160px, calc(100% - 40px));
  height: 64px;
  margin-inline: auto;
  display: flex;
  flex-wrap: nowrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
}

.locale-suggest-bar {
  background: color-mix(in srgb, var(--accent-soft) 75%, var(--surface));
  border-bottom: 1px solid color-mix(in srgb, var(--accent) 24%, var(--line));
  font-size: 12.5px;
  color: var(--ink);
}

.locale-suggest-inner {
  min-height: 38px;
  padding: 4px 0;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}

.locale-suggest-btns {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.suggest-go {
  border: none;
  background: var(--accent);
  color: var(--on-accent, #fff);
  padding: 3px 11px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
}

.suggest-close {
  border: none;
  background: transparent;
  color: var(--muted);
  font-size: 16px;
  line-height: 1;
  padding: 2px 6px;
  cursor: pointer;
}

.win-trust-note {
  margin: 12px 0 0;
  font-size: 11.5px;
  line-height: 1.55;
  color: var(--muted);
}

.landing-brand {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  text-decoration: none;
  color: var(--ink);
  white-space: nowrap;
  flex-shrink: 0;
}

.landing-brand-text {
  display: flex;
  align-items: baseline;
  gap: 7px;
}

.landing-brand-text strong {
  font: 700 23px/1 var(--font-journal);
  letter-spacing: 0.04em;
}

.landing-brand-text span {
  font-size: 12px;
  color: var(--muted);
  font-weight: 500;
}

.landing-nav-links {
  display: flex;
  align-items: center;
  gap: 4px;
  flex-wrap: nowrap;
  min-width: 0;
}

.landing-nav-links button,
.landing-nav-links .landing-nav-anchor {
  border: none;
  background: transparent;
  color: var(--muted);
  padding: 6px 10px;
  border-radius: 999px;
  font-size: 13px;
  font-weight: 500;
  text-decoration: none;
  white-space: nowrap;
  cursor: pointer;
  transition: background 0.15s, color 0.15s;
}

.landing-nav-links button:hover,
.landing-nav-links .landing-nav-anchor:hover {
  background: var(--hover);
  color: var(--ink);
}

.landing-nav-actions {
  display: flex;
  align-items: center;
  gap: 8px;
  flex-wrap: nowrap;
  flex-shrink: 0;
}

.landing-theme-btn {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  padding: 5px 11px;
  border-radius: 999px;
  font-size: 12.5px;
  white-space: nowrap;
  cursor: pointer;
  transition: border-color 0.15s, color 0.15s;
}

.landing-theme-btn:hover {
  border-color: var(--accent);
  color: var(--accent);
}

.landing-enter-pill {
  display: inline-block;
  max-width: 220px;
  padding: 7px 15px;
  border-radius: 999px;
  background: var(--accent);
  color: var(--on-accent);
  font-size: 13px;
  font-weight: 600;
  line-height: 1.25;
  text-decoration: none;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  transition: opacity 0.15s, transform 0.15s;
}

.landing-enter-pill:hover {
  opacity: 0.92;
  transform: translateY(-1px);
}

/* Hero Section */
.landing-hero {
  position: relative;
  overflow: hidden;
  padding: 54px 0 68px;
}

.hero-backdrop {
  position: absolute;
  inset: 0;
  z-index: 0;
  pointer-events: none;
}

.hero-backdrop img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 35%;
  opacity: 0.24;
  filter: saturate(1.08);
}

.hero-backdrop-wash {
  position: absolute;
  inset: 0;
  background: linear-gradient(
    180deg,
    color-mix(in srgb, var(--page) 55%, transparent) 0%,
    color-mix(in srgb, var(--page) 82%, transparent) 62%,
    var(--page) 100%
  );
}

.hero-grid {
  position: relative;
  z-index: 1;
  display: grid;
  grid-template-columns: minmax(0, 1.06fr) minmax(0, 0.94fr);
  gap: 44px;
  align-items: center;
}

.hero-eyebrow {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 5px 13px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--surface) 88%, transparent);
  border: 1px solid var(--line);
  font-size: 12.5px;
  font-weight: 600;
  color: var(--accent);
  box-shadow: var(--shadow);
}

.eyebrow-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #588a69;
}

.hero-title {
  margin: 18px 0 16px;
  font: 700 clamp(34px, 4.2vw, 48px) / 1.22 var(--font-journal);
  letter-spacing: 0.02em;
  color: var(--ink);
}

.hero-title span {
  display: block;
  margin-top: 8px;
  font-size: clamp(21px, 2.35vw, 28px);
  font-weight: 600;
  color: color-mix(in srgb, var(--ink) 82%, var(--muted));
}

:lang(en) .hero-title {
  font-size: clamp(26px, 2.95vw, 36px);
  letter-spacing: -0.01em;
}

:lang(ja) .hero-title {
  font-size: clamp(24px, 2.8vw, 34px);
  letter-spacing: 0;
}

:lang(ko) .hero-title {
  font-size: clamp(23px, 2.6vw, 31.5px);
  letter-spacing: -0.01em;
}

:lang(en) .hero-title span,
:lang(ja) .hero-title span {
  font-size: clamp(17px, 1.8vw, 21.5px);
}

:lang(ko) .hero-title span {
  font-size: clamp(16px, 1.68vw, 20px);
}

.hero-desc {
  margin: 0 0 26px;
  font-size: 15.5px;
  line-height: 1.78;
  color: var(--muted);
  max-width: 556px;
}

.hero-cta-group {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px;
}

.cta-btn {
  min-width: 0;
  display: inline-flex;
  align-items: center;
  gap: 11px;
  padding: 12px 15px;
  border-radius: 14px;
  text-decoration: none;
  text-align: left;
  cursor: pointer;
  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
}

.cta-btn:hover:not(:disabled) {
  transform: translateY(-2px);
}

.cta-primary {
  border: 1px solid var(--accent);
  background: var(--accent);
  color: var(--on-accent);
  box-shadow: 0 10px 24px color-mix(in srgb, var(--accent) 26%, transparent);
}

.cta-primary svg {
  width: 22px;
  height: 22px;
  flex: none;
}

.cta-secondary {
  border: 1.5px solid var(--line);
  background: color-mix(in srgb, var(--surface) 92%, transparent);
  color: var(--ink);
  box-shadow: var(--shadow);
}

.cta-secondary:hover {
  border-color: var(--accent);
}

.cta-btn-copy {
  min-width: 0;
  display: grid;
  gap: 2px;
}

.cta-btn-copy strong {
  font-size: 14.5px;
  font-weight: 700;
  line-height: 1.25;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.cta-btn-copy small {
  font-size: 11.5px;
  opacity: 0.86;
  line-height: 1.3;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.hero-sub-links {
  margin-top: 14px;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  font-size: 12.5px;
  color: var(--muted);
}

.sub-link-btn {
  border: none;
  background: none;
  padding: 2px 0;
  color: var(--muted);
  font-size: 12.5px;
  cursor: pointer;
  text-decoration: underline;
  text-underline-offset: 4px;
  text-decoration-color: color-mix(in srgb, var(--muted) 45%, transparent);
}

.sub-link-btn:hover {
  color: var(--accent);
  text-decoration-color: var(--accent);
}

.landing-download-notice {
  margin-top: 14px;
  padding: 11px 14px;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, var(--warm, #b87d1c) 38%, var(--line));
  background: color-mix(in srgb, var(--butter, #ffe59e) 26%, var(--surface));
  font-size: 13px;
  line-height: 1.55;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}

.centered-notice {
  max-width: 720px;
  margin: 18px auto 0;
}

.notice-go-web {
  color: var(--accent);
  font-weight: 700;
  text-decoration: none;
  white-space: nowrap;
}

/* Interactive Hero Stage */
.hero-stage {
  position: relative;
  padding: 14px 18px 26px 0;
}

.mock-main-window {
  border-radius: 18px;
  overflow: hidden;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: 0 20px 48px rgba(18, 28, 45, 0.14);
}

.mock-coast-banner {
  height: 118px;
  background-size: cover;
  background-position: center 48%;
  position: relative;
}

.mock-coast-overlay {
  position: absolute;
  inset: 0;
  padding: 16px 18px;
  background: linear-gradient(180deg, rgba(16, 30, 48, 0.48), rgba(16, 30, 48, 0.24));
  color: #fff;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}

.mock-coast-top {
  display: flex;
  flex-wrap: nowrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 8px;
}

.mock-coast-top > div {
  min-width: 0;
  white-space: nowrap;
}

.mock-coast-top strong {
  display: block;
  font: 700 24px/1.15 var(--font-journal);
}

.mock-coast-top span {
  font-size: 11.5px;
  opacity: 0.92;
}

.mock-echo-chip {
  max-width: 66%;
  padding: 3px 10px;
  border-radius: 999px;
  background: rgba(15, 30, 48, 0.52);
  border: 1px solid rgba(255, 255, 255, 0.3);
  backdrop-filter: blur(6px);
  font-size: 11px !important;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.mock-body {
  padding: 14px 16px 16px;
  display: grid;
  gap: 12px;
}

.mock-habit-bar {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}

.mock-section-tag {
  font-size: 11.5px;
  font-weight: 600;
  color: var(--muted);
}

.mock-habit-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font-size: 12px;
  cursor: pointer;
  transition: all 0.16s ease;
}

.mock-habit-pill.checked {
  background: color-mix(in srgb, #588a69 16%, var(--surface));
  border-color: color-mix(in srgb, #588a69 48%, var(--line));
  color: #467556;
  font-weight: 600;
}

.mock-habit-pill small {
  font-size: 10.5px;
  color: var(--muted);
}

.mock-list-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 12px;
  color: var(--muted);
}

.mock-task-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 7px;
}

.mock-task-list li {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 9px 11px;
  border-radius: 11px;
  border: 1px solid var(--line);
  background: var(--page);
  cursor: pointer;
  transition: background 0.15s, border-color 0.15s;
}

.mock-task-list li:hover {
  border-color: color-mix(in srgb, var(--accent) 42%, var(--line));
}

.mock-task-list li.is-done {
  opacity: 0.68;
  background: transparent;
}

.mock-check {
  width: 18px;
  height: 18px;
  margin-top: 1px;
  border-radius: 50%;
  border: 1.6px solid var(--muted);
  display: inline-grid;
  place-items: center;
  font-size: 11px;
  font-weight: 700;
  flex: none;
  transition: transform 0.16s cubic-bezier(0.34, 1.56, 0.64, 1), background 0.15s;
}

.mock-check.checked {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--on-accent);
  transform: scale(1.08);
}

.mock-task-main {
  min-width: 0;
  display: grid;
  gap: 4px;
}

.mock-task-title {
  font-size: 13.5px;
  font-weight: 500;
  line-height: 1.35;
}

.mock-task-list li.is-done .mock-task-title {
  text-decoration: line-through;
  color: var(--muted);
}

.mock-task-badges {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}

.mock-proj-pill {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 1px 7px;
  border-radius: 999px;
  font-size: 10.5px;
  font-weight: 600;
  color: var(--p-color);
  background: color-mix(in srgb, var(--p-color) 13%, transparent);
}

.mock-proj-pill i {
  width: 5px;
  height: 5px;
  border-radius: 50%;
  background: var(--p-color);
}

.mock-star-pill {
  padding: 1px 7px;
  border-radius: 999px;
  font-size: 10.5px;
  font-weight: 600;
  background: color-mix(in srgb, var(--butter, #ffe59e) 55%, var(--surface));
  color: var(--warm, #9b6512);
}

/* Floating Sticky Note Overlay Card */
.mock-floating-note {
  position: absolute;
  right: -4px;
  bottom: -4px;
  width: 242px;
  border-radius: 14px;
  overflow: hidden;
  background: color-mix(in srgb, var(--surface) 94%, transparent);
  backdrop-filter: blur(12px);
  border: 1px solid color-mix(in srgb, var(--accent) 32%, var(--line));
  box-shadow: 0 16px 36px rgba(15, 24, 38, 0.22);
}

.mock-note-accent {
  height: 3px;
  background: linear-gradient(90deg, #4f8cc9, #e9b44c, #6ea986);
}

.mock-note-head {
  padding: 8px 10px;
  display: flex;
  align-items: center;
  gap: 6px;
  border-bottom: 1px solid var(--line);
  font-size: 12.5px;
}

.mock-note-count {
  padding: 1px 6px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-size: 10.5px;
  font-weight: 700;
}

.mock-note-pins {
  margin-left: auto;
  font-size: 10.5px;
  color: var(--muted);
}

.mock-note-focus {
  padding: 6px 10px;
  background: color-mix(in srgb, var(--accent) 12%, transparent);
  color: var(--accent);
  font-size: 11px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.mock-note-input {
  margin: 8px 10px 6px;
  padding: 5px 9px;
  border-radius: 8px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--muted);
  font-size: 11px;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.mock-note-caption {
  padding: 0 10px 9px;
  font-size: 10.5px;
  color: var(--accent);
  font-weight: 600;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

/* Sections */
.landing-section {
  padding: 68px 0;
}

.section-intro {
  text-align: center;
  max-width: 650px;
  margin: 0 auto 42px;
}

.section-kicker {
  display: inline-block;
  font-size: 11.5px;
  font-weight: 700;
  letter-spacing: 0.16em;
  color: var(--accent);
  margin-bottom: 8px;
}

.section-intro h2 {
  margin: 0 0 12px;
  font: 700 clamp(26px, 3vw, 34px) / 1.3 var(--font-journal);
}

.section-intro p {
  margin: 0;
  font-size: 14.5px;
  line-height: 1.7;
  color: var(--muted);
}

/* Feature Bento Grid */
.feature-bento {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 22px;
}

.bento-card {
  border-radius: 18px;
  overflow: hidden;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: flex;
  flex-direction: column;
  transition: transform 0.18s ease, border-color 0.18s ease;
}

.bento-card:hover {
  transform: translateY(-3px);
  border-color: color-mix(in srgb, var(--accent) 42%, var(--line));
}

.bento-card.is-highlighted {
  border-color: color-mix(in srgb, var(--accent) 48%, var(--line));
}

.bento-art {
  position: relative;
  height: 185px;
  overflow: hidden;
}

.bento-art img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 42%;
  transition: transform 0.4s ease;
}

.bento-card:hover .bento-art img {
  transform: scale(1.03);
}

.desktop-exclusive-badge {
  position: absolute;
  top: 12px;
  right: 12px;
  padding: 4px 11px;
  border-radius: 999px;
  background: rgba(18, 32, 52, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.35);
  color: #ffe39f;
  font-size: 11.5px;
  font-weight: 700;
  backdrop-filter: blur(6px);
}

.bento-content {
  padding: 20px 22px 22px;
  display: grid;
  gap: 8px;
}

.bento-tag {
  font-size: 12px;
  font-weight: 700;
  color: var(--accent);
}

.bento-content h3 {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
  line-height: 1.4;
}

.bento-content p {
  margin: 0;
  font-size: 13.8px;
  line-height: 1.72;
  color: var(--muted);
}

.bento-content code,
.platform-perks code {
  padding: 1px 6px;
  border-radius: 6px;
  background: var(--page);
  border: 1px solid var(--line);
  font-size: 12.5px;
  color: var(--ink);
}

/* Philosophy Section */
.philosophy-section {
  background: color-mix(in srgb, var(--sidebar) 65%, var(--page));
  border-block: 1px solid var(--line);
}

.promise-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 18px;
}

.promise-card {
  padding: 22px 22px 24px;
  border-radius: 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: grid;
  gap: 8px;
}

.promise-num {
  font-size: 13px;
  font-weight: 700;
  color: var(--accent);
}

.promise-card h3 {
  margin: 0;
  font: 700 19px/1.35 var(--font-journal);
}

.promise-card p {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.72;
  color: var(--muted);
}

/* Articles Preview Section on Homepage */
.articles-preview-head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 26px;
}

.articles-preview-head h2 {
  margin: 0;
  font: 700 clamp(24px, 2.8vw, 31px) / 1.3 var(--font-journal);
}

.view-all-articles {
  color: var(--accent);
  font-size: 13.5px;
  font-weight: 700;
  text-decoration: none;
}

.landing-articles-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.landing-article-card {
  padding: 20px 22px;
  border-radius: 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  text-decoration: none;
  color: inherit;
  display: flex;
  flex-direction: column;
  gap: 8px;
  transition: transform 0.16s ease, border-color 0.16s ease;
}

.landing-article-card:hover {
  transform: translateY(-2px);
  border-color: color-mix(in srgb, var(--accent) 45%, var(--line));
}

.la-meta {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 12px;
  color: var(--muted);
}

.la-cat {
  padding: 2px 9px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 700;
}

.landing-article-card h3 {
  margin: 0;
  font-size: 16.5px;
  font-weight: 700;
  line-height: 1.45;
}

.landing-article-card p {
  margin: 0;
  font-size: 13.2px;
  line-height: 1.65;
  color: var(--muted);
}

.la-read {
  margin-top: auto;
  padding-top: 4px;
  font-size: 12.8px;
  font-weight: 700;
  color: var(--accent);
}

/* Downloads Hub */
.downloads-section {
  position: relative;
  overflow: hidden;
}

.downloads-bg-art {
  position: absolute;
  inset: auto 0 0 0;
  height: 260px;
  z-index: 0;
  pointer-events: none;
}

.downloads-bg-art img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 52%;
  opacity: 0.34;
}

.downloads-bg-fade {
  position: absolute;
  inset: 0;
  background: linear-gradient(180deg, var(--page) 0%, transparent 100%);
}

.downloads-inner {
  position: relative;
  z-index: 1;
}

.platform-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.platform-card {
  padding: 22px 24px;
  border-radius: 18px;
  background: color-mix(in srgb, var(--surface) 94%, transparent);
  backdrop-filter: blur(8px);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: flex;
  flex-direction: column;
  gap: 14px;
}

.platform-card.is-featured {
  border-width: 1.5px;
  border-color: color-mix(in srgb, var(--accent) 55%, var(--line));
}

.platform-head {
  display: flex;
  align-items: center;
  gap: 14px;
}

.platform-icon {
  width: 44px;
  height: 44px;
  border-radius: 12px;
  display: grid;
  place-items: center;
  font-size: 20px;
  flex: none;
  background: var(--accent-soft);
  color: var(--accent);
}

.platform-icon.win svg {
  width: 21px;
  height: 21px;
}

.platform-title-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.platform-title-row h3 {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
}

.platform-head small {
  color: var(--muted);
  font-size: 12.5px;
}

.recommend-pill,
.ready-pill,
.soon-pill {
  padding: 2px 9px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 700;
}

.recommend-pill {
  background: var(--accent);
  color: var(--on-accent);
}

.ready-pill {
  background: color-mix(in srgb, #588a69 18%, var(--surface));
  color: #487758;
}

.soon-pill {
  background: var(--page);
  border: 1px solid var(--line);
  color: var(--muted);
}

.platform-perks {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 7px;
  font-size: 13.5px;
  line-height: 1.55;
  color: var(--muted);
}

.platform-perks strong {
  color: var(--ink);
}

.win-download-buttons {
  margin-top: auto;
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
  gap: 10px;
}

.platform-bottom {
  margin-top: auto;
}

.dl-btn {
  width: 100%;
  padding: 11px 14px;
  border-radius: 12px;
  display: grid;
  gap: 2px;
  text-align: left;
  text-decoration: none;
  cursor: pointer;
  transition: transform 0.15s, border-color 0.15s, background 0.15s;
}

.dl-btn:hover:not(:disabled) {
  transform: translateY(-1px);
}

.dl-btn strong {
  font-size: 13.5px;
  font-weight: 700;
}

.dl-btn small {
  font-size: 11px;
  opacity: 0.85;
}

.dl-primary {
  border: 1px solid var(--accent);
  background: var(--accent);
  color: var(--on-accent);
}

.dl-outline {
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
}

.dl-outline:hover {
  border-color: var(--accent);
}

.dl-web {
  border: 1px solid color-mix(in srgb, var(--accent) 42%, var(--line));
  background: var(--accent-soft);
  color: var(--accent);
}

.upcoming-desc {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.68;
  color: var(--muted);
}

/* Footer */
.landing-footer {
  border-top: 1px solid var(--line);
  padding: 24px 0 32px;
  background: var(--sidebar);
}

.footer-inner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  font-size: 13px;
  color: var(--muted);
}

.footer-brand {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.footer-brand strong {
  color: var(--ink);
  font-family: var(--font-journal);
  font-size: 16px;
}

.footer-links {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 16px;
}

.footer-links a,
.footer-links button {
  border: none;
  background: none;
  padding: 0;
  color: var(--muted);
  font-size: 13px;
  text-decoration: none;
  cursor: pointer;
}

.footer-links a:hover,
.footer-links button:hover {
  color: var(--accent);
}

@media (min-width: 961px) {
  .mock-task-list li:last-child {
    padding-right: 232px;
  }
}

@media (max-width: 960px) {
  .landing-nav-links {
    display: none;
  }
  .hero-grid,
  .feature-bento,
  .promise-grid,
  .landing-articles-grid,
  .platform-grid {
    grid-template-columns: minmax(0, 1fr);
  }
  .hero-stage {
    padding-right: 0;
  }
  .mock-floating-note {
    position: relative;
    right: auto;
    bottom: auto;
    width: 100%;
    margin-top: 12px;
  }
}

@media (max-width: 620px) {
  .hero-cta-group {
    grid-template-columns: minmax(0, 1fr);
  }
  .landing-brand-text span,
  .landing-theme-btn {
    display: none;
  }
}
</style>
