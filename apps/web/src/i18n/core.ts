export type AppLocale = 'zh-CN' | 'en' | 'ja' | 'ko';

export interface LocaleDescriptor {
  code: AppLocale;
  shortLabel: string;
  nativeName: string;
  htmlLang: string;
  ogLocale: string;
  hreflang: string;
  urlPrefix: '' | '/en' | '/ja' | '/ko';
}

export const LOCALE_LIST: readonly LocaleDescriptor[] = [
  {
    code: 'zh-CN',
    shortLabel: '中文',
    nativeName: '简体中文',
    htmlLang: 'zh-CN',
    ogLocale: 'zh_CN',
    hreflang: 'zh-CN',
    urlPrefix: '',
  },
  {
    code: 'en',
    shortLabel: 'EN',
    nativeName: 'English',
    htmlLang: 'en',
    ogLocale: 'en_US',
    hreflang: 'en',
    urlPrefix: '/en',
  },
  {
    code: 'ja',
    shortLabel: '日本語',
    nativeName: '日本語',
    htmlLang: 'ja',
    ogLocale: 'ja_JP',
    hreflang: 'ja',
    urlPrefix: '/ja',
  },
  {
    code: 'ko',
    shortLabel: '한국어',
    nativeName: '한국어',
    htmlLang: 'ko',
    ogLocale: 'ko_KR',
    hreflang: 'ko',
    urlPrefix: '/ko',
  },
] as const;

export const SUPPORTED_LOCALES: readonly AppLocale[] = ['zh-CN', 'en', 'ja', 'ko'] as const;

export const LOCALE_MAP: Record<AppLocale, LocaleDescriptor> = {
  'zh-CN': LOCALE_LIST[0],
  en: LOCALE_LIST[1],
  ja: LOCALE_LIST[2],
  ko: LOCALE_LIST[3],
};

export function isSupportedLocale(value: unknown): value is AppLocale {
  return value === 'zh-CN' || value === 'en' || value === 'ja' || value === 'ko';
}

/**
 * Normalizes a raw BCP-47 language tag (e.g. "zh-TW", "en-GB", "ja-JP", "ko-KR", "de-DE")
 * into one of EchoTodo's 4 supported locales. Non-CJK overseas tags fall back to English ('en').
 */
export function normalizeLocale(raw?: string | null, fallback: AppLocale = 'en'): AppLocale {
  if (!raw || typeof raw !== 'string') return fallback;
  const tag = raw.trim().toLowerCase();
  if (!tag) return fallback;
  if (tag.startsWith('zh')) return 'zh-CN';
  if (tag.startsWith('ja')) return 'ja';
  if (tag.startsWith('ko')) return 'ko';
  if (tag.startsWith('en')) return 'en';
  return fallback;
}

export function detectNavigatorLocale(languages?: readonly string[] | null, single?: string | null): AppLocale {
  const candidates = languages && languages.length ? languages : single ? [single] : [];
  for (const raw of candidates) {
    const tag = (raw || '').trim().toLowerCase();
    if (tag.startsWith('zh')) return 'zh-CN';
    if (tag.startsWith('ja')) return 'ja';
    if (tag.startsWith('ko')) return 'ko';
    if (tag.startsWith('en')) return 'en';
  }
  return candidates.length ? 'en' : 'zh-CN';
}

const CRAWLER_UA_PATTERN =
  /bot|crawl|spider|slurp|baidu|bingpreview|mediapartners|adsbot|yandex|naver|yeti|daum|duckduck|facebookexternalhit|twitterbot|linkedinbot|applebot|petalbot|bytespider|sogou|360spider|lighthouse|chrome-lighthouse|pagespeed/i;

/**
 * Returns true when the User-Agent belongs to a search engine crawler or link preview bot.
 * Crawlers must never be client-redirected away from canonical URLs like `/`.
 */
export function isSearchCrawler(userAgent?: string | null): boolean {
  if (!userAgent || typeof userAgent !== 'string') return false;
  return CRAWLER_UA_PATTERN.test(userAgent);
}

/**
 * Determines whether an incoming visit to root `/` (or `/articles`, `/privacy` on initial entry)
 * should automatically redirect to a localized path (`/en`, `/ja`, `/ko`).
 * Returns null if no redirect should happen.
 */
export function resolveRootAutoLocaleRedirect(opts: {
  pathname: string;
  isInitialNavigation: boolean;
  userAgent?: string | null;
  explicitLocale?: AppLocale | null;
  browserLocale: AppLocale;
}): string | null {
  if (!opts.isInitialNavigation) return null;
  const clean = opts.pathname.replace(/\/+$/, '') || '/';
  // Only auto-route bare Chinese/default entry paths (`/`, `/articles`, `/privacy`)
  if (clean !== '/' && clean !== '/articles' && clean !== '/privacy') {
    return null;
  }
  if (isSearchCrawler(opts.userAgent)) {
    return null;
  }
  const targetLocale = opts.explicitLocale ?? opts.browserLocale;
  if (targetLocale === 'zh-CN') {
    return null;
  }
  return publicPathFor(targetLocale, clean);
}

/**
 * Extracts explicit locale from public marketing/SEO pathname:
 * - `/en`, `/en/articles`, `/en/privacy` -> 'en'
 * - `/ja`, `/ja/articles`, `/ja/privacy` -> 'ja'
 * - `/ko`, `/ko/articles`, `/ko/privacy` -> 'ko'
 * - `/`, `/welcome`, `/articles`, `/articles/...`, `/privacy` -> 'zh-CN'
 * - Workspace routes (`/today`, `/all`, etc.) -> null
 */
export function publicLocaleFromPath(pathname: string): AppLocale | null {
  const clean = pathname.replace(/\/+$/, '') || '/';
  if (clean === '/en' || clean.startsWith('/en/')) return 'en';
  if (clean === '/ja' || clean.startsWith('/ja/')) return 'ja';
  if (clean === '/ko' || clean.startsWith('/ko/')) return 'ko';
  if (
    clean === '/' ||
    clean === '/welcome' ||
    clean === '/privacy' ||
    clean === '/articles' ||
    clean.startsWith('/articles/')
  ) {
    return 'zh-CN';
  }
  return null;
}

/**
 * Strips `/en`, `/ja`, or `/ko` prefix from a public path so routes can map across locales.
 */
export function stripPublicLocalePrefix(pathname: string): string {
  const clean = pathname.replace(/\/+$/, '') || '/';
  for (const prefix of ['/en', '/ja', '/ko'] as const) {
    if (clean === prefix) return '/';
    if (clean.startsWith(`${prefix}/`)) return clean.slice(prefix.length);
  }
  return clean;
}

/**
 * Builds the public URL path for a given locale and base public subpath (e.g. '/', '/articles', '/privacy').
 */
export function publicPathFor(locale: AppLocale, baseSubpath = '/'): string {
  const normalized = baseSubpath.startsWith('/') ? baseSubpath : `/${baseSubpath}`;
  const stripped = stripPublicLocalePrefix(normalized);
  const prefix = LOCALE_MAP[locale].urlPrefix;
  if (stripped === '/') return prefix || '/';
  return `${prefix}${stripped}`;
}

export function shouldShowChineseLunar(locale: AppLocale, explicitPref?: boolean | null): boolean {
  if (typeof explicitPref === 'boolean') return explicitPref;
  return locale === 'zh-CN';
}

const SHORT_WEEKDAYS: Record<AppLocale, readonly [string, string, string, string, string, string, string]> = {
  'zh-CN': ['一', '二', '三', '四', '五', '六', '日'],
  en: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  ja: ['月', '火', '水', '木', '金', '土', '日'],
  ko: ['월', '화', '수', '목', '금', '토', '일'],
};

export function shortWeekdaysFor(locale: AppLocale): readonly string[] {
  return SHORT_WEEKDAYS[locale];
}

export function formatMonthDay(date: Date, locale: AppLocale): string {
  try {
    return date.toLocaleDateString(LOCALE_MAP[locale].htmlLang, {
      month: locale === 'en' ? 'short' : 'long',
      day: 'numeric',
    });
  } catch {
    return `${date.getMonth() + 1}/${date.getDate()}`;
  }
}

export function formatYearMonth(date: Date, locale: AppLocale): string {
  try {
    return date.toLocaleDateString(LOCALE_MAP[locale].htmlLang, {
      year: 'numeric',
      month: 'long',
    });
  } catch {
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`;
  }
}

export function formatWeekdayLong(date: Date, locale: AppLocale): string {
  try {
    return date.toLocaleDateString(LOCALE_MAP[locale].htmlLang, { weekday: 'long' });
  } catch {
    const idx = (date.getDay() + 6) % 7;
    return SHORT_WEEKDAYS[locale][idx]!;
  }
}

export function formatClockHm(epochMs: number, locale: AppLocale): string {
  try {
    return new Date(epochMs).toLocaleTimeString(LOCALE_MAP[locale].htmlLang, {
      hour: '2-digit',
      minute: '2-digit',
    });
  } catch {
    const d = new Date(epochMs);
    return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  }
}

export interface ParsedQuickShorthand {
  cleanTitle: string;
  detectedDay: string | null;
  detectedDayToken: string | null;
  detectedImportant: boolean;
}

const IMPORTANT_SUFFIXES = [
  '!重要',
  '！重要',
  '!important',
  '！important',
  '!중요',
  '！중요',
  ' !',
  ' ！',
] as const;

const DATE_SHORTHAND_RULES: ReadonlyArray<readonly [string, number]> = [
  // Chinese
  ['今天', 0],
  ['明天', 1],
  ['后天', 2],
  // Japanese
  ['今日', 0],
  ['明日', 1],
  ['あした', 1],
  ['明後日', 2],
  // Korean
  ['오늘', 0],
  ['내일', 1],
  ['모레', 2],
  // English (checked case-insensitively)
  ['day after tomorrow', 2],
  ['tomorrow', 1],
  ['tmrw', 1],
  ['tmr', 1],
  ['today', 0],
];

export function parseMultilingualQuickInput(
  rawInput: string,
  todayIso: string,
  shiftDayFn: (day: string, offset: number) => string,
  options?: {
    ignoreImportant?: boolean;
    ignoreDate?: boolean;
  },
): ParsedQuickShorthand {
  let working = rawInput.trim();
  let detectedDay: string | null = null;
  let detectedDayToken: string | null = null;
  let detectedImportant = false;

  if (!options?.ignoreImportant) {
    const lowerWorking = working.toLowerCase();
    for (const suffix of IMPORTANT_SUFFIXES) {
      if (lowerWorking.endsWith(suffix.toLowerCase())) {
        const rest = working.slice(0, -suffix.length).trim();
        if (rest) {
          working = rest;
          detectedImportant = true;
        }
        break;
      }
    }
  }

  if (!options?.ignoreDate) {
    const lowerWorking = working.toLowerCase();
    for (const [word, offset] of DATE_SHORTHAND_RULES) {
      if (lowerWorking.startsWith(word) && working.length > word.length) {
        const sep = working[word.length];
        if (sep === ' ' || sep === '：' || sep === ':' || sep === '、' || sep === ',' || sep === '，') {
          const rest = working.slice(word.length + 1).trim();
          if (rest) {
            detectedDayToken = working.slice(0, word.length);
            working = rest;
            detectedDay = offset === 0 ? todayIso : shiftDayFn(todayIso, offset);
          }
          break;
        }
      }
    }
  }

  return {
    cleanTitle: working,
    detectedDay,
    detectedDayToken,
    detectedImportant,
  };
}
