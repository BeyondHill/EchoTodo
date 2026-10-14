import 'package:flutter_test/flutter_test.dart';
import 'package:taskloom_desktop/domain/models.dart';
import 'package:taskloom_desktop/domain/planning.dart';

void main() {
  test('切月夹到月底，闰年和跨年有效', () {
    expect(shiftMonth('2026-01-31', 1), '2026-02-28');
    expect(shiftMonth('2024-01-31', 1), '2024-02-29');
    expect(shiftMonth('2026-01-31', -1), '2025-12-31');
    expect(monthDays('2026-10-10').first.weekday, DateTime.monday);
    expect(monthDays('2026-10-10').length % 7, 0);
  });
  test('四象限移动只改重要紧急，不改关联或日期', () {
    const task = TodoTask(
      id: 't',
      title: '安排',
      parentId: 'p',
      projectId: 'project',
      scheduledOn: '2026-10-10',
      status: 'done',
    );
    final moved = moveToQuadrant(task, 'do');
    expect(quadrantOf(moved), 'do');
    final before = task.toJson()
      ..remove('important')
      ..remove('urgent');
    final after = moved.toJson()
      ..remove('important')
      ..remove('urgent');
    expect(after, before);
    expect(quadrantOf(moveToQuadrant(task, 'plan')), 'plan');
    expect(quadrantOf(moveToQuadrant(task, 'handle')), 'handle');
    expect(quadrantOf(task), 'defer');
  });
}
