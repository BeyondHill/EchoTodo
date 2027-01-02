<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { publicLocaleFromPath, publicPathFor, stripPublicLocalePrefix } from '../i18n/core.ts';
import type { AppLocale } from '../i18n/core.ts';
import { useLocaleState } from '../i18n/useI18n.ts';
import { pickLocaleText } from '../i18n/workspace.ts';

withDefaults(
  defineProps<{
    compact?: boolean;
    showAuto?: boolean;
    mode?: 'dropdown' | 'pills';
    up?: boolean;
    iconOnly?: boolean;
  }>(),
  {
    compact: false,
    showAuto: false,
    mode: 'dropdown',
    up: false,
    iconOnly: false,
  },
);

const route = useRoute();
const router = useRouter();
const { locale, locales, localeInfo, isAutoLocale, setLocale, setAutoLocale } = useLocaleState();

const open = ref(false);
const rootEl = ref<HTMLElement | null>(null);

const isPublicPage = computed(() => publicLocaleFromPath(route.path) !== null);
const autoLabel = computed(() =>
  pickLocaleText(locale.value, '跟随系统', 'System (Auto)', 'システム連動', '시스템 언어'),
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

function onDocPointerDown(e: MouseEvent) {
  if (!open.value) return;
  if (rootEl.value && !rootEl.value.contains(e.target as Node)) {
    open.value = false;
  }
}

function onDocKeyDown(e: KeyboardEvent) {
  if (open.value && e.key === 'Escape') {
    open.value = false;
  }
}

onMounted(() => {
  document.addEventListener('mousedown', onDocPointerDown);
  document.addEventListener('keydown', onDocKeyDown);
});

onUnmounted(() => {
  document.removeEventListener('mousedown', onDocPointerDown);
  document.removeEventListener('keydown', onDocKeyDown);
});

async function navigatePublicForLocale(next: AppLocale) {
  if (!isPublicPage.value) return;
  const base = stripPublicLocalePrefix(route.path);
  let targetSubpath = base;
  if (base.startsWith('/articles/')) {
    const slug = base.slice('/articles/'.length);
    const { hasArticleInLocale } = await import('../content/articles-i18n.ts');
    targetSubpath = hasArticleInLocale(next, slug) ? `/articles/${slug}` : '/articles';
  }
  const targetPath = publicPathFor(next, targetSubpath);
  if (targetPath !== route.path) {
    await router.push({ path: targetPath, hash: route.hash });
  }
}

async function chooseLocale(next: AppLocale) {
  open.value = false;
  setLocale(next, true);
  await navigatePublicForLocale(next);
}

async function chooseAuto() {
  open.value = false;
  const detected = setAutoLocale();
  await navigatePublicForLocale(detected);
}
</script>

<template>
  <!-- Full inline pills mode (for Settings panel) -->
  <div
    v-if="mode === 'pills'"
    class="lang-switcher"
    :class="{ 'is-compact': compact }"
    role="group"
    aria-label="Language / 语言切换"
  >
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
      :class="{ active: !isAutoLocale && locale === item.code }"
      :aria-pressed="!isAutoLocale && locale === item.code"
      :title="item.nativeName"
      @click="chooseLocale(item.code)"
    >
      {{ item.nativeName }}
    </button>
  </div>

  <!-- Fixed-footprint compact dropdown mode (default for Topbars & Sidebar — never wraps!) -->
  <div ref="rootEl" v-else class="lang-dropdown" :class="{ 'is-compact': compact, 'is-up': up, 'is-icon-only': iconOnly }">
    <button
      type="button"
      class="lang-trigger"
      :class="{ 'plain-icon': iconOnly }"
      :aria-expanded="open"
      aria-haspopup="menu"
      :aria-label="localeInfo.nativeName"
      :title="localeInfo.nativeName"
      @click="open = !open"
    >
      <svg
        v-if="iconOnly"
        viewBox="0 0 24 24"
        width="18"
        height="18"
        fill="none"
        stroke="currentColor"
        stroke-width="1.8"
        stroke-linecap="round"
        stroke-linejoin="round"
        aria-hidden="true"
      >
        <circle cx="12" cy="12" r="9" />
        <path d="M3.6 9h16.8M3.6 15h16.8" />
        <path d="M12 3a14.5 14.5 0 0 1 0 18M12 3a14.5 14.5 0 0 0 0 18" />
      </svg>
      <template v-else>
        <span class="lang-globe" aria-hidden="true">🌐</span>
        <span class="lang-current">{{ localeInfo.shortLabel }}</span>
        <span class="lang-caret" aria-hidden="true">▾</span>
      </template>
    </button>

    <div v-if="open" class="lang-menu" role="menu">
      <button
        type="button"
        role="menuitemradio"
        class="lang-menu-item"
        :class="{ active: isAutoLocale }"
        :aria-checked="isAutoLocale"
        @click="chooseAuto"
      >
        <span>{{ autoLabel }}</span>
        <span v-if="isAutoLocale" class="lang-check" aria-hidden="true">✓</span>
      </button>
      <div class="lang-menu-divider" role="separator"></div>
      <button
        v-for="item in locales"
        :key="item.code"
        type="button"
        role="menuitemradio"
        class="lang-menu-item"
        :class="{ active: !isAutoLocale && locale === item.code }"
        :aria-checked="!isAutoLocale && locale === item.code"
        @click="chooseLocale(item.code)"
      >
        <span>{{ item.nativeName }}</span>
        <span v-if="!isAutoLocale && locale === item.code" class="lang-check" aria-hidden="true">✓</span>
      </button>
    </div>
  </div>
</template>

<style scoped>
.lang-switcher {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px;
  padding: 3px;
  border-radius: 12px;
  border: 1px solid var(--line);
  background: color-mix(in srgb, var(--surface) 88%, var(--page));
}

.lang-pill {
  border: none;
  background: transparent;
  color: var(--muted);
  font-size: 12.5px;
  font-weight: 500;
  padding: 5px 11px;
  border-radius: 9px;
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

.lang-dropdown {
  position: relative;
  display: inline-flex;
  flex: none;
}

.lang-trigger {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  height: 30px;
  padding: 0 10px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  font-size: 12px;
  font-weight: 500;
  white-space: nowrap;
  cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease;
}

.lang-dropdown.is-compact .lang-trigger {
  height: 28px;
  padding: 0 9px;
  font-size: 11.5px;
}

.lang-dropdown.is-icon-only .lang-trigger {
  width: 34px;
  height: 34px;
  padding: 0;
  border: none;
  border-radius: 9px;
  background: transparent;
  color: var(--muted);
  display: inline-grid;
  place-items: center;
}

.lang-dropdown.is-icon-only .lang-trigger:hover {
  background: var(--hover);
  color: var(--accent);
}

.lang-trigger:hover {
  border-color: var(--accent);
  color: var(--ink);
}

.lang-globe {
  font-size: 12px;
  line-height: 1;
}

.lang-caret {
  font-size: 10px;
  opacity: 0.72;
}

.lang-menu {
  position: absolute;
  top: calc(100% + 6px);
  right: 0;
  z-index: 120;
  min-width: 148px;
  padding: 5px;
  border-radius: 12px;
  border: 1px solid var(--line);
  background: var(--surface);
  box-shadow: 0 12px 32px rgba(18, 25, 38, 0.14);
  display: grid;
  gap: 2px;
}

.lang-dropdown.is-up .lang-menu {
  top: auto;
  bottom: calc(100% + 6px);
  right: 0;
}

.lang-menu-divider {
  height: 1px;
  margin: 3px 4px;
  background: var(--line);
}

.lang-menu-item {
  border: none;
  background: transparent;
  color: var(--ink);
  font-size: 12.5px;
  font-weight: 500;
  padding: 6px 10px;
  border-radius: 8px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  white-space: nowrap;
  cursor: pointer;
  text-align: left;
}

.lang-menu-item:hover {
  background: var(--hover, color-mix(in srgb, var(--accent) 8%, transparent));
}

.lang-menu-item.active {
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 650;
}

.lang-check {
  font-size: 12px;
  font-weight: 700;
}
</style>
