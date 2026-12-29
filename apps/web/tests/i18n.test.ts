import assert from 'node:assert/strict';
import test from 'node:test';
import {
  detectNavigatorLocale,
  isSearchCrawler,
  normalizeLocale,
  parseMultilingualQuickInput,
  publicLocaleFromPath,
  publicPathFor,
  resolveRootAutoLocaleRedirect,
  shouldShowChineseLunar,
  SUPPORTED_LOCALES,
} from '../src/i18n/core.ts';
import { MARKETING_COPY } from '../src/i18n/marketing.ts';
import { getArticlesForLocale, hasArticleInLocale } from '../src/content/articles-i18n.ts';
import { shiftDay } from '../src/domain/planner.ts';

test('normalizes browser language tags across zh-CN, en, ja, ko and overseas fallbacks', () => {
  assert.equal(normalizeLocale('zh-CN'), 'zh-CN');
  assert.equal(normalizeLocale('zh-TW'), 'zh-CN');
  assert.equal(normalizeLocale('en-US'), 'en');
  assert.equal(normalizeLocale('en-GB'), 'en');
  assert.equal(normalizeLocale('ja-JP'), 'ja');
  assert.equal(normalizeLocale('ko-KR'), 'ko');
  assert.equal(normalizeLocale('de-DE'), 'en');
  assert.equal(detectNavigatorLocale(['fr-FR', 'ja-JP']), 'ja');
  assert.equal(detectNavigatorLocale(['es-ES']), 'en');
});

test('maps public SEO paths across 4 locales cleanly', () => {
  assert.equal(publicLocaleFromPath('/'), 'zh-CN');
  assert.equal(publicLocaleFromPath('/articles'), 'zh-CN');
  assert.equal(publicLocaleFromPath('/privacy'), 'zh-CN');
  assert.equal(publicLocaleFromPath('/en'), 'en');
  assert.equal(publicLocaleFromPath('/ja/articles'), 'ja');
  assert.equal(publicLocaleFromPath('/ko/privacy'), 'ko');
  assert.equal(publicLocaleFromPath('/today'), null);

  assert.equal(publicPathFor('zh-CN', '/'), '/');
  assert.equal(publicPathFor('en', '/'), '/en');
  assert.equal(publicPathFor('ja', '/articles'), '/ja/articles');
  assert.equal(publicPathFor('ko', '/en/privacy'), '/ko/privacy');
});

test('defaults Chinese lunar visibility only for zh-CN unless explicitly overridden', () => {
  assert.equal(shouldShowChineseLunar('zh-CN', null), true);
  assert.equal(shouldShowChineseLunar('en', null), false);
  assert.equal(shouldShowChineseLunar('ja', null), false);
  assert.equal(shouldShowChineseLunar('ko', null), false);
  assert.equal(shouldShowChineseLunar('en', true), true);
  assert.equal(shouldShowChineseLunar('zh-CN', false), false);
});

test('parses quick-capture date & priority shorthand across Chinese, English, Japanese, and Korean', () => {
  const today = '2026-12-29';

  const zh = parseMultilingualQuickInput('明天 准备周会材料 !', today, shiftDay);
  assert.equal(zh.cleanTitle, '准备周会材料');
  assert.equal(zh.detectedDay, '2026-12-30');
  assert.equal(zh.detectedImportant, true);

  const en = parseMultilingualQuickInput('tmr Ship release notes !important', today, shiftDay);
  assert.equal(en.cleanTitle, 'Ship release notes');
  assert.equal(en.detectedDay, '2026-12-30');
  assert.equal(en.detectedImportant, true);

  const ja = parseMultilingualQuickInput('明後日 企画書をレビュー ！', today, shiftDay);
  assert.equal(ja.cleanTitle, '企画書をレビュー');
  assert.equal(ja.detectedDay, '2026-12-31');
  assert.equal(ja.detectedImportant, true);

  const ko = parseMultilingualQuickInput('내일 스터디 발표 준비 !중요', today, shiftDay);
  assert.equal(ko.cleanTitle, '스터디 발표 준비');
  assert.equal(ko.detectedDay, '2026-12-30');
  assert.equal(ko.detectedImportant, true);
});

test('provides complete marketing copy and flagship SEO articles for all 4 locales', () => {
  for (const loc of SUPPORTED_LOCALES) {
    const copy = MARKETING_COPY[loc];
    assert.ok(copy.seo.home.title.length > 10);
    assert.ok(copy.privacy.sections.length >= 4);
    const articles = getArticlesForLocale(loc);
    assert.ok(articles.length >= 4);
    assert.equal(hasArticleInLocale(loc, 'windows-floating-sticky-note-todo'), true);
    assert.equal(hasArticleInLocale(loc, 'non-punitive-todo-and-habit-tracker'), true);
  }
});

test('auto-routes human visitors on root / by browser language while never redirecting search crawlers', () => {
  const chromeUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  const googlebotUa =
    'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)';
  const naverYetiUa =
    'Mozilla/5.0 (compatible; Yeti/1.1; +https://naver.me/spd)';

  assert.equal(isSearchCrawler(chromeUa), false);
  assert.equal(isSearchCrawler(googlebotUa), true);
  assert.equal(isSearchCrawler(naverYetiUa), true);

  // Googlebot with en-US browser locale visiting `/` stays on `/` (Chinese SEO preserved!)
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/',
      isInitialNavigation: true,
      userAgent: googlebotUa,
      explicitLocale: null,
      browserLocale: 'en',
    }),
    null,
  );

  // Human visitors on first visit to `/` automatically route to `/en`, `/ja`, `/ko`, or stay on `/` for `zh-CN`
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/',
      isInitialNavigation: true,
      userAgent: chromeUa,
      explicitLocale: null,
      browserLocale: 'ja',
    }),
    '/ja',
  );
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/articles',
      isInitialNavigation: true,
      userAgent: chromeUa,
      explicitLocale: null,
      browserLocale: 'ko',
    }),
    '/ko/articles',
  );
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/',
      isInitialNavigation: true,
      userAgent: chromeUa,
      explicitLocale: null,
      browserLocale: 'en',
    }),
    '/en',
  );
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/',
      isInitialNavigation: true,
      userAgent: chromeUa,
      explicitLocale: null,
      browserLocale: 'zh-CN',
    }),
    null,
  );

  // Explicit manual choice of Chinese (`zh-CN`) by an English browser user keeps `/` without bouncing back to `/en`
  assert.equal(
    resolveRootAutoLocaleRedirect({
      pathname: '/',
      isInitialNavigation: true,
      userAgent: chromeUa,
      explicitLocale: 'zh-CN',
      browserLocale: 'en',
    }),
    null,
  );
});
