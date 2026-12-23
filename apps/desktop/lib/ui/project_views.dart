import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/projects.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'echo_card_dialog.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';

const projectStatusLabels = {
  'active': '进行中',
  'paused': '暂歇',
  'completed': '已完成',
  'archived': '已归档',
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
    final statusName = projectStatusLabels[project.status] ?? '进行中';
    showJournalDialog<void>(
      context: context,
      reduceMotion: controller.state.settings.reduceMotion,
      builder: (_) => EchoCardDialog(
        badge: '项目回响 · $statusName',
        title: project.title,
        subtitle: project.notes.trim().isNotEmpty
            ? project.notes.trim()
            : (project.description.trim().isNotEmpty
                ? project.description.trim()
                : '把大目标拆成小步骤，一步一步听见回响。'),
        metrics: [
          EchoCardMetric('任务完成', '${health.done} / ${health.total}'),
          EchoCardMetric('完成阶段', '${health.stagesDone} / ${health.stagesTotal}'),
          EchoCardMetric('累计专注', '${health.focusMinutes} 分钟'),
        ],
        footerDate: project.dueOn != null
            ? '目标截止 ${project.dueOn} · 记录于 $today'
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
        ? '已逾期 ${health.daysRemaining!.abs()} 天'
        : health.daysRemaining == 0
        ? '今天截止'
        : '剩 ${health.daysRemaining} 天';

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
                  projectStatusLabels[project.status] ?? '进行中',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
              Text(
                '${health.done} / ${health.total} 件完成',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              if (health.stagesTotal > 0)
                Text(
                  '${health.stagesDone}/${health.stagesTotal} 阶段',
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (health.focusMinutes > 0)
                Text(
                  '专注 ${health.focusMinutes} 分钟',
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (health.overdue > 0)
                Text(
                  '${health.overdue} 逾期',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFC06A4B),
                  ),
                )
              else if (health.dueThisWeek > 0)
                Text(
                  '本周到期 ${health.dueThisWeek}',
                  style: TextStyle(fontSize: 12.5, color: context.muted),
                ),
              if (project.startOn != null || project.dueOn != null)
                Text(
                  '${project.startOn ?? '未定'} → ${project.dueOn ?? '未定'}',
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
                label: const Text('生成纪念卡 PNG'),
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
            title: '待办',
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
            title: '进行中',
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
            title: '已完成',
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
                      tooltip: '添加任务',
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
                    '暂无任务',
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
                  message: '拖到其他列',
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
                        ? '逾期 ${task.dueOn!.substring(5)}'
                        : '截止 ${task.dueOn!.substring(5)}',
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
                _moveBtn('待办', () => onMove(task, 'todo'), colors),
              if (status != 'doing')
                _moveBtn('进行中', () => onMove(task, 'doing'), colors),
              if (status != 'done')
                _moveBtn(
                  '完成 ✓',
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
                  '时间轴：${data.rangeStart}',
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
              '还没有规划阶段。可以在下方新建第一个阶段，把大目标拆成清晰的小步骤。',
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
                  '未归入阶段的任务（${data.looseTasks.length}）',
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
                    decoration: const InputDecoration(
                      hintText: '新增一个项目阶段（例如：第一阶段 · 需求梳理）…',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addStage(),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: widget.busy ? null : _addStage,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('新建阶段'),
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
                  '阶段 $index',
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
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Text(
                    '已逾期',
                    style: TextStyle(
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
                    '${item.startOn ?? '未定'} → ${item.dueOn ?? '未定'}',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ),
              Text(
                item.total > 0
                    ? '${item.completed} / ${item.total}'
                    : (item.stage.status == 'done' ? '已完成' : '待拆解'),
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
                    decoration: const InputDecoration(
                      hintText: '在此阶段下添加一个步骤，回车保存…',
                      isDense: true,
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _addStep(item.stage),
                  ),
                ),
                TextButton(
                  onPressed: widget.busy ? null : () => _addStep(item.stage),
                  child: const Text('＋ 添加步骤'),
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
              '进行中',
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
              const Expanded(
                child: Text(
                  '项目备忘 & 结项复盘',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton(
                onPressed: busy || !_dirty ? null : _save,
                child: const Text('保存备忘'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            enabled: !busy,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '随时记录项目背景、里程碑总结、参考资料或结项心得…',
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
        () => _error = widget.controller.teams.error ?? '转为协作项目失败',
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
      listenable: widget.controller.teams,
      builder: (context, _) {
        final colors = context.palette;
        final busy = widget.controller.teams.busy || widget.controller.saving;
        if (!widget.controller.isLoggedIn) {
          return AlertDialog(
            title: Text('邀请别人一起做', style: Journal.heading(22)),
            content: const SizedBox(
              width: 420,
              child: Text('邀请朋友协作需要先登录云端账号，登录后会生成 6 位邀请码供朋友加入。'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('稍后再说'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenAccount();
                },
                child: const Text('前往登录'),
              ),
            ],
          );
        }

        if (_result != null) {
          final res = _result!;
          return AlertDialog(
            title: Text('✨ 邀请朋友加入协作', style: Journal.heading(22)),
            content: SizedBox(
              width: 450,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '已将「${widget.project.title}」同步到协作组「${res.teamName}」。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务与推进看板！',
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
                          '6 位协作邀请码',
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
                          label: Text(_copied ? '已复制 ✓' : '复制邀请码'),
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
                child: const Text('留在当前页'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenTeamProject(res.teamId, res.projectId);
                },
                child: const Text('进入多人协作看板 →'),
              ),
            ],
          );
        }

        final options = <JournalOption<String>>[
          JournalOption(
            '__new__',
            '＋ 自动新建同名协作组「${widget.project.title}」（推荐）',
          ),
          for (final t in widget.controller.teams.teams)
            JournalOption(t.id, '放入已有小队：${t.name}（${t.memberCount}人）'),
        ];

        return AlertDialog(
          title: Text('邀请别人一起做', style: Journal.heading(22)),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '会把「${widget.project.title}」以及当前所有阶段、任务和完成状态一键同步为多人协作项目，并生成 6 位邀请码。',
                  style: TextStyle(fontSize: 13.5, color: context.muted),
                ),
                const SizedBox(height: 16),
                JournalSelect<String>(
                  label: '放到哪个协作组？',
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
                  title: const Text(
                    '转为多人协作后，归档当前个人副本（避免两边重复）',
                    style: TextStyle(fontSize: 13),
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
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: busy ? null : _start,
              child: Text(busy ? '正在创建…' : '开启多人协作并生成邀请码'),
            ),
          ],
        );
      },
    );
  }
}
