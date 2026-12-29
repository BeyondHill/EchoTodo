<script setup lang="ts">
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { publicLocaleFromPath, publicPathFor, stripPublicLocalePrefix } from '../i18n/core.ts';
import type { AppLocale } from '../i18n/core.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { hasArticleInLocale } from '../content/articles-i18n.ts';

defineProps<{
  compact?: boolean;
}>();

const route = useRoute();
const router = useRouter();
const { locale, locales, setLocale } = useLocaleState();

const isPublicPage = computed(() => publicLocaleFromPath(route.path) !== null);

async function chooseLocale(next: AppLocale) {
  setLocale(next, true);
  if (isPublicPage.value) {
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
}
</script>

<template>
  <div class="lang-switcher" :class="{ 'is-compact': compact }" role="group" aria-label="Language / 语言切换">
    <button
      v-for="item in locales"
      :key="item.code"
      type="button"
      class="lang-pill"
      :class="{ active: locale === item.code }"
      :aria-pressed="locale === item.code"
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
