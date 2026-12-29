import 'dart:ui' show Locale;
import 'package:echotodo_desktop/domain/planner.dart';
import 'package:echotodo_desktop/i18n/app_locale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    appLangNotifier.value = AppLang.zh;
  });

  test('resolves OS locales to zh, en, ja, ko with English overseas fallback', () {
    expect(resolveSystemAppLang(const Locale('zh', 'CN')), AppLang.zh);
    expect(resolveSystemAppLang(const Locale('en', 'US')), AppLang.en);
    expect(resolveSystemAppLang(const Locale('ja', 'JP')), AppLang.ja);
    expect(resolveSystemAppLang(const Locale('ko', 'KR')), AppLang.ko);
    expect(resolveSystemAppLang(const Locale('fr', 'FR')), AppLang.en);
  });

  test('parses 4-language quick shorthand on Desktop', () {
    const today = '2026-12-29';

    final zh = parseDesktopMultilingualShorthand('明天 整理周报 !', today, shiftDay);
    expect(zh.cleanTitle, '整理周报');
    expect(zh.detectedDay, '2026-12-30');
    expect(zh.detectedImportant, isTrue);

    final en = parseDesktopMultilingualShorthand('tmr Review PRs !important', today, shiftDay);
    expect(en.cleanTitle, 'Review PRs');
    expect(en.detectedDay, '2026-12-30');
    expect(en.detectedImportant, isTrue);

    final ja = parseDesktopMultilingualShorthand('明日 資料を送る ！', today, shiftDay);
    expect(ja.cleanTitle, '資料を送る');
    expect(ja.detectedDay, '2026-12-30');
    expect(ja.detectedImportant, isTrue);

    final ko = parseDesktopMultilingualShorthand('모레 스터디 발표 !중요', today, shiftDay);
    expect(ko.cleanTitle, '스터디 발표');
    expect(ko.detectedDay, '2026-12-31');
    expect(ko.detectedImportant, isTrue);
  });

  test('switches dtr text and lunar visibility across 4 languages', () {
    appLangNotifier.value = AppLang.zh;
    expect(dtr('今天', 'Today', '今日', '오늘'), '今天');
    expect(appLangNotifier.value.showChineseLunar, isTrue);

    appLangNotifier.value = AppLang.en;
    expect(dtr('今天', 'Today', '今日', '오늘'), 'Today');
    expect(appLangNotifier.value.showChineseLunar, isFalse);

    appLangNotifier.value = AppLang.ja;
    expect(dtr('今天', 'Today', '今日', '오늘'), '今日');
    expect(appLangNotifier.value.showChineseLunar, isFalse);

    appLangNotifier.value = AppLang.ko;
    expect(dtr('今天', 'Today', '今日', '오늘'), '오늘');
    expect(appLangNotifier.value.showChineseLunar, isFalse);
  });
}
