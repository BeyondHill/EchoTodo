import { SITE_ORIGIN } from './content/articles.ts';

export interface PageSeoMeta {
  title: string;
  description: string;
  canonicalPath: string;
  keywords?: string[];
  ogType?: 'website' | 'article';
}

export const DEFAULT_HOME_SEO: PageSeoMeta = {
  title: '回响 EchoTodo - 手帐式待办清单、桌面悬浮便签、番茄钟与习惯打卡工具',
  description:
    '回响（EchoTodo），凡有所行，皆有回响。一款不催促、不惩罚的温和手帐待办与项目管理工具，支持 Windows 桌面右上角置顶悬浮便签、四象限日程、手绘番茄钟、习惯打卡与多端云同步。',
  canonicalPath: '/',
  keywords: [
    '回响',
    'EchoTodo',
    '待办清单',
    'Todo软件',
    'Windows桌面悬浮便签',
    '手帐待办',
    '四象限时间管理',
    '番茄钟',
    '习惯打卡',
    '轻量项目管理',
  ],
  ogType: 'website',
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

export function applyPageSeo(meta: PageSeoMeta) {
  if (typeof document === 'undefined') return;
  const fullUrl = `${SITE_ORIGIN}${meta.canonicalPath.startsWith('/') ? meta.canonicalPath : `/${meta.canonicalPath}`}`;
  document.title = meta.title;
  upsertMeta('name', 'description', meta.description);
  if (meta.keywords?.length) {
    upsertMeta('name', 'keywords', meta.keywords.join(','));
  }
  upsertMeta('property', 'og:title', meta.title);
  upsertMeta('property', 'og:description', meta.description);
  upsertMeta('property', 'og:url', fullUrl);
  upsertMeta('property', 'og:type', meta.ogType || 'website');
  upsertMeta('name', 'twitter:title', meta.title);
  upsertMeta('name', 'twitter:description', meta.description);
  upsertCanonical(fullUrl);
}
