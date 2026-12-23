import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/backup_transfer.dart';
import 'package:echotodo_desktop/domain/focus.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/projects.dart';
import 'package:echotodo_desktop/domain/teams.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';
import 'package:echotodo_desktop/ui/project_views.dart';

void main() {
  test('project new fields validate cleanly and parse legacy backups', () {
    const legacy = '''
{
  "schemaVersion": 1,
  "projects": [
    {"id": "p1", "title": "旧项目", "description": "说明", "status": "active", "building": "house"}
  ],
  "tasks": [],
  "settings": {"reduceMotion": false, "dailyEntertainmentMinutes": 90}
}
''';
    final parsed = parseBackupImportJson(legacy);
    expect(parsed.projectCount, 1);
    expect(parsed.workspace.projects.first.color, 'ocean');
    expect(parsed.workspace.projects.first.startOn, isNull);
    expect(parsed.workspace.projects.first.dueOn, isNull);
    expect(parsed.workspace.projects.first.notes, '');

    expect(
      () => validateWorkspace(
        Workspace(
          projects: const [
            TodoProject(
              id: 'p-bad',
              title: '倒挂',
              startOn: '2026-12-30',
              dueOn: '2026-12-20',
            ),
          ],
        ),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('templates, health summary, kanban and roadmap work end-to-end', () {
    expect(projectTemplates.length, 4);
    expect(templateInitialTeamTasks('product-launch').length, greaterThanOrEqualTo(4));

    var ws = Workspace();
    ws = WorkspaceRules.upsertProject(
      ws,
      const TodoProject(
        id: 'proj-1',
        title: '年末上线',
        color: 'sage',
        startOn: '2026-12-20',
        dueOn: '2026-12-30',
        notes: '保持稳定节奏',
      ),
    );
    final now = DateTime.utc(2026, 12, 23, 8);
    for (final task in instantiateProjectTemplate('proj-1', 'product-launch')) {
      ws = WorkspaceRules.upsertTask(ws, task, now);
    }
    final leaves = ws.tasks.where((t) => t.parentId != null).toList();
    expect(leaves.length, 6);

    ws = WorkspaceRules.complete(ws, leaves[0].id, true, now);
    ws = WorkspaceRules.upsertTask(
      ws,
      leaves[1].copyWith(status: 'doing', dueOn: '2026-12-21'),
      now,
    );

    final health = projectHealthSummary(
      ws,
      ws.projects.first,
      '2026-12-23',
      focusRecords: [
        FocusRecord(
          id: 'f1',
          mode: 'focus',
          title: leaves[0].title,
          category: 'work',
          taskId: leaves[0].id,
          durationMs: 25 * 60000,
          completedAt: now,
        ),
      ],
    );
    expect(health.total, 6);
    expect(health.done, 1);
    expect(health.doing, 1);
    expect(health.overdue, 1);
    expect(health.focusMinutes, 25);
    expect(health.daysRemaining, 7);
    expect(health.nextStepTask?.id, leaves[1].id);

    final kanban = projectKanbanColumns(ws.tasks, 'proj-1');
    expect(kanban.todo.length, 4);
    expect(kanban.doing.length, 1);
    expect(kanban.done.length, 1);

    final roadmap = projectRoadmap(ws, ws.projects.first, '2026-12-23');
    expect(roadmap.stages.length, 3);
    expect(roadmap.stages.first.completed, 1);
    expect(roadmap.stages.first.overdue, isTrue);
  });

  test('TeamProject and 3-state TeamTask deserialize cleanly', () {
    final item = MyTeamProjectItem.fromJson({
      'teamId': 'tm_1',
      'teamName': '上线小队',
      'project': {
        'id': 'tp_1',
        'title': 'v2.0 冲刺',
        'description': '协作',
        'color': 'amber',
        'status': 'active',
        'startOn': '2026-12-23',
        'dueOn': '2026-12-30',
        'notes': '复盘',
        'createdBy': '1',
        'totalTasks': 4,
        'doingTasks': 1,
        'doneTasks': 2,
        'overdueTasks': 0,
      },
    });
    expect(item.project.ratio, 0.5);
    final task = TeamTask.fromJson({
      'id': 'tt_1',
      'projectId': 'tp_1',
      'projectTitle': 'v2.0 冲刺',
      'title': '联调看板',
      'note': '',
      'stageTitle': '开发实现',
      'status': 'doing',
      'dueOn': '2026-12-26',
      'createdBy': '1',
      'version': 2,
    });
    expect(task.isDoing, isTrue);
    expect(task.stageTitle, '开发实现');
  });

  testWidgets('AccentStripCard renders cleanly without uniform border exception', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AccentStripCard(
            accent: Color(0xFF4B728F),
            child: Text('测试卡片'),
          ),
        ),
      ),
    );
    expect(find.text('测试卡片'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
