import 'package:flutter_test/flutter_test.dart';
import 'package:echotodo_desktop/domain/models.dart';
import 'package:echotodo_desktop/domain/workspace_rules.dart';

void main() {
  final first = DateTime.utc(2026, 10, 10, 8);
  final later = DateTime.utc(2026, 10, 10, 9);

  test('完成和撤回子任务派生阶段状态，重复完成保持首次时间', () {
    var state = Workspace.empty();
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 'stage', title: '作品集', kind: 'stage'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(
        id: 'child',
        title: '首页',
        parentId: 'stage',
        nextStep: '做导航',
      ),
      first,
    );
    expect(state.tasks.first.status, 'todo');
    expect(
      () => WorkspaceRules.complete(state, 'stage', true, first),
      throwsStateError,
    );
    state = WorkspaceRules.complete(state, 'child', true, first);
    state = WorkspaceRules.complete(state, 'child', true, later);
    expect(state.task('child')!.completedAt, '2026-10-10T08:00:00.000Z');
    expect(state.task('stage')!.status, 'done');
    expect(WorkspaceRules.progress(state, 'stage'), (completed: 1, total: 1));
    state = WorkspaceRules.complete(state, 'child', false, later);
    expect(state.task('stage')!.status, 'todo');
    expect(state.task('stage')!.completedAt, isNull);
  });

  test('开始子任务后总任务进入进行中，修改下一步不增加进度', () {
    var state = WorkspaceRules.upsertTask(
      Workspace.empty(),
      const TodoTask(id: 's', title: '阶段', kind: 'stage'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 'c', title: '步骤', parentId: 's', status: 'doing'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      state.task('c')!.copyWith(nextStep: '接着做布局'),
      later,
    );
    expect(state.task('s')!.status, 'doing');
    expect(WorkspaceRules.progress(state, 's').completed, 0);
  });

  test('拒绝无效日期、二级嵌套和失效关联', () {
    final empty = Workspace.empty();
    expect(
      () => WorkspaceRules.upsertTask(
        empty,
        const TodoTask(id: 'x', title: '错误', dueOn: '2026-02-30'),
        first,
      ),
      throwsFormatException,
    );
    expect(
      () => WorkspaceRules.upsertTask(
        empty,
        const TodoTask(id: 'x', title: '错误', projectId: 'missing'),
        first,
      ),
      throwsFormatException,
    );
    var state = WorkspaceRules.upsertTask(
      empty,
      const TodoTask(id: 's', title: '阶段', kind: 'stage'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 'c', title: '步骤', parentId: 's'),
      first,
    );
    expect(
      () => WorkspaceRules.upsertTask(
        state,
        const TodoTask(id: 'cc', title: '二级', parentId: 'c'),
        first,
      ),
      throwsFormatException,
    );
    expect(
      () => WorkspaceRules.upsertTask(
        state,
        const TodoTask(id: 's', title: '改普通'),
        first,
      ),
      throwsStateError,
    );
    expect(
      () => WorkspaceRules.upsertTask(
        empty,
        const TodoTask(
          id: 'x',
          title: '反向',
          startOn: '2026-10-11',
          dueOn: '2026-10-10',
        ),
        first,
      ),
      throwsFormatException,
    );
  });

  test('项目有未完成事项不能结束，恢复后才能撤回完成', () {
    const project = TodoProject(id: 'p', title: '作品集');
    var state = WorkspaceRules.upsertProject(Workspace.empty(), project);
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 't', title: '首页', projectId: 'p'),
      first,
    );
    expect(
      () => WorkspaceRules.upsertProject(
        state,
        project.copyWith(status: 'completed'),
      ),
      throwsStateError,
    );
    state = WorkspaceRules.complete(state, 't', true, first);
    state = WorkspaceRules.upsertProject(
      state,
      project.copyWith(status: 'completed'),
    );
    expect(
      () => WorkspaceRules.complete(state, 't', false, later),
      throwsStateError,
    );
    expect(
      () => WorkspaceRules.upsertTask(
        state,
        const TodoTask(id: 'new', title: '新增', projectId: 'p'),
        first,
      ),
      throwsStateError,
    );
    state = WorkspaceRules.upsertProject(state, project);
    state = WorkspaceRules.complete(state, 't', false, later);
    expect(state.task('t')!.status, 'todo');
  });

  test('总任务换项目时一级子任务一并调整', () {
    var state = WorkspaceRules.upsertProject(
      Workspace.empty(),
      const TodoProject(id: 'p', title: '项目'),
    );
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 's', title: '阶段', kind: 'stage'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      const TodoTask(id: 'c', title: '步骤', parentId: 's'),
      first,
    );
    state = WorkspaceRules.upsertTask(
      state,
      state.task('s')!.copyWith(projectId: 'p'),
      later,
    );
    expect(state.task('c')!.projectId, 'p');
    expect(
      () => WorkspaceRules.upsertTask(
        state,
        const TodoTask(id: 'bad', title: '错误', parentId: 's'),
        first,
      ),
      throwsFormatException,
    );
  });

  test('今天包含完成任务、此前任务不改期、有子任务的阶段不重复展示', () {
    var state = Workspace.empty();
    for (final task in [
      const TodoTask(id: 'old', title: '此前', scheduledOn: '2026-10-09'),
      const TodoTask(id: 'one', title: '当天一', scheduledOn: '2026-10-10'),
      const TodoTask(id: 'two', title: '当天二', scheduledOn: '2026-10-10'),
      const TodoTask(id: 'later', title: '之后', scheduledOn: '2026-10-11'),
      const TodoTask(id: 'inbox', title: '想法'),
      const TodoTask(
        id: 's',
        title: '阶段',
        kind: 'stage',
        scheduledOn: '2026-10-10',
      ),
      const TodoTask(
        id: 'c',
        title: '步骤',
        parentId: 's',
        scheduledOn: '2026-10-10',
      ),
    ]) {
      state = WorkspaceRules.upsertTask(state, task, first);
    }
    state = WorkspaceRules.complete(state, 'one', true, first);
    expect(
      WorkspaceRules.select(state, 'today', '2026-10-10').map((t) => t.id),
      ['two', 'c', 'one'],
    );
    expect(
      WorkspaceRules.select(state, 'overdue', '2026-10-10').single.id,
      'old',
    );
    expect(
      WorkspaceRules.select(state, 'inbox', '2026-10-10').single.id,
      'inbox',
    );
    expect(
      WorkspaceRules.select(state, 'future', '2026-10-10').single.id,
      'later',
    );
    expect(state.task('old')!.scheduledOn, '2026-10-09');
    expect(localDay(DateTime(2026, 10, 10, 0, 5)), '2026-10-10');
  });

  test('损坏快照拒绝重复ID、未知版本和不一致的父子状态', () {
    final state = Workspace.empty();
    expect(
      () => Workspace.fromJson({...state.toJson(), 'schemaVersion': 99}),
      throwsFormatException,
    );
    final task = const TodoTask(id: 'x', title: '一').toJson();
    expect(
      () => Workspace.fromJson({
        ...state.toJson(),
        'tasks': [task, task],
      }),
      throwsFormatException,
    );
    expect(
      () => Workspace.fromJson({
        ...state.toJson(),
        'tasks': [
          const TodoTask(
            id: 's',
            title: '阶段',
            kind: 'stage',
            status: 'doing',
          ).toJson(),
          const TodoTask(id: 'c', title: '步骤', parentId: 's').toJson(),
        ],
      }),
      throwsFormatException,
    );
  });
}
