import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { SEO_ARTICLES, SITE_ORIGIN } from '../src/content/articles.ts';
import type { SeoArticle } from '../src/content/articles.ts';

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

function buildHtmlDocument(opts: {
  title: string;
  description: string;
  keywords: string[];
  canonicalPath: string;
  ogType: 'website' | 'article';
  jsonLd: unknown;
  appInnerHtml: string;
}): string {
  const canonicalUrl = `${SITE_ORIGIN}${opts.canonicalPath}`;
  let html = baseHtml;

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

  if (!html.includes('property="og:image"')) {
    html = html.replace(
      '</head>',
      `    <meta property="og:image" content="${escapeHtml(ogImageUrl)}" />\n    <meta name="twitter:image" content="${escapeHtml(ogImageUrl)}" />\n  </head>`,
    );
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

function writeBothRouteFiles(routeRelPath: string, html: string) {
  // e.g. routeRelPath = "articles" -> dist/articles.html + dist/articles/index.html
  const dotHtmlPath = join(distDir, `${routeRelPath}.html`);
  mkdirSync(dirname(dotHtmlPath), { recursive: true });
  writeFileSync(dotHtmlPath, html, 'utf8');

  const dirIndexPath = join(distDir, routeRelPath, 'index.html');
  mkdirSync(dirname(dirIndexPath), { recursive: true });
  writeFileSync(dirIndexPath, html, 'utf8');
}

// 1. Enrich root dist/index.html with og:image & internal links to all SEO articles
const homeArticleLinks = SEO_ARTICLES.map(
  (a) => `<li><a href="/articles/${a.slug}">${escapeHtml(a.title)}</a> —— ${escapeHtml(a.summary)}</li>`,
).join('');

const enrichedHomeHtml = buildHtmlDocument({
  title: '回响 EchoTodo - 手帐式待办清单、桌面悬浮便签、番茄钟与习惯打卡工具',
  description:
    '回响（EchoTodo），凡有所行，皆有回响。一款不催促、不惩罚的温和手帐待办与项目管理工具，支持 Windows 桌面右上角置顶悬浮便签、四象限日程、手绘番茄钟、习惯打卡与多端云同步。',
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
  canonicalPath: '/',
  ogType: 'website',
  jsonLd: {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'WebSite',
        name: '回响 EchoTodo',
        url: `${SITE_ORIGIN}/`,
      },
      {
        '@type': 'SoftwareApplication',
        name: '回响 EchoTodo',
        alternateName: 'EchoTodo',
        applicationCategory: 'ProductivityApplication',
        operatingSystem: 'Windows 10, Windows 11, Web',
        url: `${SITE_ORIGIN}/`,
        description:
          '一款不催促、不惩罚的温和手帐式待办清单与轻量项目管理工具，支持 Windows 桌面右上角置顶悬浮便签、四象限拖拽、农历日历、手绘番茄钟、习惯打卡与多端云同步。',
        offers: { '@type': 'Offer', price: '0', priceCurrency: 'CNY' },
      },
    ],
  },
  appInnerHtml: `<main style="max-width:960px;margin:0 auto;padding:40px 20px;line-height:1.75">
    <h1>回响 EchoTodo —— 凡有所行，皆有回响</h1>
    <p>记下事情，逐件完成。一款不催促、不扣分、不监控屏幕的温和手帐式待办清单与轻量项目管理软件，提供 Windows 桌面客户端下载与免安装网页版。</p>
    <h2>核心功能亮点</h2>
    <ul>
      <li><strong>Windows 桌面右上角置顶悬浮便签</strong>：支持三档透明度切换、四边自由拉伸、Alt+Shift+E 全局快捷键秒记与系统托盘常驻。</li>
      <li><strong>多维日程与自然口令快记</strong>：支持今天清单、重要紧急四象限拖拽、带中国农历与传统节日的月历视图，逾期事项一键温和顺延。</li>
      <li><strong>轻量项目管理与小队共创</strong>：同一批任务支持清单、三列看板与阶段路线图切换，6 位邀请码即可组建好友小队共练打卡与协作项目。</li>
      <li><strong>手绘番茄钟与昨日回响复盘</strong>：支持倒计时、正计时与温和娱乐时间预算；睡前一句话复盘在次日清晨化作顶图「昨日回响」。</li>
    </ul>
    <h2>回响手帐效率专栏</h2>
    <ul>${homeArticleLinks}</ul>
    <p><a href="/today">打开免安装网页版</a> · <a href="/articles">查看全部专栏文章</a></p>
  </main>`,
});
writeFileSync(join(distDir, 'index.html'), enrichedHomeHtml, 'utf8');

// 2. Pre-render /articles index page
const articlesIndexHtml = buildHtmlDocument({
  title: '回响手帐专栏 - 待办清单、桌面悬浮便签与温和效率指南 | 回响 EchoTodo',
  description:
    '回响（EchoTodo）手帐效率专栏：分享 Windows 桌面右上角悬浮便签、不惩罚习惯打卡、四象限与看板项目管理、番茄钟专注与睡前复盘方法。',
  keywords: ['待办清单指南', '桌面悬浮便签教程', '手帐式时间管理', '四象限工作法', '番茄工作法复盘'],
  canonicalPath: '/articles',
  ogType: 'website',
  jsonLd: {
    '@context': 'https://schema.org',
    '@type': 'CollectionPage',
    name: '回响手帐专栏',
    url: `${SITE_ORIGIN}/articles`,
    description:
      '探讨不制造焦虑的日常秩序：如何用桌面悬浮便签、四象限日程、手绘番茄钟与睡前一句话复盘，把想做的事一件件稳稳落地。',
  },
  appInnerHtml: `<main style="max-width:960px;margin:0 auto;padding:40px 20px;line-height:1.75">
    <nav><a href="/">回响 EchoTodo 首页</a> / 手帐专栏</nav>
    <h1>回响手帐专栏 · 效率与生活方法论</h1>
    <p>探讨不制造焦虑的日常秩序：如何用桌面悬浮便签、四象限日程、手绘番茄钟与睡前一句话复盘，把想做的事一件件稳稳落地。</p>
    <ul>${homeArticleLinks}</ul>
  </main>`,
});
writeBothRouteFiles('articles', articlesIndexHtml);

// 3. Pre-render each /articles/<slug> detail page
function renderArticleBodyHtml(article: SeoArticle): string {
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
  const related = SEO_ARTICLES.filter((a) => a.slug !== article.slug)
    .map((a) => `<li><a href="/articles/${a.slug}">${escapeHtml(a.title)}</a></li>`)
    .join('');

  return `<main style="max-width:860px;margin:0 auto;padding:40px 20px;line-height:1.8">
    <nav><a href="/">回响首页</a> / <a href="/articles">手帐专栏</a> / ${escapeHtml(article.category)}</nav>
    <article>
      <header>
        <p>${escapeHtml(article.category)} · 发布于 ${article.publishedAt} · 阅读约 ${article.readingMinutes} 分钟</p>
        <h1>${escapeHtml(article.title)}</h1>
        <p>${escapeHtml(article.summary)}</p>
      </header>
      <section><h2>核心要点速览</h2><ul>${takeaways}</ul></section>
      ${sections}
    </article>
    <aside>
      <h2>相关专栏文章</h2>
      <ul>${related}</ul>
      <p><a href="/">下载回响 EchoTodo Windows 桌面客户端</a> · <a href="/today">免安装打开网页版</a></p>
    </aside>
  </main>`;
}

for (const article of SEO_ARTICLES) {
  const articleHtml = buildHtmlDocument({
    title: article.seoTitle,
    description: article.summary,
    keywords: article.keywords,
    canonicalPath: `/articles/${article.slug}`,
    ogType: 'article',
    jsonLd: {
      '@context': 'https://schema.org',
      '@graph': [
        {
          '@type': 'BreadcrumbList',
          itemListElement: [
            { '@type': 'ListItem', position: 1, name: '回响 EchoTodo', item: `${SITE_ORIGIN}/` },
            { '@type': 'ListItem', position: 2, name: '手帐专栏', item: `${SITE_ORIGIN}/articles` },
            {
              '@type': 'ListItem',
              position: 3,
              name: article.title,
              item: `${SITE_ORIGIN}/articles/${article.slug}`,
            },
          ],
        },
        {
          '@type': 'Article',
          headline: article.title,
          description: article.summary,
          datePublished: article.publishedAt,
          dateModified: article.updatedAt,
          author: { '@type': 'Organization', name: '回响 EchoTodo' },
          publisher: { '@type': 'Organization', name: '回响 EchoTodo', url: `${SITE_ORIGIN}/` },
          mainEntityOfPage: `${SITE_ORIGIN}/articles/${article.slug}`,
          image: ogImageUrl,
          keywords: article.keywords.join(', '),
        },
      ],
    },
    appInnerHtml: renderArticleBodyHtml(article),
  });

  writeBothRouteFiles(`articles/${article.slug}`, articleHtml);
}

// 4. Generate dist/sitemap.xml
const latestDate = SEO_ARTICLES.reduce(
  (max, a) => (a.updatedAt > max ? a.updatedAt : max),
  '2026-12-29',
);

const sitemapUrls = [
  { loc: `${SITE_ORIGIN}/`, lastmod: latestDate, changefreq: 'weekly', priority: '1.0' },
  { loc: `${SITE_ORIGIN}/articles`, lastmod: latestDate, changefreq: 'weekly', priority: '0.9' },
  ...SEO_ARTICLES.map((a) => ({
    loc: `${SITE_ORIGIN}/articles/${a.slug}`,
    lastmod: a.updatedAt,
    changefreq: 'monthly',
    priority: '0.8',
  })),
];

const sitemapXml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${sitemapUrls
  .map(
    (u) => `  <url>
    <loc>${u.loc}</loc>
    <lastmod>${u.lastmod}</lastmod>
    <changefreq>${u.changefreq}</changefreq>
    <priority>${u.priority}</priority>
  </url>`,
  )
  .join('\n')}
</urlset>
`;

writeFileSync(join(distDir, 'sitemap.xml'), sitemapXml, 'utf8');
console.log(
  `[prerender-seo] Pre-rendered /, /articles, ${SEO_ARTICLES.length} article pages, and sitemap.xml`,
);
