import 'dart:io';
import 'dart:ui' show Locale, PlatformDispatcher;
import 'package:flutter/foundation.dart' show ValueNotifier;

enum AppLang {
  zh,
  en,
  ja,
  ko;

  Locale get flutterLocale => switch (this) {
    AppLang.zh => const Locale('zh', 'CN'),
    AppLang.en => const Locale('en'),
    AppLang.ja => const Locale('ja'),
    AppLang.ko => const Locale('ko'),
  };

  String get code => switch (this) {
    AppLang.zh => 'zh',
    AppLang.en => 'en',
    AppLang.ja => 'ja',
    AppLang.ko => 'ko',
  };

  String get nativeName => switch (this) {
    AppLang.zh => '简体中文',
    AppLang.en => 'English',
    AppLang.ja => '日本語',
    AppLang.ko => '한국어',
  };

  String get shortLabel => switch (this) {
    AppLang.zh => '中文',
    AppLang.en => 'EN',
    AppLang.ja => '日本語',
    AppLang.ko => '한국어',
  };

  bool get showChineseLunar => this == AppLang.zh;

  String pick(String zh, String en, String ja, String ko) => switch (this) {
    AppLang.zh => zh,
    AppLang.en => en,
    AppLang.ja => ja,
    AppLang.ko => ko,
  };

  static AppLang? fromCode(String raw) => switch (raw.trim().toLowerCase()) {
    'zh' || 'zh-cn' || 'zh_cn' || 'zh-tw' || 'zh-hk' => AppLang.zh,
    'en' || 'en-us' || 'en_us' || 'en-gb' => AppLang.en,
    'ja' || 'ja-jp' || 'ja_jp' => AppLang.ja,
    'ko' || 'ko-kr' || 'ko_kr' => AppLang.ko,
    _ => null,
  };
}

const List<Locale> kSupportedAppLocales = [
  Locale('zh', 'CN'),
  Locale('en'),
  Locale('ja'),
  Locale('ko'),
];

/// Whether the user pinned a specific language or chose automatic OS detection.
final ValueNotifier<bool> appLangIsAutoNotifier = ValueNotifier<bool>(true);

/// Global reactive language state. Defaults to `AppLang.zh` so existing unit
/// and widget tests work out of the box without extra setup.
final ValueNotifier<AppLang> appLangNotifier = ValueNotifier<AppLang>(
  AppLang.zh,
);

String dtr(String zh, String en, String ja, String ko) =>
    appLangNotifier.value.pick(zh, en, ja, ko);

AppLang resolveSystemAppLang(Locale systemLocale) {
  final lang = systemLocale.languageCode.toLowerCase();
  if (lang.startsWith('zh')) return AppLang.zh;
  if (lang.startsWith('ja')) return AppLang.ja;
  if (lang.startsWith('ko')) return AppLang.ko;
  return AppLang.en;
}

class LocalePreference {
  final File _file;
  Future<void> _pending = Future.value();
  Future<void> get pending => _pending;

  LocalePreference(Directory directory)
    : _file = File.fromUri(directory.uri.resolve('locale.txt'));

  Future<({AppLang lang, bool isAuto})> load() async {
    try {
      if (await _file.exists() && await _file.length() <= 24) {
        final raw = (await _file.readAsString()).trim().toLowerCase();
        if (raw.isEmpty || raw == 'auto') {
          return (
            lang: resolveSystemAppLang(PlatformDispatcher.instance.locale),
            isAuto: true,
          );
        }
        final parsed = AppLang.fromCode(raw);
        if (parsed != null) return (lang: parsed, isAuto: false);
      }
    } on IOException {
      // Fall back to system locale below.
    } on FormatException {
      // Fall back to system locale below.
    }
    return (
      lang: resolveSystemAppLang(PlatformDispatcher.instance.locale),
      isAuto: true,
    );
  }

  void save(AppLang? explicitLang) {
    _pending = _pending.then((_) async {
      try {
        await _file.writeAsString(explicitLang?.code ?? 'auto', flush: true);
      } on IOException {
        // Keep selected language for the current session even on read-only media.
      }
    });
  }
}

const _enMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _enWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _zhShortWeekdays = ['一', '二', '三', '四', '五', '六', '日'];
const _enShortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _jaShortWeekdays = ['月', '火', '水', '木', '金', '土', '日'];
const _koShortWeekdays = ['월', '화', '수', '목', '금', '토', '일'];

List<String> desktopShortWeekdays([AppLang? lang]) =>
    switch (lang ?? appLangNotifier.value) {
      AppLang.zh => _zhShortWeekdays,
      AppLang.en => _enShortWeekdays,
      AppLang.ja => _jaShortWeekdays,
      AppLang.ko => _koShortWeekdays,
    };

String formatDesktopMonthDay(DateTime date, [AppLang? lang]) =>
    switch (lang ?? appLangNotifier.value) {
      AppLang.zh => '${date.month}月${date.day}日',
      AppLang.en => '${_enMonths[date.month - 1]} ${date.day}',
      AppLang.ja => '${date.month}月${date.day}日',
      AppLang.ko => '${date.month}월 ${date.day}일',
    };

String formatDesktopWeekdayLong(DateTime date, [AppLang? lang]) {
  final idx = date.weekday - 1;
  return switch (lang ?? appLangNotifier.value) {
    AppLang.zh => '星期${_zhShortWeekdays[idx]}',
    AppLang.en => _enWeekdays[idx],
    AppLang.ja => '${_jaShortWeekdays[idx]}曜日',
    AppLang.ko => '${_koShortWeekdays[idx]}요일',
  };
}

String formatDesktopYearLabel(DateTime date, [AppLang? lang]) =>
    switch (lang ?? appLangNotifier.value) {
      AppLang.zh => '${date.year}年',
      AppLang.en => '${date.year}',
      AppLang.ja => '${date.year}年',
      AppLang.ko => '${date.year}년',
    };

const _importantSuffixes = [
  '!重要',
  '！重要',
  '!important',
  '！important',
  '!중요',
  '！중요',
  ' !',
  ' ！',
];

const _dateShorthandRules = <(String, int)>[
  ('今天', 0),
  ('明天', 1),
  ('后天', 2),
  ('今日', 0),
  ('明日', 1),
  ('あした', 1),
  ('明後日', 2),
  ('오늘', 0),
  ('내일', 1),
  ('모레', 2),
  ('day after tomorrow', 2),
  ('tomorrow', 1),
  ('tmrw', 1),
  ('tmr', 1),
  ('today', 0),
];

({
  String cleanTitle,
  String? detectedDay,
  String? detectedDayToken,
  bool detectedImportant,
})
parseDesktopMultilingualShorthand(
  String raw,
  String today,
  String Function(String day, int offset) shiftDayFn, {
  bool ignoreImportant = false,
  bool ignoreDate = false,
}) {
  var working = raw.trim();
  String? detectedDay;
  String? detectedDayToken;
  var detectedImportant = false;

  if (!ignoreImportant) {
    final lower = working.toLowerCase();
    for (final suffix in _importantSuffixes) {
      if (lower.endsWith(suffix.toLowerCase())) {
        final rest = working.substring(0, working.length - suffix.length).trim();
        if (rest.isNotEmpty) {
          working = rest;
          detectedImportant = true;
        }
        break;
      }
    }
  }

  if (!ignoreDate) {
    final lower = working.toLowerCase();
    for (final (word, offset) in _dateShorthandRules) {
      if (lower.startsWith(word) && working.length > word.length) {
        final sep = working[word.length];
        if (sep == ' ' ||
            sep == '：' ||
            sep == ':' ||
            sep == '、' ||
            sep == ',' ||
            sep == '，') {
          final rest = working.substring(word.length + 1).trim();
          if (rest.isNotEmpty) {
            detectedDayToken = working.substring(0, word.length);
            working = rest;
            detectedDay = offset == 0 ? today : shiftDayFn(today, offset);
          }
          break;
        }
      }
    }
  }

  return (
    cleanTitle: working,
    detectedDay: detectedDay,
    detectedDayToken: detectedDayToken,
    detectedImportant: detectedImportant,
  );
}
