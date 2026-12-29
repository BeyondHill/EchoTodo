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
const SESSION_PUBLIC_LOCALE_KEY = 'echotodo-session-locale-v1';
const LUNAR_STORAGE_KEY = 'echotodo-show-lunar-v1';

function readExplicitLocale(): AppLocale | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.localStorage.getItem(LOCALE_STORAGE_KEY);
    if (!raw || raw === 'auto') return null;
    return isSupportedLocale(raw) ? raw : null;
  } catch {
    return null;
  }
}

function readSessionPublicLocale(): AppLocale | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.sessionStorage.getItem(SESSION_PUBLIC_LOCALE_KEY);
    return isSupportedLocale(raw) ? raw : null;
  } catch {
    return null;
  }
}

function writeSessionPublicLocale(loc: AppLocale | null) {
  if (typeof window === 'undefined') return;
  try {
    if (!loc) window.sessionStorage.removeItem(SESSION_PUBLIC_LOCALE_KEY);
    else window.sessionStorage.setItem(SESSION_PUBLIC_LOCALE_KEY, loc);
  } catch {
    /* ignore session storage errors */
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

export function getBrowserDetectedLocale(): AppLocale {
  if (typeof window === 'undefined') return 'zh-CN';
  return detectNavigatorLocale(window.navigator.languages, window.navigator.language);
}

function detectInitialLocale(): AppLocale {
  if (typeof window === 'undefined') return 'zh-CN';
  const pathLoc = publicLocaleFromPath(window.location.pathname);
  if (pathLoc) {
    return pathLoc;
  }
  return readExplicitLocale() ?? readSessionPublicLocale() ?? getBrowserDetectedLocale();
}

const explicitLocale = ref<AppLocale | null>(readExplicitLocale());
const currentLocale = ref<AppLocale>(detectInitialLocale());
const explicitLunarPref = ref<boolean | null>(readStoredLunarPref());

export const isAutoLocale = computed(() => explicitLocale.value === null);

export function syncHtmlLangAttribute(locale: AppLocale) {
  if (typeof document === 'undefined') return;
  document.documentElement.setAttribute('lang', LOCALE_MAP[locale].htmlLang);
}

syncHtmlLangAttribute(currentLocale.value);

export function setAppLocale(next: AppLocale, persistManual = true) {
  currentLocale.value = next;
  syncHtmlLangAttribute(next);
  writeSessionPublicLocale(next);
  if (persistManual && typeof window !== 'undefined') {
    explicitLocale.value = next;
    try {
      window.localStorage.setItem(LOCALE_STORAGE_KEY, next);
    } catch {
      /* ignore storage errors in private mode */
    }
  }
}

export function setAutoLocale(): AppLocale {
  explicitLocale.value = null;
  writeSessionPublicLocale(null);
  if (typeof window !== 'undefined') {
    try {
      window.localStorage.removeItem(LOCALE_STORAGE_KEY);
    } catch {
      /* ignore storage errors */
    }
  }
  const detected = getBrowserDetectedLocale();
  currentLocale.value = detected;
  syncHtmlLangAttribute(detected);
  return detected;
}

export function getExplicitLocale(): AppLocale | null {
  return explicitLocale.value;
}

export function syncLocaleWithRoute(pathname: string) {
  const pathLoc = publicLocaleFromPath(pathname);
  if (pathLoc) {
    currentLocale.value = pathLoc;
    syncHtmlLangAttribute(pathLoc);
    // Remember in sessionStorage (not localStorage!) so clicking "Open Web App (/today)"
    // from `/en`, `/ja`, or `/ko` preserves that language in the tab without locking out Auto mode.
    if (explicitLocale.value === null) {
      writeSessionPublicLocale(pathLoc);
    }
    return;
  }
  const target = explicitLocale.value ?? readSessionPublicLocale() ?? getBrowserDetectedLocale();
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
  if (typeof window === 'undefined' || explicitLocale.value !== null) return null;
  const detected = getBrowserDetectedLocale();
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
    isAutoLocale,
    explicitLocale,
    showLunar,
    explicitLunarPref,
    browserSuggestedLocale,
    setLocale: setAppLocale,
    setAutoLocale,
    setLunarPref: setLunarVisibilityPreference,
  };
}
