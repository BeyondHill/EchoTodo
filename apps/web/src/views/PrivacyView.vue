<script setup lang="ts">
import { computed } from 'vue';
import { publicPathFor } from '../i18n/core.ts';
import { MARKETING_COPY } from '../i18n/marketing.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { useTheme } from '../state/useTheme.ts';
import LanguageSwitcher from '../components/LanguageSwitcher.vue';
import sproutIcon from '../assets/sprout.svg';

const { locale } = useLocaleState();
const { resolved, choose } = useTheme();
const isDark = computed(() => resolved.value === 'dark');

const copy = computed(() => MARKETING_COPY[locale.value]);
const homePath = computed(() => publicPathFor(locale.value, '/'));
const articlesPath = computed(() => publicPathFor(locale.value, '/articles'));

function toggleTheme() {
  choose(isDark.value ? 'light' : 'dark');
}
</script>

<template>
  <div class="privacy-root">
    <header class="privacy-topbar">
      <div class="privacy-topbar-inner">
        <RouterLink :to="homePath" class="privacy-brand">
          <img :src="sproutIcon" width="34" height="34" alt="" />
          <strong>{{ copy.brandName }}</strong>
          <span>{{ copy.nav.privacy }}</span>
        </RouterLink>

        <nav class="privacy-nav" :aria-label="copy.nav.guideAria">
          <RouterLink :to="homePath">{{ copy.editorial.homeLink }}</RouterLink>
          <RouterLink :to="articlesPath">{{ copy.editorial.articlesLink }}</RouterLink>
          <RouterLink :to="{ path: homePath, hash: '#downloads' }">{{ copy.editorial.downloadsLink }}</RouterLink>
        </nav>

        <div class="privacy-actions">
          <LanguageSwitcher compact />
          <button type="button" class="theme-chip" @click="toggleTheme">
            {{ isDark ? copy.nav.themeLight : copy.nav.themeDark }}
          </button>
          <RouterLink to="/today" class="enter-app-btn">{{ copy.nav.openWebApp }}</RouterLink>
        </div>
      </div>
    </header>

    <main class="privacy-container">
      <article class="privacy-paper">
        <header class="privacy-header">
          <span class="privacy-kicker">{{ copy.privacy.kicker }}</span>
          <h1>{{ copy.privacy.heading }}</h1>
          <p class="privacy-updated">{{ copy.privacy.updatedAt }}</p>
          <p class="privacy-lead">{{ copy.privacy.lead }}</p>
        </header>

        <div class="privacy-sections">
          <section v-for="(sec, idx) in copy.privacy.sections" :key="idx" class="privacy-sec">
            <h2>{{ sec.title }}</h2>
            <p v-for="(para, pIdx) in sec.paragraphs" :key="pIdx">{{ para }}</p>
            <ul v-if="sec.bullets?.length">
              <li v-for="(b, bIdx) in sec.bullets" :key="bIdx">{{ b }}</li>
            </ul>
          </section>
        </div>

        <div class="privacy-cta">
          <RouterLink :to="homePath" class="btn-outline">← {{ copy.editorial.homeLink }}</RouterLink>
          <RouterLink to="/today" class="btn-solid">{{ copy.editorial.ctaOpenWeb }}</RouterLink>
        </div>
      </article>
    </main>

    <footer class="privacy-footer">
      <div class="privacy-container footer-row">
        <span>{{ copy.footer.brandTitle }} {{ copy.footer.motto }}</span>
        <div class="footer-links">
          <RouterLink :to="homePath">{{ copy.editorial.homeLink }}</RouterLink>
          <RouterLink :to="articlesPath">{{ copy.editorial.articlesLink }}</RouterLink>
          <RouterLink to="/today">{{ copy.footer.workspace }}</RouterLink>
        </div>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.privacy-root {
  min-height: 100dvh;
  background: var(--page);
  color: var(--ink);
  background-image: radial-gradient(circle, var(--dot) 0.85px, transparent 1px);
  background-size: 20px 20px;
  display: flex;
  flex-direction: column;
}

.privacy-container {
  width: min(860px, calc(100% - 40px));
  margin-inline: auto;
}

.privacy-topbar {
  position: sticky;
  top: 0;
  z-index: 40;
  backdrop-filter: blur(14px);
  background: color-mix(in srgb, var(--page) 85%, transparent);
  border-bottom: 1px solid var(--line);
}

.privacy-topbar-inner {
  width: min(1120px, calc(100% - 40px));
  height: 62px;
  margin-inline: auto;
  display: flex;
  flex-wrap: nowrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
}

.privacy-brand {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  text-decoration: none;
  color: var(--ink);
  white-space: nowrap;
  flex-shrink: 0;
}

.privacy-brand strong {
  font: 700 21px/1 var(--font-journal);
}

.privacy-brand span {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-size: 11.5px;
  font-weight: 600;
}

.privacy-nav {
  display: flex;
  align-items: center;
  gap: 18px;
  white-space: nowrap;
}

.privacy-nav a {
  text-decoration: none;
  color: var(--muted);
  font-size: 13.5px;
  font-weight: 500;
  white-space: nowrap;
}

.privacy-nav a:hover {
  color: var(--accent);
}

.privacy-actions {
  display: flex;
  align-items: center;
  gap: 8px;
  flex-wrap: nowrap;
  flex-shrink: 0;
}

.theme-chip {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  padding: 5px 11px;
  border-radius: 999px;
  font-size: 12px;
  white-space: nowrap;
  cursor: pointer;
}

.enter-app-btn {
  padding: 6px 14px;
  border-radius: 999px;
  background: var(--accent);
  color: var(--on-accent, #fff);
  font-size: 12.5px;
  font-weight: 600;
  text-decoration: none;
  white-space: nowrap;
}

@media (max-width: 780px) {
  .privacy-nav {
    display: none;
  }
}

.privacy-paper {
  margin: 42px 0 56px;
  padding: clamp(26px, 4vw, 44px);
  border-radius: 20px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: 0 12px 34px rgba(24, 30, 26, 0.05);
}

.privacy-kicker {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.14em;
  color: var(--accent);
}

.privacy-header h1 {
  margin: 10px 0 8px;
  font: 700 clamp(26px, 3.2vw, 36px) / 1.3 var(--font-journal);
}

.privacy-updated {
  margin: 0 0 14px;
  font-size: 12.5px;
  color: var(--muted);
}

.privacy-lead {
  margin: 0 0 26px;
  padding-bottom: 22px;
  border-bottom: 1px dashed var(--line);
  font-size: 15px;
  line-height: 1.8;
  color: var(--ink);
}

.privacy-sections {
  display: grid;
  gap: 24px;
}

.privacy-sec h2 {
  margin: 0 0 8px;
  font-size: 17px;
  font-weight: 650;
  color: var(--ink);
}

.privacy-sec p {
  margin: 0;
  font-size: 14.5px;
  line-height: 1.85;
  color: var(--muted);
}

.privacy-cta {
  margin-top: 32px;
  padding-top: 22px;
  border-top: 1px dashed var(--line);
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 12px;
}

.btn-solid,
.btn-outline {
  padding: 9px 18px;
  border-radius: 999px;
  font-size: 13.5px;
  font-weight: 600;
  text-decoration: none;
}

.btn-solid {
  background: var(--accent);
  color: var(--on-accent, #fff);
}

.btn-outline {
  border: 1px solid var(--line);
  color: var(--ink);
  background: var(--page);
}

.privacy-footer {
  margin-top: auto;
  border-top: 1px solid var(--line);
  padding: 22px 0;
  font-size: 12.5px;
  color: var(--muted);
}

.footer-row {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 12px;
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

@media (max-width: 720px) {
  .privacy-nav {
    display: none;
  }
}
</style>
