import 'models.dart';

abstract final class WorkspaceRules {
  static Workspace _derive(Workspace state, DateTime now) {
    final derived = state.copyWith(
      tasks: state.tasks.map((task) {
        final children = state.tasks
            .where((t) => t.parentId == task.id)
            .toList();
        if (children.isEmpty) return task;
        final status = derivedStageStatus(children);
        return task.copyWith(
          status: status,
          completedAt: status == 'done'
              ? task.completedAt ?? now.toUtc().toIso8601String()
              : null,
        );
      }).toList(),
    );
    validateWorkspace(derived);
    return derived;
  }

  static Workspace upsertTask(Workspace state, TodoTask input, DateTime now) {
    final task = input.copyWith(title: input.title.trim());
    validateTask(task);
    final children = state.tasks.where((t) => t.parentId == task.id).toList();
    if (children.isNotEmpty &&
        (task.kind != 'stage' || task.parentId != null)) {
      throw StateError('已有子任务的总任务不能变为普通任务');
    }
    if (state.project(task.projectId)?.status == 'completed' &&
        task.status != 'done') {
      throw StateError('请先恢复已完成项目，再添加未完成任务');
    }
    final existing = state.task(task.id) != null;
    final tasks = state.tasks
        .map(
          (current) => current.id == task.id
              ? task
              : current.parentId == task.id
              ? current.copyWith(projectId: task.projectId)
              : current,
        )
        .toList();
    if (!existing) tasks.add(task);
    return _derive(state.copyWith(tasks: tasks), now);
  }

  static Workspace complete(
    Workspace state,
    String id,
    bool done,
    DateTime now,
  ) {
    final task = state.task(id);
    if (task == null) throw StateError('任务不存在');
    if (state.tasks.any((t) => t.parentId == id))
      throw StateError('请通过完成或撤回子任务更新总任务进度');
    if (!done && state.project(task.projectId)?.status == 'completed')
      throw StateError('请先恢复项目，再撤回完成');
    return _derive(
      state.copyWith(
        tasks: state.tasks
            .map(
              (t) => t.id == id
                  ? t.copyWith(
                      status: done ? 'done' : 'todo',
                      completedAt: done
                          ? t.completedAt ?? now.toUtc().toIso8601String()
                          : null,
                    )
                  : t,
            )
            .toList(),
      ),
      now,
    );
  }

  static Workspace upsertProject(Workspace state, TodoProject input) {
    final project = input.copyWith(title: input.title.trim());
    if (project.status == 'completed' &&
        state.tasks.any(
          (t) => t.projectId == project.id && t.status != 'done',
        )) {
      throw StateError('项目仍有未完成事项，请先处理后再结束');
    }
    final projects = state.projects
        .map((p) => p.id == project.id ? project : p)
        .toList();
    if (state.project(project.id) == null) projects.add(project);
    final nextRewards = state.rewards
        .map(
          (r) =>
              r.status == 'active' &&
                  r.targetKind == 'project' &&
                  r.targetId == project.id
              ? r.copyWith(targetTitle: project.title)
              : r,
        )
        .toList();
    final next = state.copyWith(projects: projects, rewards: nextRewards);
    validateWorkspace(next);
    return next;
  }

  static ({int completed, int total}) progress(Workspace state, String id) {
    final children = state.tasks.where((t) => t.parentId == id).toList();
    return (
      completed: children.where((t) => t.status == 'done').length,
      total: children.length,
    );
  }

  static ({String from, String through})? schedulePeriod(TodoTask task) {
    if (task.scheduledOn != null) {
      return (from: task.scheduledOn!, through: task.scheduledOn!);
    }
    if (task.startOn != null && task.dueOn != null) {
      return (from: task.startOn!, through: task.dueOn!);
    }
    return null;
  }

  static List<TodoTask> select(Workspace state, String view, String today) {
    final parents = state.tasks
        .map((t) => t.parentId)
        .whereType<String>()
        .toSet();
    final selected = state.tasks.where((task) {
      if (view == 'all') return true;
      if (parents.contains(task.id)) return false;
      if (view == 'done') return task.status == 'done';
      final period = schedulePeriod(task);
      if (view == 'today') {
        return period != null &&
            period.from.compareTo(today) <= 0 &&
            period.through.compareTo(today) >= 0;
      }
      if (task.status == 'done') return false;
      if (view == 'inbox') return period == null;
      if (view == 'future')
        return period != null && period.through.compareTo(today) > 0;
      if (view == 'overdue')
        return period != null && period.through.compareTo(today) < 0;
      throw ArgumentError.value(view, 'view');
    }).toList();
    // Keep insertion order as the final tie breaker, matching the Web's stable sort.
    final order = {
      for (var i = 0; i < state.tasks.length; i++) state.tasks[i].id: i,
    };
    selected.sort((a, b) {
      var result = (a.status == 'done' ? 1 : 0).compareTo(
        b.status == 'done' ? 1 : 0,
      );
      if (result == 0)
        result = (b.important ? 1 : 0).compareTo(a.important ? 1 : 0);
      if (result == 0)
        result = (schedulePeriod(a)?.from ?? '').compareTo(
          schedulePeriod(b)?.from ?? '',
        );
      return result == 0 ? order[a.id]!.compareTo(order[b.id]!) : result;
    });
    return selected;
  }
}
