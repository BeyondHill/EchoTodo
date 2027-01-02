import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/projects.dart';
import '../domain/workspace_rules.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'echo_card_dialog.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

Map<String, String> get projectStatusLabels => {
  'active': dtr('进行中', 'Active', '進行中', '진행 중'),
  'paused': dtr('暂歇', 'Paused', '一時休止', '일시중지'),
  'completed': dtr('已完成', 'Completed', '完了', '완료'),
  'archived': dtr('已归档', 'Archived', 'アーカイブ', '보관됨'),
};

class AccentStripCard extends StatelessWidget {
  final Color accent;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Widget child;

  const AccentStripCard({
    super.key,
    required this.accent,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accent, width: 4)),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class ProjectOverviewStrip extends StatelessWidget {
  final WorkspaceController controller;
  final TodoProject project;
  final String today;

  const ProjectOverviewStrip({
    super.key,
    required this.controller,
    required this.project,
    required this.today,
  });

  void _openEchoCard(BuildContext context, ProjectHealthSummary health) {
    final statusName =
        projectStatusLabels[project.status] ??
        dtr('进行中', 'Active', '進行中', '진행 중');
    showJournalDialog<void>(
      context: context,
      reduceMotion: controller.state.settings.reduceMotion,
      builder: (_) => EchoCardDialog(
        badge: dtr(
          '项目回响 · $statusName',
          'Project Echo · $statusName',
          'プロジェクトの響き · $statusName',
          '프로젝트 울림 · $statusName',
        ),
        title: project.title,
        subtitle: project.notes.trim().isNotEmpty
            ? project.notes.trim()
            : (project.description.trim().isNotEmpty
                ? project.description.trim()
                : dtr(
                    '把大目标拆成小步骤，一步一步听见回响。',
                    'Break big goals into small steps, and hear every echo along the way.',
                    '大きな目標を小さな一歩に分け、一つずつ響きを聴こう。',
                    '큰 목표를 작은 걸음으로 나누어 한 걸음씩 울림을 들어보세요.',
                  )),
        metrics: [
          EchoCardMetric(
            dtr('任务完成', 'Tasks Done', '完了タスク', '완료한 할 일'),
            '${health.done} / ${health.total}',
          ),
          EchoCardMetric(
            dtr('完成阶段', 'Stages Done', '完了フェーズ', '완료 단계'),
            '${health.stagesDone} / ${health.stagesTotal}',
          ),
          EchoCardMetric(
            dtr('累计专注', 'Focus Time', '累計集中', '누적 집중'),
            dtr(
              '${health.focusMinutes} 分钟',
              '${health.focusMinutes} min',
              '${health.focusMinutes} 分',
              '${health.focusMinutes}분',
            ),
          ),
        ],
        footerDate: project.dueOn != null
            ? dtr(
                '目标截止 ${project.dueOn} · 记录于 $today',
                'Target due ${project.dueOn} · Recorded $today',
                '目標期限 ${project.dueOn} · 記録日 $today',
                '목표 마감 ${project.dueOn} · 기록일 $today',
              )
            : today,
        fileStem: 'echotodo-project-$today',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final accent = Color(projectColorHex(project.color));
    final health = projectHealthSummary(
      controller.state,
      project,
      today,
      focusRecords: controller.focus.state.records,
    );
    final dueText =
        health.daysRemaining == null ||
            project.status == 'completed' ||
            project.status == 'archived'
        ? null
        : health.daysRemaining! < 0
        ? dtr(
            '已逾期 ${health.daysRemaining!.abs()} 天',
            '${health.daysRemaining!.abs()}d overdue',
            '${health.daysRemaining!.abs()}日超過',
            '${health.daysRemaining!.abs()}일 지남',
          )
        : health.daysRemaining == 0
        ? dtr('今天截止', 'Due today', '今日が期限', '오늘 마감')
        : dtr(
            '剩 ${health.daysRemaining} 天',
            '${health.daysRemaining}d left',
            '残り ${health.daysRemaining} 日',
            '${health.daysRemaining}일 남음',
          );

    return AccentStripCard(
      accent: accent,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  projectStatusLabels[project.status] ??
                      dtr('进行中', 'Active', '進行中', '진행 중'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
              Text(
                dtr(
                  '${health.done} / ${health.total} 件完成',
                  '${health.done} / ${health.total} done',
                  '${health.done} / ${health.total} 件完了',
                  '${health.done} / ${health.total}개 완료',
                ),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              if (health.stagesTotal > 0)
                Text(
                  dtr(
                    '${health.stagesDone}/${health.stagesTotal} 阶段',
                    '${health.stagesDone}/${health.stagesTotal} stages',
                    '${health.stagesDone}/${health.stagesTotal} フェーズ',
                    '${health.stagesDone}/${health.stagesTotal} 단계',
                  ),
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (health.focusMinutes > 0)
                Text(
                  dtr(
                    '专注 ${health.focusMinutes} 分钟',
                    '${health.focusMinutes}m focused',
                    '集中 ${health.focusMinutes} 分',
                    '집중 ${health.focusMinutes}분',
                  ),
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (health.overdue > 0)
                Text(
                  dtr(
                    '${health.overdue} 逾期',
                    '${health.overdue} overdue',
                    '期限超過 ${health.overdue}',
                    '${health.overdue}개 지연',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFC06A4B),
                  ),
                )
              else if (health.dueThisWeek > 0)
                Text(
                  dtr(
                    '本周到期 ${health.dueThisWeek}',
                    '${health.dueThisWeek} due this week',
                    '今週期限 ${health.dueThisWeek}',
                    '이번 주 마감 ${health.dueThisWeek}',
                  ),
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (project.startOn != null || project.dueOn != null)
                Text(
                  '${project.startOn ?? dtr('未定', 'TBD', '未定', '미정')} → ${project.dueOn ?? dtr('未定', 'TBD', '未定', '미정')}',
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (dueText != null)
                Text(
                  dueText,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: health.daysRemaining! < 0
                        ? const Color(0xFFC06A4B)
                        : colors.primary,
                  ),
                ),
              TextButton.icon(
                key: const Key('project-echo-card-btn'),
                onPressed: () => _openEchoCard(context, health),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.auto_awesome_outlined, size: 15),
                label: Text(
                  dtr('生成纪念卡 PNG', 'Echo Card PNG', '記念カード PNG', '기념 카드 PNG'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          JournalProgress(value: health.ratio),
        ],
      ),
    );
  }
}

class ProjectKanbanBoard extends StatelessWidget {
  final WorkspaceController controller;
  final TodoProject project;
  final String today;
  final bool busy;
  final ValueChanged<TodoTask> onEditTask;
  final VoidCallback onAddTask;

  const ProjectKanbanBoard({
    super.key,
    required this.controller,
    required this.project,
    required this.today,
    required this.busy,
    required this.onEditTask,
    required this.onAddTask,
  });

  Future<void> _moveStatus(TodoTask task, String targetStatus) async {
    if (busy || task.status == targetStatus) return;
    final now = DateTime.now();
    await controller.mutate((state) {
      if (targetStatus == 'done') {
        return WorkspaceRules.complete(state, task.id, true, now);
      }
      var next = state;
      if (task.status == 'done') {
        next = WorkspaceRules.complete(next, task.id, false, now);
      }
      if (targetStatus == 'doing') {
        final cur = next.task(task.id);
        if (cur != null) {
          next = WorkspaceRules.upsertTask(
            next,
            cur.copyWith(status: 'doing', completedAt: null),
            now,
          );
        }
      } else {
        final cur = next.task(task.id);
        if (cur != null && cur.status != 'todo') {
          next = WorkspaceRules.upsertTask(
            next,
            cur.copyWith(status: 'todo', completedAt: null),
            now,
          );
        }
      }
      return next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cols = projectKanbanColumns(controller.state.tasks, project.id);
    final stageNames = {
      for (final t in controller.state.tasks)
        if (t.kind == 'stage') t.id: t.title,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 740;
        final colWidgets = [
          _KanbanColumn(
            status: 'todo',
            title: dtr('待办', 'To Do', '未着手', '할 일'),
            dotColor: context.muted,
            tasks: cols.todo,
            stageNames: stageNames,
            today: today,
            busy: busy,
            onMove: _moveStatus,
            onEdit: onEditTask,
            onAdd: onAddTask,
          ),
          _KanbanColumn(
            status: 'doing',
            title: dtr('进行中', 'In Progress', '進行中', '진행 중'),
            dotColor: context.palette.primary,
            tasks: cols.doing,
            stageNames: stageNames,
            today: today,
            busy: busy,
            onMove: _moveStatus,
            onEdit: onEditTask,
            onAdd: onAddTask,
          ),
          _KanbanColumn(
            status: 'done',
            title: dtr('已完成', 'Completed', '完了済み', '완료됨'),
            dotColor: const Color(0xFF5D8768),
            tasks: cols.done,
            stageNames: stageNames,
            today: today,
            busy: busy,
            onMove: _moveStatus,
            onEdit: onEditTask,
          ),
        ];
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final w in colWidgets) ...[w, const SizedBox(height: 12)],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: colWidgets[0]),
            const SizedBox(width: 12),
            Expanded(child: colWidgets[1]),
            const SizedBox(width: 12),
            Expanded(child: colWidgets[2]),
          ],
        );
      },
    );
  }
}

class _KanbanColumn extends StatelessWidget {
  final String status;
  final String title;
  final Color dotColor;
  final List<TodoTask> tasks;
  final Map<String, String> stageNames;
  final String today;
  final bool busy;
  final void Function(TodoTask task, String status) onMove;
  final ValueChanged<TodoTask> onEdit;
  final VoidCallback? onAdd;

  const _KanbanColumn({
    required this.status,
    required this.title,
    required this.dotColor,
    required this.tasks,
    required this.stageNames,
    required this.today,
    required this.busy,
    required this.onMove,
    required this.onEdit,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return DragTarget<TodoTask>(
      onWillAcceptWithDetails: (details) => !busy && details.data.status != status,
      onAcceptWithDetails: (details) => onMove(details.data, status),
      builder: (context, candidates, _) {
        final activeDrop = candidates.isNotEmpty;
        return Container(
          key: Key('project-kanban-$status'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: activeDrop
                ? colors.primaryContainer.withValues(alpha: 0.35)
                : colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: activeDrop ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${tasks.length}',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                  const Spacer(),
                  if (onAdd != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: dtr('添加任务', 'Add task', 'タスクを追加', '할 일 추가'),
                      onPressed: busy ? null : onAdd,
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    dtr('暂无任务', 'No tasks', 'タスクなし', '할 일 없음'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: context.muted),
                  ),
                )
              else
                for (final task in tasks) ...[
                  _buildCard(context, task),
                  const SizedBox(height: 8),
                ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, TodoTask task) {
    final colors = context.palette;
    final overdue =
        task.status != 'done' &&
        task.dueOn != null &&
        task.dueOn!.compareTo(today) < 0;
    final stageName = task.parentId != null ? stageNames[task.parentId] : null;
    final dragFeedback = Material(
      elevation: 8,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: colors.primary, width: 1.4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.drag_indicator_rounded, size: 16, color: colors.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: overdue
              ? const Color(0xFFC06A4B).withValues(alpha: 0.55)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => onEdit(task),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '${task.important ? '★ ' : ''}${task.title}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        decoration: task.status == 'done'
                            ? TextDecoration.lineThrough
                            : null,
                        color: task.status == 'done'
                            ? context.muted
                            : colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Draggable<TodoTask>(
                data: task,
                maxSimultaneousDrags: busy ? 0 : 1,
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: dragFeedback,
                child: Tooltip(
                  message: dtr(
                    '拖到其他列',
                    'Drag to another column',
                    '他の列へドラッグ',
                    '다른 열로 이동',
                  ),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 16,
                        color: context.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (stageName != null || task.dueOn != null) ...[
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (stageName != null)
                  _chip(stageName, context.muted, colors.surface),
                if (task.dueOn != null)
                  _chip(
                    overdue
                        ? dtr(
                            '逾期 ${task.dueOn!.substring(5)}',
                            'Overdue ${task.dueOn!.substring(5)}',
                            '超過 ${task.dueOn!.substring(5)}',
                            '지연 ${task.dueOn!.substring(5)}',
                          )
                        : dtr(
                            '截止 ${task.dueOn!.substring(5)}',
                            'Due ${task.dueOn!.substring(5)}',
                            '期限 ${task.dueOn!.substring(5)}',
                            '마감 ${task.dueOn!.substring(5)}',
                          ),
                    overdue ? const Color(0xFFC06A4B) : context.muted,
                    colors.surface,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (status != 'todo')
                _moveBtn(
                  dtr('待办', 'To Do', '未着手', '할 일'),
                  () => onMove(task, 'todo'),
                  colors,
                ),
              if (status != 'doing')
                _moveBtn(
                  dtr('进行中', 'In Progress', '進行中', '진행 중'),
                  () => onMove(task, 'doing'),
                  colors,
                ),
              if (status != 'done')
                _moveBtn(
                  dtr('完成 ✓', 'Done ✓', '完了 ✓', '완료 ✓'),
                  () => onMove(task, 'done'),
                  colors,
                  primary: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(label, style: TextStyle(fontSize: 11, color: fg)),
  );

  Widget _moveBtn(
    String label,
    VoidCallback onTap,
    ColorScheme colors, {
    bool primary = false,
  }) => InkWell(
    borderRadius: BorderRadius.circular(7),
    onTap: busy ? null : onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: primary ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: primary
              ? colors.primary.withValues(alpha: 0.4)
              : colors.outlineVariant,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: primary ? FontWeight.w600 : FontWeight.normal,
          color: primary ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

class ProjectRoadmapView extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject project;
  final String today;
  final bool busy;
  final ValueChanged<TodoTask> onEditTask;

  const ProjectRoadmapView({
    super.key,
    required this.controller,
    required this.project,
    required this.today,
    required this.busy,
    required this.onEditTask,
  });

  @override
  State<ProjectRoadmapView> createState() => _ProjectRoadmapViewState();
}

class _ProjectRoadmapViewState extends State<ProjectRoadmapView> {
  final _newStageCtrl = TextEditingController();
  final _stepCtrls = <String, TextEditingController>{};

  @override
  void dispose() {
    _newStageCtrl.dispose();
    for (final c in _stepCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrlFor(String stageId) =>
      _stepCtrls.putIfAbsent(stageId, TextEditingController.new);

  Future<void> _addStage() async {
    final title = _newStageCtrl.text.trim();
    if (title.isEmpty || widget.busy || widget.project.status == 'completed') {
      return;
    }
    final ok = await widget.controller.mutate(
      (s) => WorkspaceRules.upsertTask(
        s,
        TodoTask(
          id: newId(),
          title: title,
          kind: 'stage',
          projectId: widget.project.id,
        ),
        DateTime.now(),
      ),
    );
    if (ok && mounted) _newStageCtrl.clear();
  }

  Future<void> _addStep(TodoTask stage) async {
    final ctrl = _ctrlFor(stage.id);
    final title = ctrl.text.trim();
    if (title.isEmpty || widget.busy || widget.project.status == 'completed') {
      return;
    }
    final ok = await widget.controller.mutate(
      (s) => WorkspaceRules.upsertTask(
        s,
        TodoTask(
          id: newId(),
          title: title,
          kind: 'task',
          category: stage.category,
          projectId: widget.project.id,
          parentId: stage.id,
        ),
        DateTime.now(),
      ),
    );
    if (ok && mounted) ctrl.clear();
  }

  Future<void> _toggleTask(TodoTask task) async {
    if (widget.busy) return;
    await widget.controller.mutate(
      (s) => WorkspaceRules.complete(
        s,
        task.id,
        task.status != 'done',
        DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final accent = Color(projectColorHex(widget.project.color));
    final data = projectRoadmap(widget.controller.state, widget.project, widget.today);
    final completedProject = widget.project.status == 'completed';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.rangeStart != null && data.rangeEnd != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Text(
                  dtr(
                    '时间轴：${data.rangeStart}',
                    'Timeline: ${data.rangeStart}',
                    'タイムライン：${data.rangeStart}',
                    '타임라인: ${data.rangeStart}',
                  ),
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                Expanded(
                  child: Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: colors.outlineVariant,
                  ),
                ),
                Text(
                  data.rangeEnd!,
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
              ],
            ),
          ),
        if (data.stages.isEmpty && data.looseTasks.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              dtr(
                '还没有规划阶段。可以在下方新建第一个阶段，把大目标拆成清晰的小步骤。',
                'No stages planned yet. Add your first stage below to break your goal into clear steps.',
                'まだフェーズがありません。下から最初のフェーズを追加して、目標を小さなステップに分けましょう。',
                '아직 계획된 단계가 없습니다. 아래에서 첫 단계를 만들어 큰 목표를 작은 단계로 나누어 보세요.',
              ),
              style: TextStyle(color: context.muted),
            ),
          ),
        for (var i = 0; i < data.stages.length; i++) ...[
          _buildStageCard(context, data.stages[i], i + 1, accent, completedProject),
          const SizedBox(height: 12),
        ],
        if (data.looseTasks.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dtr(
                    '未归入阶段的任务（${data.looseTasks.length}）',
                    'Unstaged Tasks (${data.looseTasks.length})',
                    'フェーズ未設定のタスク（${data.looseTasks.length}）',
                    '단계 미지정 할 일 (${data.looseTasks.length})',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                for (final t in data.looseTasks) _stepRow(context, t),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (!completedProject)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('roadmap-new-stage'),
                    controller: _newStageCtrl,
                    enabled: !widget.busy,
                    decoration: InputDecoration(
                      hintText: dtr(
                        '新增一个项目阶段（例如：第一阶段 · 需求梳理）…',
                        'Add a project stage (e.g., Phase 1 · Discovery)…',
                        '新しいフェーズを追加（例：フェーズ1・要件整理）…',
                        '새 프로젝트 단계 추가 (예: 1단계 · 요구사항 정리)…',
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addStage(),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: widget.busy ? null : _addStage,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(
                    dtr('新建阶段', 'Add Stage', 'フェーズを追加', '단계 추가'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStageCard(
    BuildContext context,
    RoadmapStageItem item,
    int index,
    Color accent,
    bool completedProject,
  ) {
    final ctrl = _ctrlFor(item.stage.id);
    return AccentStripCard(
      accent: item.overdue ? const Color(0xFFC06A4B) : accent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  dtr('阶段 $index', 'Stage $index', 'フェーズ $index', '$index단계'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => widget.onEditTask(item.stage),
                  child: Text(
                    item.stage.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (item.overdue)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    dtr('已逾期', 'Overdue', '期限超過', '기한 지남'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFC06A4B),
                    ),
                  ),
                ),
              if (item.startOn != null || item.dueOn != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    '${item.startOn ?? dtr('未定', 'TBD', '未定', '미정')} → ${item.dueOn ?? dtr('未定', 'TBD', '未定', '미정')}',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ),
              Text(
                item.total > 0
                    ? '${item.completed} / ${item.total}'
                    : (item.stage.status == 'done'
                          ? dtr('已完成', 'Done', '完了', '완료')
                          : dtr('待拆解', 'To plan', '未分解', '세부 계획 필요')),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          JournalProgress(value: item.ratio),
          if (item.children.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final child in item.children) _stepRow(context, child),
          ],
          if (!completedProject) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    enabled: !widget.busy,
                    decoration: InputDecoration(
                      hintText: dtr(
                        '在此阶段下添加一个步骤，回车保存…',
                        'Add a step under this stage, press Enter…',
                        'このフェーズにステップを追加してEnter…',
                        '이 단계에 세부 할 일을 입력하고 Enter…',
                      ),
                      isDense: true,
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _addStep(item.stage),
                  ),
                ),
                TextButton(
                  onPressed: widget.busy ? null : () => _addStep(item.stage),
                  child: Text(
                    dtr('＋ 添加步骤', '＋ Add Step', '＋ ステップ追加', '＋ 단계 할 일 추가'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepRow(BuildContext context, TodoTask task) {
    final overdue =
        task.status != 'done' &&
        task.dueOn != null &&
        task.dueOn!.compareTo(widget.today) < 0;
    return Row(
      children: [
        Checkbox(
          visualDensity: VisualDensity.compact,
          value: task.status == 'done',
          onChanged: widget.busy ? null : (_) => _toggleTask(task),
        ),
        Expanded(
          child: InkWell(
            onTap: () => widget.onEditTask(task),
            child: Text(
              task.title,
              style: TextStyle(
                fontSize: 13.5,
                decoration: task.status == 'done'
                    ? TextDecoration.lineThrough
                    : null,
                color: task.status == 'done'
                    ? context.muted
                    : context.palette.onSurface,
              ),
            ),
          ),
        ),
        if (task.status == 'doing')
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              dtr('进行中', 'In Progress', '進行中', '진행 중'),
              style: TextStyle(
                fontSize: 11.5,
                color: context.palette.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (task.dueOn != null)
          Text(
            task.dueOn!.substring(5),
            style: TextStyle(
              fontSize: 11.5,
              color: overdue ? const Color(0xFFC06A4B) : context.muted,
            ),
          ),
      ],
    );
  }
}

class ProjectNotesCard extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject project;

  const ProjectNotesCard({
    super.key,
    required this.controller,
    required this.project,
  });

  @override
  State<ProjectNotesCard> createState() => _ProjectNotesCardState();
}

class _ProjectNotesCardState extends State<ProjectNotesCard> {
  late final TextEditingController _ctrl;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.project.notes);
  }

  @override
  void didUpdateWidget(covariant ProjectNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.id != widget.project.id ||
        (!_dirty && oldWidget.project.notes != widget.project.notes)) {
      _ctrl.text = widget.project.notes;
      _dirty = false;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await widget.controller.mutate(
      (s) => WorkspaceRules.upsertProject(
        s,
        widget.project.copyWith(notes: _ctrl.text),
      ),
    );
    if (ok && mounted) setState(() => _dirty = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final busy = widget.controller.saving || widget.controller.closing;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dtr(
                    '项目备忘 & 结项复盘',
                    'Project Notes & Retrospective',
                    'プロジェクトメモ・振り返り',
                    '프로젝트 메모 & 회고',
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: busy || !_dirty ? null : _save,
                child: Text(
                  dtr('保存备忘', 'Save Notes', 'メモを保存', '메모 저장'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            enabled: !busy,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: dtr(
                '随时记录项目背景、里程碑总结、参考资料或结项心得…',
                'Jot down background context, milestone notes, links, or retrospective thoughts…',
                '背景やマイルストーンのまとめ、参考リンク、振り返りを自由に記録…',
                '프로젝트 배경, 마일스톤 정리, 참고 자료나 회고를 자유롭게 기록하세요…',
              ),
            ),
            onChanged: (v) {
              final changed = v != widget.project.notes;
              if (changed != _dirty) setState(() => _dirty = changed);
            },
          ),
        ],
      ),
    );
  }
}

class InviteCollaborateDialog extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject project;
  final String today;
  final VoidCallback onOpenAccount;
  final void Function(String teamId, String projectId) onOpenTeamProject;

  const InviteCollaborateDialog({
    super.key,
    required this.controller,
    required this.project,
    required this.today,
    required this.onOpenAccount,
    required this.onOpenTeamProject,
  });

  @override
  State<InviteCollaborateDialog> createState() =>
      _InviteCollaborateDialogState();
}

class _InviteCollaborateDialogState extends State<InviteCollaborateDialog> {
  String _targetTeamId = '__new__';
  bool _archiveLocal = false;
  bool _copied = false;
  String? _error;
  ({String teamId, String projectId, String inviteCode, String teamName})?
  _result;

  @override
  void initState() {
    super.initState();
    if (widget.controller.isLoggedIn && widget.controller.teams.teams.isEmpty) {
      Future.microtask(() => widget.controller.teams.refreshAll(widget.today));
    }
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final allTasks = widget.controller.state.tasks
        .where((t) => t.projectId == widget.project.id)
        .toList();
    final stageNames = {
      for (final t in allTasks)
        if (t.kind == 'stage') t.id: t.title,
    };
    final actionable = actionableProjectTasks(
      widget.controller.state.tasks,
      widget.project.id,
    ).take(100);
    final initialTasks = [
      for (final t in actionable)
        {
          'title': t.title,
          'stageTitle': t.parentId != null ? (stageNames[t.parentId] ?? '') : '',
          'status': t.status,
          if (t.dueOn != null) 'dueOn': t.dueOn,
        },
    ];
    final created = await widget.controller.teams.launchCollaborativeProject(
      existingTeamId: _targetTeamId == '__new__' ? null : _targetTeamId,
      newTeamName: widget.project.title,
      title: widget.project.title,
      description: widget.project.description,
      color: widget.project.color,
      startOn: widget.project.startOn,
      dueOn: widget.project.dueOn,
      notes: widget.project.notes,
      initialTasks: initialTasks,
      day: widget.today,
    );
    if (!mounted) return;
    if (created == null) {
      setState(
        () => _error =
            widget.controller.teams.error ??
            dtr(
              '转为协作项目失败',
              'Failed to convert to collaborative project',
              '共同プロジェクトへの変換に失敗しました',
              '협업 프로젝트 전환에 실패했습니다',
            ),
      );
      return;
    }
    if (_archiveLocal && widget.project.status != 'archived') {
      await widget.controller.mutate(
        (s) => WorkspaceRules.upsertProject(
          s,
          widget.project.copyWith(status: 'archived'),
        ),
      );
    }
    if (!mounted) return;
    setState(() => _result = created);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller.teams, appLangNotifier]),
      builder: (context, _) {
        final colors = context.palette;
        final busy = widget.controller.teams.busy || widget.controller.saving;
        if (!widget.controller.isLoggedIn) {
          return AlertDialog(
            title: Text(
              dtr(
                '邀请别人一起做',
                'Invite Collaborators',
                'メンバーを招待して共同作業',
                '함께할 멤버 초대',
              ),
              style: Journal.heading(22),
            ),
            content: SizedBox(
              width: 420,
              child: Text(
                dtr(
                  '邀请朋友协作需要先登录云端账号，登录后会生成 6 位邀请码供朋友加入。',
                  'Please sign in to your cloud account to collaborate. Once signed in, you’ll get a 6-digit invite code to share.',
                  '共同作業に招待するにはクラウドアカウントへのログインが必要です。ログイン後に6桁の招待コードを発行できます。',
                  '친구를 협업에 초대하려면 먼저 클라우드 계정에 로그인해야 합니다. 로그인 후 6자리 초대 코드가 생성됩니다.',
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(dtr('稍后再说', 'Later', 'あとで', '나중에')),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenAccount();
                },
                child: Text(dtr('前往登录', 'Sign In', 'ログインへ', '로그인하기')),
              ),
            ],
          );
        }

        if (_result != null) {
          final res = _result!;
          return AlertDialog(
            title: Text(
              dtr(
                '✨ 邀请朋友加入协作',
                '✨ Invite Friends to Collaborate',
                '✨ メンバーを共同作業に招待',
                '✨ 협업에 친구 초대하기',
              ),
              style: Journal.heading(22),
            ),
            content: SizedBox(
              width: 450,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    dtr(
                      '已将「${widget.project.title}」同步到协作组「${res.teamName}」。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务与推进看板！',
                      'Synced “${widget.project.title}” to squad “${res.teamName}”. Share the 6-digit invite code below so friends can join via “Squads → Join with Invite Code”!',
                      '「${widget.project.title}」を小隊「${res.teamName}」に同期しました。下の6桁の招待コードを共有すると、「小隊チーム → 招待コードで参加」から一緒に進められます！',
                      '「${widget.project.title}」 프로젝트를 소대 「${res.teamName}」에 동기화했습니다. 아래 6자리 초대 코드를 공유하면 「소대(팀) → 초대 코드로 참여」에서 함께할 수 있어요!',
                    ),
                    style: TextStyle(fontSize: 13.5, color: context.muted),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.primary),
                    ),
                    child: Column(
                      children: [
                        Text(
                          dtr(
                            '6 位协作邀请码',
                            '6-Digit Invite Code',
                            '6桁の招待コード',
                            '6자리 협업 초대 코드',
                          ),
                          style: TextStyle(fontSize: 12, color: context.muted),
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          res.inviteCode,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 6,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: res.inviteCode),
                            );
                            if (!mounted) return;
                            setState(() => _copied = true);
                          },
                          icon: Icon(
                            _copied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _copied
                                ? dtr('已复制 ✓', 'Copied ✓', 'コピー済み ✓', '복사됨 ✓')
                                : dtr(
                                    '复制邀请码',
                                    'Copy Code',
                                    '招待コードをコピー',
                                    '초대 코드 복사',
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(dtr('留在当前页', 'Stay Here', 'このまま残る', '현재 페이지 유지')),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenTeamProject(res.teamId, res.projectId);
                },
                child: Text(
                  dtr(
                    '进入多人协作看板 →',
                    'Open Squad Board →',
                    '共同ボードを開く →',
                    '협업 보드로 이동 →',
                  ),
                ),
              ),
            ],
          );
        }

        final options = <JournalOption<String>>[
          JournalOption(
            '__new__',
            dtr(
              '＋ 自动新建同名协作组「${widget.project.title}」（推荐）',
              '＋ Auto-create squad “${widget.project.title}” (Recommended)',
              '＋ 同名の小隊「${widget.project.title}」を自動作成（推奨）',
              '＋ 같은 이름의 소대 「${widget.project.title}」 자동 생성 (추천)',
            ),
          ),
          for (final t in widget.controller.teams.teams)
            JournalOption(
              t.id,
              dtr(
                '放入已有小队：${t.name}（${t.memberCount}人）',
                'Add to existing squad: ${t.name} (${t.memberCount} members)',
                '既存の小隊に追加：${t.name}（${t.memberCount}人）',
                '기존 소대에 추가: ${t.name} (${t.memberCount}명)',
              ),
            ),
        ];

        return AlertDialog(
          title: Text(
            dtr(
              '邀请别人一起做',
              'Invite Collaborators',
              'メンバーを招待して共同作業',
              '함께할 멤버 초대',
            ),
            style: Journal.heading(22),
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dtr(
                    '会把「${widget.project.title}」以及当前所有阶段、任务和完成状态一键同步为多人协作项目，并生成 6 位邀请码。',
                    'Syncs “${widget.project.title}” along with all stages, tasks, and completion status into a collaborative squad project with a 6-digit invite code.',
                    '「${widget.project.title}」の全フェーズ・タスク・完了状態を共同プロジェクトとして同期し、6桁の招待コードを発行します。',
                    '「${widget.project.title}」의 모든 단계, 할 일, 완료 상태를 협업 프로젝트로 동기화하고 6자리 초대 코드를 생성합니다.',
                  ),
                  style: TextStyle(fontSize: 13.5, color: context.muted),
                ),
                const SizedBox(height: 16),
                JournalSelect<String>(
                  label: dtr(
                    '放到哪个协作组？',
                    'Which squad?',
                    'どの小隊に追加しますか？',
                    '어느 소대에 추가할까요?',
                  ),
                  value: options.any((o) => o.value == _targetTeamId)
                      ? _targetTeamId
                      : '__new__',
                  options: options,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _targetTeamId = v),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _archiveLocal,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _archiveLocal = v ?? false),
                  title: Text(
                    dtr(
                      '转为多人协作后，归档当前个人副本（避免两边重复）',
                      'Archive this personal copy after syncing (avoids duplicates)',
                      '共同プロジェクト化後に個人用コピーをアーカイブする（重複防止）',
                      '협업 전환 후 현재 개인 사본 보관하기 (중복 방지)',
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error!, style: TextStyle(color: colors.error)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
            ),
            FilledButton(
              onPressed: busy ? null : _start,
              child: Text(
                busy
                    ? dtr('正在创建…', 'Creating…', '作成中…', '생성 중…')
                    : dtr(
                        '开启多人协作并生成邀请码',
                        'Start Collaboration & Get Code',
                        '共同作業を開始して招待コードを発行',
                        '협업 시작 및 초대 코드 발급',
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
