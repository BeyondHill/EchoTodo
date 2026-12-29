import { SITE_ORIGIN } from './content/articles.ts';
import { LOCALE_LIST, LOCALE_MAP } from './i18n/core.ts';
import type { AppLocale } from './i18n/core.ts';
import { MARKETING_COPY } from './i18n/marketing.ts';

export interface PageSeoMeta {
  title: string;
  description: string;
  canonicalPath: string;
  keywords?: string[];
  ogType?: 'website' | 'article';
  locale?: AppLocale;
  alternates?: Partial<Record<AppLocale, string>>;
}

export const DEFAULT_HOME_SEO: PageSeoMeta = {
  ...MARKETING_COPY['zh-CN'].seo.home,
  canonicalPath: '/',
  ogType: 'website',
  locale: 'zh-CN',
};

function upsertMeta(attrName: 'name' | 'property', attrValue: string, content: string) {
  if (typeof document === 'undefined') return;
  let el = document.head.querySelector<HTMLMetaElement>(`meta[${attrName}="${attrValue}"]`);
  if (!el) {
    el = document.createElement('meta');
    el.setAttribute(attrName, attrValue);
    document.head.appendChild(el);
  }
  el.setAttribute('content', content);
}

function upsertCanonical(url: string) {
  if (typeof document === 'undefined') return;
  let link = document.head.querySelector<HTMLLinkElement>('link[rel="canonical"]');
  if (!link) {
    link = document.createElement('link');
    link.setAttribute('rel', 'canonical');
    document.head.appendChild(link);
  }
  link.setAttribute('href', url);
}

function syncHreflangLinks(alternates?: Partial<Record<AppLocale, string>>) {
  if (typeof document === 'undefined') return;
  document.head.querySelectorAll('link[rel="alternate"][hreflang]').forEach((n) => n.remove());
  if (!alternates) return;
  for (const loc of LOCALE_LIST) {
    const relPath = alternates[loc.code];
    if (!relPath) continue;
    const link = document.createElement('link');
    link.setAttribute('rel', 'alternate');
    link.setAttribute('hreflang', loc.hreflang);
    link.setAttribute('href', `${SITE_ORIGIN}${relPath.startsWith('/') ? relPath : `/${relPath}`}`);
    document.head.appendChild(link);
  }
  const xDefault = alternates.en || alternates['zh-CN'];
  if (xDefault) {
    const defLink = document.createElement('link');
    defLink.setAttribute('rel', 'alternate');
    defLink.setAttribute('hreflang', 'x-default');
    defLink.setAttribute('href', `${SITE_ORIGIN}${xDefault.startsWith('/') ? xDefault : `/${xDefault}`}`);
    document.head.appendChild(defLink);
  }
}

export function applyPageSeo(meta: PageSeoMeta) {
  if (typeof document === 'undefined') return;
  const fullUrl = `${SITE_ORIGIN}${meta.canonicalPath.startsWith('/') ? meta.canonicalPath : `/${meta.canonicalPath}`}`;
  const loc = meta.locale ?? 'zh-CN';
  document.title = meta.title;
  document.documentElement.setAttribute('lang', LOCALE_MAP[loc].htmlLang);
  upsertMeta('name', 'description', meta.description);
  if (meta.keywords?.length) {
    upsertMeta('name', 'keywords', meta.keywords.join(','));
  }
  upsertMeta('property', 'og:locale', LOCALE_MAP[loc].ogLocale);
  upsertMeta('property', 'og:title', meta.title);
  upsertMeta('property', 'og:description', meta.description);
  upsertMeta('property', 'og:url', fullUrl);
  upsertMeta('property', 'og:type', meta.ogType || 'website');
  upsertMeta('name', 'twitter:title', meta.title);
  upsertMeta('name', 'twitter:description', meta.description);
  upsertCanonical(fullUrl);
  syncHreflangLinks(meta.alternates);
}
