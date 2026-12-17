import 'package:echotodo_desktop/domain/echoes.dart';
import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Workspace sample() => Workspace(
    projects: const [
      TodoProject(
        id: 'p1',
        title: '完成个人站',
        status: 'completed',
        building: 'lighthouse',
      ),
      TodoProject(id: 'p2', title: '进行中项目', status: 'active'),
    ],
    tasks: const [
      TodoTask(
        id: 's1',
        title: '上线准备阶段',
        kind: 'stage',
        status: 'done',
        category: 'work',
        projectId: 'p1',
        scheduledOn: '2026-12-10',
        startOn: '2026-12-10',
        dueOn: '2026-12-15',
        completedAt: '2026-12-15T10:00:00Z',
      ),
      TodoTask(
        id: 'c1',
        title: '配置域名',
        kind: 'task',
        status: 'done',
        category: 'work',
        projectId: 'p1',
        parentId: 's1',
        scheduledOn: '2026-12-12',
        completedAt: '2026-12-12T08:00:00Z',
      ),
      TodoTask(
        id: 'c2',
        title: '回归验收',
        kind: 'task',
        status: 'done',
        category: 'work',
        projectId: 'p1',
        parentId: 's1',
        scheduledOn: '2026-12-15',
        completedAt: '2026-12-15T09:30:00Z',
      ),
      TodoTask(
        id: 't1',
        title: '阅读一章书',
        kind: 'task',
        status: 'done',
        category: 'study',
        scheduledOn: '2026-12-17',
        completedAt: '2026-12-17T06:00:00Z',
      ),
    ],
  );

  final records = [
    FocusRecord(
      id: 'r1',
      mode: 'focus',
      title: '阅读一章书',
      category: 'study',
      taskId: 't1',
      durationMs: 25 * 60000,
      completedAt: DateTime.parse('2026-12-17T06:30:00Z'),
    ),
    FocusRecord(
      id: 'r2',
      mode: 'focus',
      title: '回归验收',
      category: 'work',
      taskId: 'c2',
      durationMs: 50 * 60000,
      completedAt: DateTime.parse('2026-12-15T09:00:00Z'),
    ),
  ];

  test('成果纪念汇总已完成项目与跨天总任务，并计算完成件数与跨度天数', () {
    final milestones = echoMilestones(sample());
    expect(milestones.length, 2);
    expect(milestones[0].kind, 'project');
    expect(milestones[0].title, '完成个人站');
    expect(milestones[0].completedCount, 2);
    expect(milestones[0].achievedOn, '2026-12-15');
    expect(milestones[0].spanDays, 4);

    expect(milestones[1].kind, 'stage');
    expect(milestones[1].title, '上线准备阶段');
    expect(milestones[1].completedCount, 2);
    expect(milestones[1].spanDays, 6);
  });

  test('周趋势与月概览排除有子任务的总任务，避免父子重复计数', () {
    final ws = sample();
    final week = weeklyEchoTrend(ws.tasks, records, '2026-12-17');
    expect(week.days.length, 7);
    expect(week.totalCompleted, 3);
    expect(week.activeDays, 3);
    expect(week.totalFocusMinutes, 75);

    final month = monthlyEchoSummary(ws, records, '2026-12-17');
    expect(month.month, '2026-12');
    expect(month.totalCompleted, 3);
    expect(month.milestonesCount, 2);
    expect(month.totalFocusMinutes, 75);
    expect(
      month.byCategory.firstWhere((c) => c.category == 'work').count,
      2,
    );
    expect(
      month.byCategory.firstWhere((c) => c.category == 'study').count,
      1,
    );
  });
}
