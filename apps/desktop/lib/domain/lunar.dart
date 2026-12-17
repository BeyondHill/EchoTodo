import 'models.dart';

class LunarDate {
  final String monthLabel;
  final String dayLabel;
  final String full;
  final String label;
  const LunarDate({
    required this.monthLabel,
    required this.dayLabel,
    required this.full,
    required this.label,
  });
}

// Standard 1900-2100 Chinese lunar calendar bit-packed table:
// bits 0..3: leap month (0 if none), bits 4..15: 12 regular months (1=30d, 0=29d), bit 16: leap month days (1=30d, 0=29d).
const _lunarInfo = <int>[
  0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0, 0x09ad0, 0x055d2,
  0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540, 0x0d6a0, 0x0ada2, 0x095b0, 0x14977,
  0x04970, 0x0a4b0, 0x0b4b5, 0x06a50, 0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970,
  0x06566, 0x0d4a0, 0x0ea50, 0x06e95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
  0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2, 0x0a950, 0x0b557,
  0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5b0, 0x14573, 0x052b0, 0x0a9a8, 0x0e950, 0x06aa0,
  0x0aea6, 0x0ab50, 0x04b60, 0x0aae4, 0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0,
  0x096d0, 0x04dd5, 0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b6a0, 0x195a6,
  0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46, 0x0ab60, 0x09570,
  0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58, 0x055c0, 0x0ab60, 0x096d5, 0x092e0,
  0x0c960, 0x0d954, 0x0d4a0, 0x0da50, 0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5,
  0x0a950, 0x0b4a0, 0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
  0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260, 0x0ea65, 0x0d530,
  0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0, 0x1d0b6, 0x0d250, 0x0d520, 0x0dd45,
  0x0b5a0, 0x056d0, 0x055b2, 0x049b0, 0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0,
  0x14b63, 0x09370, 0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06b20, 0x1a6c4, 0x0aae0,
  0x0a2e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0, 0x0a6d0, 0x055d4,
  0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50, 0x055a0, 0x0aba4, 0x0a5b0, 0x052b0,
  0x0b273, 0x06930, 0x07337, 0x06aa0, 0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160,
  0x0e968, 0x0d520, 0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a2d0, 0x0d150, 0x0f252,
  0x0d520,
];

const _lunarMonths = [
  '正月',
  '二月',
  '三月',
  '四月',
  '五月',
  '六月',
  '七月',
  '八月',
  '九月',
  '十月',
  '十一月',
  '腊月',
];

const _lunarDays = [
  '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
  '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十',
];

const _solarFestivals = {
  '01-01': '元旦',
  '05-01': '劳动节',
  '10-01': '国庆',
};

const _lunarFestivals = {
  '正月初一': '春节',
  '正月十五': '元宵',
  '五月初五': '端午',
  '八月十五': '中秋',
};

int _leapMonth(int year) => _lunarInfo[year - 1900] & 0xf;

int _leapDays(int year) =>
    _leapMonth(year) == 0 ? 0 : ((_lunarInfo[year - 1900] & 0x10000) != 0 ? 30 : 29);

int _monthDays(int year, int month) =>
    (_lunarInfo[year - 1900] & (0x10000 >> month)) != 0 ? 30 : 29;

int _yearDays(int year) {
  var sum = 348;
  final info = _lunarInfo[year - 1900];
  for (var i = 0x8000; i > 0x8; i >>= 1) {
    if ((info & i) != 0) sum += 1;
  }
  return sum + _leapDays(year);
}

LunarDate? lunarDateLabel(String day) {
  if (!validDay(day)) return null;
  final parts = day.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final d = int.parse(parts[2]);
  if (year < 1900 || year > 2100) return null;

  final base = DateTime.utc(1900, 1, 31);
  final target = DateTime.utc(year, month, d);
  var offset = target.difference(base).inDays;
  if (offset < 0) return null;

  var lunarYear = 1900;
  while (lunarYear <= 2100) {
    final daysInYear = _yearDays(lunarYear);
    if (offset < daysInYear) break;
    offset -= daysInYear;
    lunarYear++;
  }
  if (lunarYear > 2100) return null;

  final leap = _leapMonth(lunarYear);
  var isLeap = false;
  var lunarMonth = 1;
  while (lunarMonth <= 12) {
    final daysInMonth = isLeap
        ? _leapDays(lunarYear)
        : _monthDays(lunarYear, lunarMonth);
    if (offset < daysInMonth) break;
    offset -= daysInMonth;
    if (leap > 0 && lunarMonth == leap && !isLeap) {
      isLeap = true;
    } else {
      if (isLeap) isLeap = false;
      lunarMonth++;
    }
  }
  final lunarDay = offset + 1;
  if (lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30) {
    return null;
  }
  final monthLabel = '${isLeap ? '闰' : ''}${_lunarMonths[lunarMonth - 1]}';
  final dayLabel = _lunarDays[lunarDay - 1];
  return LunarDate(
    monthLabel: monthLabel,
    dayLabel: dayLabel,
    full: '$monthLabel$dayLabel',
    label: lunarDay == 1 ? monthLabel : dayLabel,
  );
}

String? calendarFestival(String day) {
  if (!validDay(day)) return null;
  final solar = _solarFestivals[day.substring(5)];
  final lunarDate = lunarDateLabel(day);
  final lunar = lunarDate == null ? null : _lunarFestivals[lunarDate.full];
  final names = [if (solar != null) solar, if (lunar != null) lunar];
  return names.isEmpty ? null : names.join('·');
}
