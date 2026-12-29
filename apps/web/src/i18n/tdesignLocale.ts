import zhCN from 'tdesign-vue-next/es/locale/zh_CN';
import enUS from 'tdesign-vue-next/es/locale/en_US';
import jaJP from 'tdesign-vue-next/es/locale/ja_JP';
import koKR from 'tdesign-vue-next/es/locale/ko_KR';
import type { GlobalConfigProvider } from 'tdesign-vue-next';
import type { AppLocale } from './core.ts';

const TDESIGN_LOCALES: Record<AppLocale, GlobalConfigProvider> = {
  'zh-CN': zhCN as unknown as GlobalConfigProvider,
  en: enUS as unknown as GlobalConfigProvider,
  ja: jaJP as unknown as GlobalConfigProvider,
  ko: koKR as unknown as GlobalConfigProvider,
};

export function tdesignLocaleFor(locale: AppLocale): GlobalConfigProvider {
  return TDESIGN_LOCALES[locale] ?? TDESIGN_LOCALES['zh-CN'];
}
