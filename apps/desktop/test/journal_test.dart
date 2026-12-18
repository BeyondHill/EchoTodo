import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/domain/hall.dart';
import 'package:echotodo_desktop/domain/journal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mergeFocusRecords 去重并按完成时间升序合并本地与云端专注记录', () {
    final t1 = DateTime.utc(2026, 12, 18, 8, 0);
    final t2 = DateTime.utc(2026, 12, 18, 9, 0);
    final t3 = DateTime.utc(2026, 12, 18, 10, 0);
    final local = [
      FocusRecord(
        id: 'r2',
        mode: 'focus',
        title: '本地整理',
        category: 'work',
        durationMs: 1500000,
        completedAt: t2,
      ),
      FocusRecord(
        id: 'r3',
        mode: 'countup',
        title: '本地正计时',
        category: 'study',
        durationMs: 900000,
        completedAt: t3,
      ),
    ];
    final remote = [
      FocusRecord(
        id: 'r1',
        mode: 'focus',
        title: '云端专注',
        category: 'work',
        durationMs: 1500000,
        completedAt: t1,
      ),
      FocusRecord(
        id: 'r2',
        mode: 'focus',
        title: '云端副本',
        category: 'work',
        durationMs: 1500000,
        completedAt: t2,
      ),
    ];
    final merged = mergeFocusRecords(local, remote);
    expect(merged.map((e) => e.id).toList(), ['r1', 'r2', 'r3']);
  });

  test('hallEchoMilestones 为满 7/21/50/100 天的公开打卡生成回响纪念项', () {
    final list = [
      PublicHabitSummary.fromJson({
        'id': 'h1',
        'title': '早起喝温水',
        'note': '迎接清晨',
        'category': 'morning',
        'color': 'sage',
        'visibility': 'public',
        'maxMembers': 50,
        'ownerUserId': 1,
        'ownerUsername': 'hua',
        'ownerNickname': '小花',
        'memberCount': 12,
        'checkedInTodayCount': 5,
        'totalCheckins': 40,
        'joined': true,
        'myRole': 'owner',
        'checkedInToday': true,
        'myTotalDays': 22,
        'createdAt': '2026-11-01T00:00:00Z',
        'updatedAt': '2026-12-18T00:00:00Z',
      }),
      PublicHabitSummary.fromJson({
        'id': 'h2',
        'title': '晚间散步',
        'note': '',
        'category': 'fitness',
        'color': 'ocean',
        'visibility': 'public',
        'maxMembers': 50,
        'ownerUserId': 2,
        'ownerUsername': 'qing',
        'ownerNickname': '阿青',
        'memberCount': 4,
        'checkedInTodayCount': 1,
        'totalCheckins': 6,
        'joined': true,
        'myRole': 'member',
        'checkedInToday': false,
        'myTotalDays': 4,
        'createdAt': '2026-12-14T00:00:00Z',
        'updatedAt': '2026-12-18T00:00:00Z',
      }),
    ];
    final milestones = hallEchoMilestones(list);
    expect(milestones.length, 1);
    expect(milestones.first.title, contains('满 21 天'));
    expect(milestones.first.completedCount, 22);
  });
}
