import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/domain/lunar.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('农历与传统节日标注覆盖春节、元宵、端午、中秋、公历节日、闰月与重合节日', () {
    expect(lunarDateLabel('2026-02-17')?.full, '正月初一');
    expect(lunarDateLabel('2026-02-17')?.label, '正月');
    expect(calendarFestival('2026-02-17'), '春节');

    expect(lunarDateLabel('2026-03-03')?.full, '正月十五');
    expect(lunarDateLabel('2026-03-03')?.label, '十五');
    expect(calendarFestival('2026-03-03'), '元宵');

    expect(lunarDateLabel('2026-06-19')?.full, '五月初五');
    expect(calendarFestival('2026-06-19'), '端午');

    expect(lunarDateLabel('2026-09-25')?.full, '八月十五');
    expect(calendarFestival('2026-09-25'), '中秋');

    expect(calendarFestival('2026-01-01'), '元旦');
    expect(calendarFestival('2026-05-01'), '劳动节');
    expect(calendarFestival('2026-10-01'), '国庆');

    // 2025 闰六月初一
    expect(lunarDateLabel('2025-07-25')?.full, '闰六月初一');
    expect(lunarDateLabel('2025-07-25')?.label, '闰六月');

    // 2020 国庆与中秋重合
    expect(calendarFestival('2020-10-01'), '国庆·中秋');

    // 非法日期安全返回 null
    expect(lunarDateLabel('2026-02-30'), isNull);
    expect(calendarFestival('not-a-date'), isNull);
  });

  test('娱乐预算实时统计、80%/100%分级提醒、暂停冻结与同日确认后次日再触发', () {
    final task = const TodoTask(
      id: 'game-1',
      title: '玩一局游戏',
      category: 'entertainment',
    );
    final t0 = DateTime(2026, 12, 17, 20, 0);
    var state = FocusState.empty().start('countup', t0, task: task);

    // 预算 100 分钟：79 分钟为 normal，80 分钟为 near，100 分钟为 reached 且需确认
    final at79 = t0.add(const Duration(minutes: 79));
    expect(
      entertainmentBudget(state, 100, at79).level,
      EntertainmentBudgetLevel.normal,
    );
    expect(entertainmentNeedsConfirmation(state, 100, at79), isFalse);

    final at80 = t0.add(const Duration(minutes: 80));
    expect(
      entertainmentBudget(state, 100, at80).level,
      EntertainmentBudgetLevel.near,
    );
    expect(entertainmentNeedsConfirmation(state, 100, at80), isFalse);

    // 暂停 30 分钟不应累计娱乐时长
    state = state.pause(at80);
    final afterPause = at80.add(const Duration(minutes: 30));
    expect(
      entertainmentBudget(state, 100, afterPause).usedMs,
      80 * 60000,
    );

    // 恢复后再运行 20 分钟 -> 累计 100 分钟，触发 reached + 需确认
    state = state.resume(afterPause);
    final at100 = afterPause.add(const Duration(minutes: 20));
    expect(
      entertainmentBudget(state, 100, at100).level,
      EntertainmentBudgetLevel.reached,
    );
    expect(entertainmentNeedsConfirmation(state, 100, at100), isTrue);

    // 当日确认继续后不再重复提示
    state = state.acknowledgeEntertainment(at100);
    expect(entertainmentNeedsConfirmation(state, 100, at100), isFalse);

    // 0 分钟预算允许运行并要求确认
    final zeroState = FocusState.empty().start('countup', t0, task: task);
    expect(entertainmentNeedsConfirmation(zeroState, 0, t0), isTrue);
  });

  test('娱乐计时跨午夜按本地日期拆分，不把昨日时长计入今日预算，且兼容旧记录', () {
    final task = const TodoTask(
      id: 'game-2',
      title: '深夜娱乐',
      category: 'entertainment',
    );
    final start = DateTime(2026, 12, 17, 23, 40);
    final nextDay = DateTime(2026, 12, 18, 0, 15);
    var state = FocusState.empty().start('countup', start, task: task);

    // 实时检查跨午夜拆分：12-17 占 20 分钟，12-18 仅占 15 分钟
    final act = sessionActivity(state.session!, nextDay);
    expect(act['2026-12-17'], 20 * 60000);
    expect(act['2026-12-18'], 15 * 60000);
    expect(entertainmentBudget(state, 30, nextDay).usedMs, 15 * 60000);

    // 结束保存并序列化往返后依然按日准确统计
    state = state.stop(nextDay);
    final reloaded = FocusState.fromJson(state.toJson());
    expect(entertainmentBudget(reloaded, 30, nextDay).usedMs, 15 * 60000);
    expect(
      entertainmentBudget(reloaded, 30, DateTime(2026, 12, 17, 23, 59)).usedMs,
      20 * 60000,
    );

    // 旧记录无 activityByDate 时仍能按 completedAt 归入当天
    final legacy = FocusState.fromJson({
      'schemaVersion': 1,
      'revision': 1,
      'focusMinutes': 25,
      'breakMinutes': 5,
      'session': null,
      'records': [
        {
          'id': 'legacy-1',
          'mode': 'focus',
          'title': '旧娱乐记录',
          'category': 'entertainment',
          'taskId': null,
          'durationMs': 25 * 60000,
          'completedAt': DateTime(2026, 12, 18, 9, 0).toUtc().toIso8601String(),
        },
      ],
    });
    expect(
      entertainmentBudget(legacy, 30, DateTime(2026, 12, 18, 10, 0)).usedMs,
      25 * 60000,
    );
  });
}
