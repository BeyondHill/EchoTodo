import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';
import 'package:echotodo_desktop/domain/planner.dart';

void main() {
  const day = '2026-12-18';
  final at = DateTime(2026, 12, 18, 9, 15);
  final task = TodoTask(
    id: 't',
    title: '阅读',
    scheduledOn: day,
    reminderAt: at.toUtc().toIso8601String(),
    dueOn: '2026-12-19',
    status: 'doing',
  );
  test('工作日、闰年、每周、自定义间隔及范围限制', () {
    expect(repeatDates(day, 'weekday', 3), [day, '2026-12-21', '2026-12-22']);
    expect(repeatDates('2028-02-28', 'daily', 3)[1], '2028-02-29');
    expect(repeatDates(day, 'weekly', 4).last, '2027-01-08');
    expect(repeatDates(day, 'custom', 3, 4).last, '2026-12-26');
    expect(() => repeatDates(day, 'daily', 53), throwsFormatException);
    expect(
      () => repeatDates('2026-12-19', 'weekday', 3),
      throwsFormatException,
    );
    expect(() => repeatDates(day, 'custom', 3, 0), throwsFormatException);
  });
  test('重复任务平移时间，独立完成和撤回，不重复生成', () {
    final state = addSeries(Workspace.empty(), task, 'weekday', 3);
    expect(state.tasks.map((t) => t.id).toSet(), hasLength(3));
    final second = state.tasks[1];
    expect(
      DateTime.parse(second.reminderAt!).toLocal(),
      DateTime(2026, 12, 21, 9, 15),
    );
    expect(second.status, 'todo');
    expect(second.dueOn, '2026-12-22');
    final done = WorkspaceRules.complete(state, 't', true, at);
    expect(WorkspaceRules.complete(done, 't', false, at).tasks, hasLength(3));
    expect(() => addSeries(state, task, 'daily', 3), throwsStateError);
  });
  test('提醒稍后、关闭与过期操作保护', () {
    final state = addSeries(Workspace.empty(), task, 'daily', 2);
    expect(dueReminders(state.tasks, at).single.id, 't');
    final later = at.add(const Duration(minutes: 10));
    final next = respondToReminder(state, task, later);
    expect(dueReminders(next.tasks, at), isEmpty);
    expect(() => respondToReminder(next, task, null), throwsStateError);
    final current = dueReminders(next.tasks, later).single;
    expect(
      dueReminders(respondToReminder(next, current, null).tasks, later),
      isEmpty,
    );
    expect(
      dueReminders(WorkspaceRules.complete(state, 't', true, at).tasks, at),
      isEmpty,
    );
  });
  test('搜索历史、说明、下一步及项目，按本地完成日回顾，感想本机保存', () {
    final done = task.copyWith(
      parentId: 's',
      projectId: 'p',
      nextStep: '归档',
      scheduledOn: '2026-12-17',
      status: 'done',
      completedAt: at.toUtc().toIso8601String(),
    );
    final parent = TodoTask(
      id: 's',
      title: '一章',
      projectId: 'p',
      kind: 'stage',
      status: 'done',
      completedAt: done.completedAt,
    );
    const pending = TodoTask(
      id: 'b',
      title: '读书',
      description: '数学',
      startOn: day,
      dueOn: '2026-12-19',
    );
    final state = Workspace(
      tasks: [parent, done, pending],
      projects: const [TodoProject(id: 'p', title: 'Echo', description: '书房')],
    );
    expect(searchWorkspace(state, ' echo ').tasks, hasLength(2));
    expect(searchWorkspace(state, '书房').projects.single.id, 'p');
    expect(searchWorkspace(state, '归档').tasks.single, done);
    expect(searchWorkspace(state, '数学').tasks.single, pending);
    final review = dailyReview(state.tasks, day);
    expect(review.completed, [done]);
    expect(review.pending, [pending]);
    expect(review.tomorrow, [pending]);
    expect(Workspace.fromJson(state.toJson()).reviewNotes, isEmpty);
    final saved = state
        .copyWith(reviewNotes: {day: '明天读第二章'})
        .copyWith(revision: 1);
    expect(Workspace.fromJson(saved.toJson()).reviewNotes[day], '明天读第二章');
  });
}
