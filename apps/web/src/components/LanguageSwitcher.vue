<script setup lang="ts">
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { publicLocaleFromPath, publicPathFor, stripPublicLocalePrefix } from '../i18n/core.ts';
import type { AppLocale } from '../i18n/core.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { pickLocaleText } from '../i18n/workspace.ts';
import { hasArticleInLocale } from '../content/articles-i18n.ts';

defineProps<{
  compact?: boolean;
  showAuto?: boolean;
}>();

const route = useRoute();
const router = useRouter();
const { locale, locales, isAutoLocale, setLocale, setAutoLocale } = useLocaleState();

const isPublicPage = computed(() => publicLocaleFromPath(route.path) !== null);
const autoLabel = computed(() =>
  pickLocaleText(locale.value, '↻ 自动', '↻ Auto', '↻ 自動', '↻ 자동'),
);
const autoTitle = computed(() =>
  pickLocaleText(
    locale.value,
    '自动跟随浏览器/系统语言',
    'Follow browser/system language automatically',
    'ブラウザ・OSの言語に自動で合わせる',
    '브라우저/시스템 언어 자동 따라가기',
  ),
);

async function navigatePublicForLocale(next: AppLocale) {
  if (!isPublicPage.value) return;
  const base = stripPublicLocalePrefix(route.path);
  let targetSubpath = base;
  if (base.startsWith('/articles/')) {
    const slug = base.slice('/articles/'.length);
    targetSubpath = hasArticleInLocale(next, slug) ? `/articles/${slug}` : '/articles';
  }
  const targetPath = publicPathFor(next, targetSubpath);
  if (targetPath !== route.path) {
    await router.push({ path: targetPath, hash: route.hash });
  }
}

async function chooseLocale(next: AppLocale) {
  setLocale(next, true);
  await navigatePublicForLocale(next);
}

async function chooseAuto() {
  const detected = setAutoLocale();
  await navigatePublicForLocale(detected);
}
</script>

<template>
  <div class="lang-switcher" :class="{ 'is-compact': compact }" role="group" aria-label="Language / 语言切换">
    <button
      v-if="showAuto || !isAutoLocale"
      type="button"
      class="lang-pill"
      :class="{ active: isAutoLocale }"
      :aria-pressed="isAutoLocale"
      :title="autoTitle"
      @click="chooseAuto"
    >
      {{ autoLabel }}
    </button>
    <button
      v-for="item in locales"
      :key="item.code"
      type="button"
      class="lang-pill"
      :class="{ active: showAuto ? !isAutoLocale && locale === item.code : locale === item.code }"
      :aria-pressed="showAuto ? !isAutoLocale && locale === item.code : locale === item.code"
      :title="item.nativeName"
      @click="chooseLocale(item.code)"
    >
      {{ item.shortLabel }}
    </button>
  </div>
</template>

<style scoped>
.lang-switcher {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 2px;
  padding: 2px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: color-mix(in srgb, var(--surface) 88%, var(--page));
}

.lang-pill {
  border: none;
  background: transparent;
  color: var(--muted);
  font-size: 11.5px;
  font-weight: 500;
  padding: 3px 8px;
  border-radius: 999px;
  cursor: pointer;
  line-height: 1.35;
  white-space: nowrap;
  transition: background 0.15s ease, color 0.15s ease;
}

.lang-pill:hover {
  color: var(--ink);
}

.lang-pill.active {
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 700;
}

.lang-switcher.is-compact .lang-pill {
  font-size: 11px;
  padding: 2px 6px;
}
</style>
