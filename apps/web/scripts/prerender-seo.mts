import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { SITE_ORIGIN } from '../src/content/articles.ts';
import {
  getArticlesForLocale,
  hasArticleInLocale,
} from '../src/content/articles-i18n.ts';
import type { LocalizedSeoArticle } from '../src/content/articles-i18n.ts';
import {
  LOCALE_LIST,
  LOCALE_MAP,
  publicPathFor,
} from '../src/i18n/core.ts';
import type { AppLocale } from '../src/i18n/core.ts';
import { MARKETING_COPY } from '../src/i18n/marketing.ts';

const __dirname = dirname(fileURLToPath(import.meta.url));
const distDir = resolve(__dirname, '../dist');
const baseHtml = readFileSync(join(distDir, 'index.html'), 'utf8');

// Find built coast-day asset for Open Graph social preview card
const assetsDir = join(distDir, 'assets');
const builtAssets = readdirSync(assetsDir);
const ogAsset = builtAssets.find((f) => f.startsWith('coast-day-') && f.endsWith('.webp'));
const ogImageUrl = ogAsset ? `${SITE_ORIGIN}/assets/${ogAsset}` : `${SITE_ORIGIN}/favicon.ico`;

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function buildHreflangTags(alternates: Partial<Record<AppLocale, string>>): string {
  const tags: string[] = [];
  for (const loc of LOCALE_LIST) {
    const rel = alternates[loc.code];
    if (!rel) continue;
    tags.push(
      `    <link rel="alternate" hreflang="${loc.hreflang}" href="${escapeHtml(`${SITE_ORIGIN}${rel}`)}" />`,
    );
  }
  const xDef = alternates.en || alternates['zh-CN'];
  if (xDef) {
    tags.push(
      `    <link rel="alternate" hreflang="x-default" href="${escapeHtml(`${SITE_ORIGIN}${xDef}`)}" />`,
    );
  }
  return tags.join('\n');
}

function buildHtmlDocument(opts: {
  locale: AppLocale;
  title: string;
  description: string;
  keywords: string[];
  canonicalPath: string;
  alternates: Partial<Record<AppLocale, string>>;
  ogType: 'website' | 'article';
  jsonLd: unknown;
  appInnerHtml: string;
}): string {
  const locInfo = LOCALE_MAP[opts.locale];
  const canonicalUrl = `${SITE_ORIGIN}${opts.canonicalPath}`;
  let html = baseHtml;

  html = html.replace(/<html\s+lang="[^"]*"\s*>/, `<html lang="${locInfo.htmlLang}">`);
  html = html.replace(/<title>[\s\S]*?<\/title>/, `<title>${escapeHtml(opts.title)}</title>`);
  html = html.replace(
    /<meta\s+name="description"[\s\S]*?\/>/,
    `<meta name="description" content="${escapeHtml(opts.description)}" />`,
  );
  html = html.replace(
    /<meta\s+name="keywords"[\s\S]*?\/>/,
    `<meta name="keywords" content="${escapeHtml(opts.keywords.join(','))}" />`,
  );
  html = html.replace(
    /<link\s+rel="canonical"[\s\S]*?\/>/,
    `<link rel="canonical" href="${escapeHtml(canonicalUrl)}" />`,
  );
  html = html.replace(
    /<meta\s+property="og:locale"[\s\S]*?\/>/,
    `<meta property="og:locale" content="${locInfo.ogLocale}" />`,
  );
  html = html.replace(
    /<meta\s+property="og:type"[\s\S]*?\/>/,
    `<meta property="og:type" content="${opts.ogType}" />`,
  );
  html = html.replace(
    /<meta\s+property="og:title"[\s\S]*?\/>/,
    `<meta property="og:title" content="${escapeHtml(opts.title)}" />`,
  );
  html = html.replace(
    /<meta\s+property="og:description"[\s\S]*?\/>/,
    `<meta property="og:description" content="${escapeHtml(opts.description)}" />`,
  );
  html = html.replace(
    /<meta\s+property="og:url"[\s\S]*?\/>/,
    `<meta property="og:url" content="${escapeHtml(canonicalUrl)}" />`,
  );
  html = html.replace(
    /<meta\s+name="twitter:title"[\s\S]*?\/>/,
    `<meta name="twitter:title" content="${escapeHtml(opts.title)}" />`,
  );
  html = html.replace(
    /<meta\s+name="twitter:description"[\s\S]*?\/>/,
    `<meta name="twitter:description" content="${escapeHtml(opts.description)}" />`,
  );

  const hreflangHtml = buildHreflangTags(opts.alternates);
  const extraHeadLines = [
    hreflangHtml,
    !html.includes('property="og:image"')
      ? `    <meta property="og:image" content="${escapeHtml(ogImageUrl)}" />\n    <meta name="twitter:image" content="${escapeHtml(ogImageUrl)}" />`
      : '',
  ]
    .filter(Boolean)
    .join('\n');

  if (extraHeadLines) {
    html = html.replace('</head>', `${extraHeadLines}\n  </head>`);
  }

  html = html.replace(
    /<script id="seo-jsonld" type="application\/ld\+json">[\s\S]*?<\/script>/,
    `<script id="seo-jsonld" type="application/ld+json">${JSON.stringify(opts.jsonLd)}</script>`,
  );

  html = html.replace(
    /<div id="app">[\s\S]*?<\/div>/,
    `<div id="app">${opts.appInnerHtml}</div>`,
  );

  return html;
}

function writeRouteHtml(publicPath: string, html: string) {
  const clean = publicPath.replace(/^\/+|\/+$/g, '');
  if (!clean) {
    writeFileSync(join(distDir, 'index.html'), html, 'utf8');
    return;
  }
  const dotHtmlPath = join(distDir, `${clean}.html`);
  mkdirSync(dirname(dotHtmlPath), { recursive: true });
  writeFileSync(dotHtmlPath, html, 'utf8');

  const dirIndexPath = join(distDir, clean, 'index.html');
  mkdirSync(dirname(dirIndexPath), { recursive: true });
  writeFileSync(dirIndexPath, html, 'utf8');
}

function allLocalePaths(baseSubpath: string): Record<AppLocale, string> {
  return {
    'zh-CN': publicPathFor('zh-CN', baseSubpath),
    en: publicPathFor('en', baseSubpath),
    ja: publicPathFor('ja', baseSubpath),
    ko: publicPathFor('ko', baseSubpath),
  };
}

function renderLangNavHtml(baseSubpath: string): string {
  return LOCALE_LIST.map(
    (l) => `<a href="${publicPathFor(l.code, baseSubpath)}" hreflang="${l.hreflang}">${escapeHtml(l.nativeName)}</a>`,
  ).join(' · ');
}

interface SitemapEntry {
  loc: string;
  lastmod: string;
  changefreq: 'weekly' | 'monthly';
  priority: string;
  alternates: Partial<Record<AppLocale, string>>;
}

const sitemapUrls: SitemapEntry[] = [];
let totalArticlesRendered = 0;

const homeAlternates = allLocalePaths('/');
const articlesAlternates = allLocalePaths('/articles');
const privacyAlternates = allLocalePaths('/privacy');

for (const locDesc of LOCALE_LIST) {
  const locale = locDesc.code;
  const copy = MARKETING_COPY[locale];
  const articles = getArticlesForLocale(locale);
  const homePath = publicPathFor(locale, '/');
  const articlesPath = publicPathFor(locale, '/articles');
  const privacyPath = publicPathFor(locale, '/privacy');

  const articleListItems = articles
    .map(
      (a) =>
        `<li><a href="${publicPathFor(locale, `/articles/${a.slug}`)}">${escapeHtml(a.title)}</a> — ${escapeHtml(a.summary)}</li>`,
    )
    .join('');

  // 1. Pre-render Home page (/, /en, /ja, /ko)
  const featureItems = copy.features.cards
    .map((c) => {
      const desc =
        'desc' in c
          ? c.desc
          : `${c.descPrefix}${c.codeSample}${c.descSuffix}`;
      return `<li><strong>${escapeHtml(c.title)}</strong>: ${escapeHtml(desc)}</li>`;
    })
    .join('');

  const homeHtml = buildHtmlDocument({
    locale,
    title: copy.seo.home.title,
    description: copy.seo.home.description,
    keywords: copy.seo.home.keywords,
    canonicalPath: homePath,
    alternates: homeAlternates,
    ogType: 'website',
    jsonLd: {
      '@context': 'https://schema.org',
      '@graph': [
        {
          '@type': 'WebSite',
          name: `${copy.brandName} EchoTodo`,
          inLanguage: locDesc.htmlLang,
          url: `${SITE_ORIGIN}${homePath}`,
        },
        {
          '@type': 'SoftwareApplication',
          name: `${copy.brandName} EchoTodo`,
          alternateName: 'EchoTodo',
          inLanguage: locDesc.htmlLang,
          applicationCategory: 'ProductivityApplication',
          operatingSystem: 'Windows 10, Windows 11, Web',
          url: `${SITE_ORIGIN}${homePath}`,
          description: copy.seo.home.description,
          offers: { '@type': 'Offer', price: '0', priceCurrency: locale === 'zh-CN' ? 'CNY' : 'USD' },
        },
      ],
    },
    appInnerHtml: `<main style="max-width:960px;margin:0 auto;padding:40px 20px;line-height:1.75">
      <nav aria-label="Languages">${renderLangNavHtml('/')}</nav>
      <h1>${escapeHtml(copy.brandName)} — ${escapeHtml(copy.hero.titleMain)}</h1>
      <p>${escapeHtml(copy.hero.desc)}</p>
      <h2>${escapeHtml(copy.features.heading)}</h2>
      <ul>${featureItems}</ul>
      <h2>${escapeHtml(copy.articlesPreview.heading)}</h2>
      <ul>${articleListItems}</ul>
      <p>
        <a href="/today">${escapeHtml(copy.nav.openWebApp)}</a> ·
        <a href="${articlesPath}">${escapeHtml(copy.nav.journal)}</a> ·
        <a href="${privacyPath}">${escapeHtml(copy.nav.privacy)}</a>
      </p>
    </main>`,
  });
  writeRouteHtml(homePath, homeHtml);

  sitemapUrls.push({
    loc: `${SITE_ORIGIN}${homePath}`,
    lastmod: '2026-12-29',
    changefreq: 'weekly',
    priority: locale === 'zh-CN' || locale === 'en' ? '1.0' : '0.95',
    alternates: homeAlternates,
  });

  // 2. Pre-render Privacy page (/privacy, /en/privacy, /ja/privacy, /ko/privacy)
  const privacySectionsHtml = copy.privacy.sections
    .map(
      (s) =>
        `<section><h2>${escapeHtml(s.title)}</h2>${s.paragraphs.map((p) => `<p>${escapeHtml(p)}</p>`).join('')}</section>`,
    )
    .join('');

  const privacyHtml = buildHtmlDocument({
    locale,
    title: copy.seo.privacy.title,
    description: copy.seo.privacy.description,
    keywords: copy.seo.privacy.keywords,
    canonicalPath: privacyPath,
    alternates: privacyAlternates,
    ogType: 'website',
    jsonLd: {
      '@context': 'https://schema.org',
      '@type': 'WebPage',
      name: copy.privacy.heading,
      inLanguage: locDesc.htmlLang,
      url: `${SITE_ORIGIN}${privacyPath}`,
      description: copy.seo.privacy.description,
    },
    appInnerHtml: `<main style="max-width:860px;margin:0 auto;padding:40px 20px;line-height:1.8">
      <nav><a href="${homePath}">${escapeHtml(copy.editorial.homeLink)}</a> / ${escapeHtml(copy.nav.privacy)} · ${renderLangNavHtml('/privacy')}</nav>
      <h1>${escapeHtml(copy.privacy.heading)}</h1>
      <p>${escapeHtml(copy.privacy.updatedAt)}</p>
      <p>${escapeHtml(copy.privacy.lead)}</p>
      ${privacySectionsHtml}
    </main>`,
  });
  writeRouteHtml(privacyPath, privacyHtml);

  sitemapUrls.push({
    loc: `${SITE_ORIGIN}${privacyPath}`,
    lastmod: '2026-12-29',
    changefreq: 'monthly',
    priority: '0.6',
    alternates: privacyAlternates,
  });

  // 3. Pre-render Editorial Hub (/articles, /en/articles, /ja/articles, /ko/articles)
  const articlesIndexHtml = buildHtmlDocument({
    locale,
    title: copy.seo.articles.title,
    description: copy.seo.articles.description,
    keywords: copy.seo.articles.keywords,
    canonicalPath: articlesPath,
    alternates: articlesAlternates,
    ogType: 'website',
    jsonLd: {
      '@context': 'https://schema.org',
      '@type': 'CollectionPage',
      name: copy.editorial.heading,
      inLanguage: locDesc.htmlLang,
      url: `${SITE_ORIGIN}${articlesPath}`,
      description: copy.editorial.lead,
    },
    appInnerHtml: `<main style="max-width:960px;margin:0 auto;padding:40px 20px;line-height:1.75">
      <nav><a href="${homePath}">${escapeHtml(copy.editorial.homeLink)}</a> / ${escapeHtml(copy.editorial.articlesLink)} · ${renderLangNavHtml('/articles')}</nav>
      <h1>${escapeHtml(copy.editorial.heading)}</h1>
      <p>${escapeHtml(copy.editorial.lead)}</p>
      <ul>${articleListItems}</ul>
    </main>`,
  });
  writeRouteHtml(articlesPath, articlesIndexHtml);

  sitemapUrls.push({
    loc: `${SITE_ORIGIN}${articlesPath}`,
    lastmod: '2026-12-29',
    changefreq: 'weekly',
    priority: '0.9',
    alternates: articlesAlternates,
  });

  // 4. Pre-render each Article Detail page in this locale
  function renderArticleBodyHtml(article: LocalizedSeoArticle): string {
    const takeaways = article.takeaways.map((t) => `<li>${escapeHtml(t)}</li>`).join('');
    const sections = article.sections
      .map((sec) => {
        const paras = sec.paragraphs.map((p) => `<p>${escapeHtml(p)}</p>`).join('');
        const bullets = sec.bullets?.length
          ? `<ul>${sec.bullets.map((b) => `<li>${escapeHtml(b)}</li>`).join('')}</ul>`
          : '';
        const quote = sec.quote ? `<blockquote>${escapeHtml(sec.quote)}</blockquote>` : '';
        return `<section id="${escapeHtml(sec.id)}"><h2>${escapeHtml(sec.heading)}</h2>${paras}${bullets}${quote}</section>`;
      })
      .join('');
    const related = articles
      .filter((a) => a.slug !== article.slug)
      .map((a) => `<li><a href="${publicPathFor(locale, `/articles/${a.slug}`)}">${escapeHtml(a.title)}</a></li>`)
      .join('');

    return `<main style="max-width:860px;margin:0 auto;padding:40px 20px;line-height:1.8">
      <nav><a href="${homePath}">${escapeHtml(copy.editorial.homeLink)}</a> / <a href="${articlesPath}">${escapeHtml(copy.editorial.articlesLink)}</a> / ${escapeHtml(article.category)}</nav>
      <article>
        <header>
          <p>${escapeHtml(article.category)} · ${escapeHtml(copy.editorial.publishedOn(article.publishedAt))} · ${escapeHtml(copy.editorial.readingTime(article.readingMinutes))}</p>
          <h1>${escapeHtml(article.title)}</h1>
          <p>${escapeHtml(article.summary)}</p>
        </header>
        <section><h2>${escapeHtml(copy.editorial.takeawaysTitle)}</h2><ul>${takeaways}</ul></section>
        ${sections}
      </article>
      <aside>
        <h2>${escapeHtml(copy.editorial.relatedHeading)}</h2>
        <ul>${related}</ul>
        <p><a href="${homePath}">${escapeHtml(copy.editorial.ctaDlWin)}</a> · <a href="/today">${escapeHtml(copy.editorial.ctaOpenWeb)}</a></p>
      </aside>
    </main>`;
  }

  for (const article of articles) {
    const artPath = publicPathFor(locale, `/articles/${article.slug}`);
    const artAlternates: Partial<Record<AppLocale, string>> = {};
    for (const candidate of LOCALE_LIST) {
      if (hasArticleInLocale(candidate.code, article.slug)) {
        artAlternates[candidate.code] = publicPathFor(candidate.code, `/articles/${article.slug}`);
      }
    }

    const articleHtml = buildHtmlDocument({
      locale,
      title: article.seoTitle,
      description: article.summary,
      keywords: article.keywords,
      canonicalPath: artPath,
      alternates: artAlternates,
      ogType: 'article',
      jsonLd: {
        '@context': 'https://schema.org',
        '@graph': [
          {
            '@type': 'BreadcrumbList',
            itemListElement: [
              { '@type': 'ListItem', position: 1, name: `${copy.brandName} EchoTodo`, item: `${SITE_ORIGIN}${homePath}` },
              { '@type': 'ListItem', position: 2, name: copy.editorial.heading, item: `${SITE_ORIGIN}${articlesPath}` },
              {
                '@type': 'ListItem',
                position: 3,
                name: article.title,
                item: `${SITE_ORIGIN}${artPath}`,
              },
            ],
          },
          {
            '@type': 'Article',
            headline: article.title,
            description: article.summary,
            inLanguage: locDesc.htmlLang,
            datePublished: article.publishedAt,
            dateModified: article.updatedAt,
            author: { '@type': 'Organization', name: 'EchoTodo' },
            publisher: { '@type': 'Organization', name: 'EchoTodo', url: `${SITE_ORIGIN}${homePath}` },
            mainEntityOfPage: `${SITE_ORIGIN}${artPath}`,
            image: ogImageUrl,
            keywords: article.keywords.join(', '),
          },
        ],
      },
      appInnerHtml: renderArticleBodyHtml(article),
    });

    writeRouteHtml(artPath, articleHtml);
    totalArticlesRendered++;

    sitemapUrls.push({
      loc: `${SITE_ORIGIN}${artPath}`,
      lastmod: article.updatedAt,
      changefreq: 'monthly',
      priority: '0.8',
      alternates: artAlternates,
    });
  }
}

// 5. Generate multilingual dist/sitemap.xml with xhtml:link hreflang annotations
const sitemapXml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"
        xmlns:xhtml="http://www.w3.org/1999/xhtml">
${sitemapUrls
  .map((u) => {
    const xhtmlLinks: string[] = [];
    for (const l of LOCALE_LIST) {
      const rel = u.alternates[l.code];
      if (!rel) continue;
      xhtmlLinks.push(
        `    <xhtml:link rel="alternate" hreflang="${l.hreflang}" href="${escapeHtml(`${SITE_ORIGIN}${rel}`)}" />`,
      );
    }
    const xDef = u.alternates.en || u.alternates['zh-CN'];
    if (xDef) {
      xhtmlLinks.push(
        `    <xhtml:link rel="alternate" hreflang="x-default" href="${escapeHtml(`${SITE_ORIGIN}${xDef}`)}" />`,
      );
    }
    return `  <url>
    <loc>${escapeHtml(u.loc)}</loc>
    <lastmod>${u.lastmod}</lastmod>
    <changefreq>${u.changefreq}</changefreq>
    <priority>${u.priority}</priority>
${xhtmlLinks.join('\n')}
  </url>`;
  })
  .join('\n')}
</urlset>
`;

writeFileSync(join(distDir, 'sitemap.xml'), sitemapXml, 'utf8');
console.log(
  `[prerender-seo] Pre-rendered 4 locale homepages, 4 privacy pages, 4 editorial hubs, ${totalArticlesRendered} localized article pages, and multilingual sitemap.xml (${sitemapUrls.length} URLs)`,
);
