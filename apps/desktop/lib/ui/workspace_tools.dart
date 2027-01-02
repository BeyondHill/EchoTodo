import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../i18n/app_locale.dart';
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
                  Text(
                    dtr('全局搜索', 'Quick Search', '全体検索', '전체 검색'),
                    style: Journal.heading(23),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: dtr('关闭搜索', 'Close search', '検索を閉じる', '검색 닫기'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('workspace-query'),
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: dtr(
                    '搜索任务、说明或项目',
                    'Search tasks, notes, or projects',
                    'タスク、メモ、プロジェクトを検索',
                    '할 일, 메모 또는 프로젝트 검색',
                  ),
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
                    ? dtr(
                        '包括已完成任务和归档项目。按 Enter 打开第一条结果。',
                        'Includes completed tasks and archived projects. Press Enter to open the first result.',
                        '完了タスクとアーカイブ済みプロジェクトも含みます。Enterで最初の結果を開きます。',
                        '완료된 할 일과 보관된 프로젝트도 포함됩니다. Enter를 눌러 첫 번째 결과를 엽니다.',
                      )
                    : count == 0
                    ? dtr(
                        '没有匹配的内容，试试更短的关键词。',
                        'No matches found. Try a shorter keyword.',
                        '一致する項目がありません。短いキーワードをお試しください。',
                        '일치하는 항목이 없습니다. 더 짧은 검색어를 입력해 보세요.',
                      )
                    : dtr(
                        '项目 · ${projects.length}      任务 · ${tasks.length}',
                        'Projects · ${projects.length}      Tasks · ${tasks.length}',
                        'プロジェクト · ${projects.length}      タスク · ${tasks.length}',
                        '프로젝트 · ${projects.length}      할 일 · ${tasks.length}',
                      ),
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
                          project.status == 'archived'
                              ? dtr('已归档', 'Archived', 'アーカイブ', '보관됨')
                              : dtr(
                                  '查看项目 →',
                                  'Open project →',
                                  'プロジェクトを開く →',
                                  '프로젝트 보기 →',
                                ),
                        ),
                        onTap: () => open(index),
                      );
                    }
                    final task = tasks[index - projects.length];
                    final project =
                        names[task.projectId] ??
                        dtr('个人待办', 'Personal', '個人タスク', '개인 할 일');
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
                        '$project · ${task.scheduledOn ?? task.startOn ?? dtr("未安排", "Unscheduled", "日程未定", "미배정")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        task.status == 'done'
                            ? dtr('已完成', 'Completed', '完了済み', '완료됨')
                            : task.status == 'doing'
                            ? dtr('进行中', 'In Progress', '進行中', '진행 중')
                            : dtr('待办', 'To Do', '未着手', '할 일'),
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
    final remaining = due.length == 1
        ? ''
        : dtr(
            ' · 另有 ${due.length - 1} 件',
            ' · +${due.length - 1} more',
            ' · 他 ${due.length - 1} 件',
            ' · 외 ${due.length - 1}개',
          );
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
                    '${dtr('任务提醒', 'Reminder', 'リマインダー', '알림')} · ${reminderLabel(task.reminderAt!)}$remaining',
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
            child: Text(dtr('10 分钟后', 'Snooze 10m', '10分後に再通知', '10분 뒤 다시')),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => _respond(task, false),
            child: Text(dtr('知道了', 'Got it', '確認', '확인')),
          ),
        ],
      ),
    );
  }
}
