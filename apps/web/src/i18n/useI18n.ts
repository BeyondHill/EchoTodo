import { computed, ref } from 'vue';
import {
  detectNavigatorLocale,
  isSupportedLocale,
  LOCALE_LIST,
  LOCALE_MAP,
  publicLocaleFromPath,
  shouldShowChineseLunar,
} from './core.ts';
import type { AppLocale } from './core.ts';

const LOCALE_STORAGE_KEY = 'echotodo-locale-v1';
const LUNAR_STORAGE_KEY = 'echotodo-show-lunar-v1';

function readStoredLocale(): AppLocale | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.localStorage.getItem(LOCALE_STORAGE_KEY);
    return isSupportedLocale(raw) ? raw : null;
  } catch {
    return null;
  }
}

function readStoredLunarPref(): boolean | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.localStorage.getItem(LUNAR_STORAGE_KEY);
    if (raw === 'true') return true;
    if (raw === 'false') return false;
    return null;
  } catch {
    return null;
  }
}

function detectInitialLocale(): AppLocale {
  if (typeof window === 'undefined') return 'zh-CN';
  const pathLoc = publicLocaleFromPath(window.location.pathname);
  const stored = readStoredLocale();
  if (pathLoc && pathLoc !== 'zh-CN') {
    return pathLoc;
  }
  if (pathLoc === 'zh-CN') {
    // Public root `/` and `/articles` render deterministic Chinese for SEO crawlers & direct links
    return 'zh-CN';
  }
  if (stored) return stored;
  return detectNavigatorLocale(window.navigator.languages, window.navigator.language);
}

const currentLocale = ref<AppLocale>(detectInitialLocale());
const hasSavedLocale = ref<boolean>(readStoredLocale() !== null);
const explicitLunarPref = ref<boolean | null>(readStoredLunarPref());

export function syncHtmlLangAttribute(locale: AppLocale) {
  if (typeof document === 'undefined') return;
  document.documentElement.setAttribute('lang', LOCALE_MAP[locale].htmlLang);
}

// Initialize <html lang="..."> immediately on module load
syncHtmlLangAttribute(currentLocale.value);

export function setAppLocale(next: AppLocale, persist = true) {
  currentLocale.value = next;
  syncHtmlLangAttribute(next);
  if (persist && typeof window !== 'undefined') {
    hasSavedLocale.value = true;
    try {
      window.localStorage.setItem(LOCALE_STORAGE_KEY, next);
    } catch {
      /* ignore storage errors in private mode */
    }
  }
}

export function syncLocaleWithRoute(pathname: string) {
  const pathLoc = publicLocaleFromPath(pathname);
  if (pathLoc) {
    currentLocale.value = pathLoc;
    syncHtmlLangAttribute(pathLoc);
    // If visitor entered via `/en`, `/ja`, or `/ko` and hasn't explicitly saved a workspace locale yet,
    // remember it so clicking "Open Web App (/today)" keeps their language seamlessly.
    if (pathLoc !== 'zh-CN' && !hasSavedLocale.value) {
      setAppLocale(pathLoc, true);
    }
    return;
  }
  // Workspace route: restore user's saved locale or browser-detected locale
  const stored = readStoredLocale();
  const target =
    stored ??
    (typeof window !== 'undefined'
      ? detectNavigatorLocale(window.navigator.languages, window.navigator.language)
      : 'zh-CN');
  if (currentLocale.value !== target) {
    currentLocale.value = target;
    syncHtmlLangAttribute(target);
  }
}

export function setLunarVisibilityPreference(value: boolean | null) {
  explicitLunarPref.value = value;
  if (typeof window === 'undefined') return;
  try {
    if (value === null) window.localStorage.removeItem(LUNAR_STORAGE_KEY);
    else window.localStorage.setItem(LUNAR_STORAGE_KEY, String(value));
  } catch {
    /* ignore storage issues */
  }
}

export const browserSuggestedLocale = computed<AppLocale | null>(() => {
  if (typeof window === 'undefined' || hasSavedLocale.value) return null;
  const detected = detectNavigatorLocale(window.navigator.languages, window.navigator.language);
  return detected !== currentLocale.value ? detected : null;
});

export const showLunar = computed(() =>
  shouldShowChineseLunar(currentLocale.value, explicitLunarPref.value),
);

export function useLocaleState() {
  return {
    locale: currentLocale,
    locales: LOCALE_LIST,
    localeInfo: computed(() => LOCALE_MAP[currentLocale.value]),
    showLunar,
    explicitLunarPref,
    browserSuggestedLocale,
    setLocale: setAppLocale,
    setLunarPref: setLunarVisibilityPreference,
  };
}
