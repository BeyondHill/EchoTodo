import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

class WorkspaceSearch extends StatefulWidget {
  final Workspace workspace;
  const WorkspaceSearch(this.workspace, {super.key});

  @override
  State<WorkspaceSearch> createState() => _WorkspaceSearchState();
}

class _WorkspaceSearchState extends State<WorkspaceSearch> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final result = searchWorkspace(widget.workspace, query);
    final projects = result.projects, tasks = result.tasks;
    final count = projects.length + tasks.length;
    final names = {for (final p in widget.workspace.projects) p.id: p.title};
    void open(int index) => Navigator.pop<Object>(
      context,
      index < projects.length
          ? projects[index]
          : tasks[index - projects.length],
    );
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 590, maxHeight: 530),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('全局搜索', style: Journal.heading(23)),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭搜索',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('workspace-query'),
                autofocus: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜索任务、说明、下一步或项目',
                ),
                onChanged: (text) => setState(() => query = text),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) {
                  if (count > 0) open(0);
                },
              ),
              const SizedBox(height: 12),
              Text(
                query.trim().isEmpty
                    ? '包括已完成任务和归档项目。按 Enter 打开第一条结果。'
                    : count == 0
                    ? '没有匹配的内容，试试更短的关键词。'
                    : '项目 · ${projects.length}      任务 · ${tasks.length}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Expanded(
                child: ListView.builder(
                  key: ValueKey(query),
                  itemCount: count,
                  itemBuilder: (context, index) {
                    if (index < projects.length) {
                      final project = projects[index];
                      return ListTile(
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(
                          project.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          project.status == 'archived' ? '已归档' : '查看项目 →',
                        ),
                        onTap: () => open(index),
                      );
                    }
                    final task = tasks[index - projects.length];
                    final project = names[task.projectId] ?? '个人待办';
                    return ListTile(
                      leading: Icon(
                        task.status == 'done'
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '$project · ${task.scheduledOn ?? task.startOn ?? "未安排"}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        task.status == 'done'
                            ? '已完成'
                            : task.status == 'doing'
                            ? '进行中'
                            : '待办',
                      ),
                      onTap: () => open(index),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TaskReminders extends StatefulWidget {
  final WorkspaceController controller;
  final ValueChanged<TodoTask> onEdit;
  const TaskReminders({
    super.key,
    required this.controller,
    required this.onEdit,
  });

  @override
  State<TaskReminders> createState() => _TaskRemindersState();
}

class _TaskRemindersState extends State<TaskReminders> {
  bool waiting = false;
  Future<void> _respond(TodoTask task, bool snooze) async {
    if (waiting) return;
    setState(() => waiting = true);
    try {
      final next = snooze
          ? DateTime.now().add(const Duration(minutes: 10))
          : null;
      await widget.controller.mutate(
        (state) => respondToReminder(state, task, next),
      );
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final due = dueReminders(controller.state.tasks, DateTime.now());
    if (due.isEmpty) return const SizedBox.shrink();
    final task = due.first;
    final busy =
        waiting ||
        controller.saving ||
        controller.loading ||
        controller.closing;
    final remaining = due.length == 1 ? '' : ' · 另有 ${due.length - 1} 件';
    return Container(
      key: const Key('task-reminder'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: context.palette.secondaryContainer,
        border: Border.all(
          color: context.palette.secondary.withValues(alpha: .2),
        ),
        borderRadius: Journal.corners,
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: busy ? null : () => widget.onEdit(task),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '任务提醒 · ${reminderLabel(task.reminderAt!)}$remaining',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.palette.onSecondaryContainer,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: busy ? null : () => _respond(task, true),
            child: const Text('10 分钟后'),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => _respond(task, false),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}
