import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/projects.dart';
import '../domain/teams.dart';
import '../state/team_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'project_views.dart';

class TeamProjectsSection extends StatefulWidget {
  final TeamController teams;
  final TeamDetail detail;
  final String today;
  final String myUserId;
  final bool reduceMotion;
  final String? initialProjectId;

  const TeamProjectsSection({
    super.key,
    required this.teams,
    required this.detail,
    required this.today,
    required this.myUserId,
    required this.reduceMotion,
    this.initialProjectId,
  });

  @override
  State<TeamProjectsSection> createState() => _TeamProjectsSectionState();
}

class _TeamProjectsSectionState extends State<TeamProjectsSection> {
  String? _selectedProjectId;
  String _stageFilter = 'all';
  final _taskTitleCtrl = TextEditingController();
  final _taskStageCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _assignToMe = false;
  bool _notesDirty = false;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _syncInitial();
  }

  @override
  void didUpdateWidget(covariant TeamProjectsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.team.id != widget.detail.team.id ||
        oldWidget.initialProjectId != widget.initialProjectId) {
      _syncInitial();
    } else if (_selectedProjectId != null &&
        !widget.detail.projects.any((p) => p.id == _selectedProjectId)) {
      _selectedProjectId = null;
    } else {
      final active = _activeProject;
      if (active != null && !_notesDirty && _notesCtrl.text != active.notes) {
        _notesCtrl.text = active.notes;
      }
    }
  }

  void _syncInitial() {
    if (widget.initialProjectId != null &&
        widget.detail.projects.any((p) => p.id == widget.initialProjectId)) {
      _selectedProjectId = widget.initialProjectId;
      _stageFilter = 'all';
      _notesCtrl.text = _activeProject?.notes ?? '';
      _notesDirty = false;
    } else if (_selectedProjectId != null &&
        !widget.detail.projects.any((p) => p.id == _selectedProjectId)) {
      _selectedProjectId = null;
    }
  }

  TeamProject? get _activeProject {
    if (_selectedProjectId == null) return null;
    for (final p in widget.detail.projects) {
      if (p.id == _selectedProjectId) return p;
    }
    return null;
  }

  @override
  void dispose() {
    _taskTitleCtrl.dispose();
    _taskStageCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _openProjectDialog([TeamProject? editing]) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      final createdId = await showJournalDialog<String>(
        context: context,
        reduceMotion: widget.reduceMotion,
        builder: (_) => _TeamProjectFormDialog(
          teams: widget.teams,
          teamId: widget.detail.team.id,
          today: widget.today,
          editing: editing,
        ),
      );
      if (createdId != null && mounted) {
        setState(() {
          _selectedProjectId = createdId;
          _stageFilter = 'all';
          _notesCtrl.text = _activeProject?.notes ?? '';
          _notesDirty = false;
        });
      }
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _addTask(TeamProject project) async {
    final title = _taskTitleCtrl.text.trim();
    if (title.isEmpty || widget.teams.busy) return;
    final ok = await widget.teams.createTask(
      widget.detail.team.id,
      projectId: project.id,
      title: title,
      stageTitle: _taskStageCtrl.text.trim(),
      assignToMe: _assignToMe,
      day: widget.today,
    );
    if (ok && mounted) _taskTitleCtrl.clear();
  }

  Future<void> _saveNotes(TeamProject project) async {
    final ok = await widget.teams.updateProject(
      widget.detail.team.id,
      project.id,
      notes: _notesCtrl.text,
      day: widget.today,
    );
    if (ok && mounted) setState(() => _notesDirty = false);
  }

  @override
  Widget build(BuildContext context) {
    final project = _activeProject;
    if (project == null) {
      return _projectListView(context);
    }
    return _projectBoardView(context, project);
  }

  Widget _projectListView(BuildContext context) {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '和小队成员一起推进长期项目，用 3 列看板协作分工',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('team-create-project-btn'),
              onPressed: widget.teams.busy ? null : () => _openProjectDialog(),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('新建协作项目'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.detail.projects.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              '小队还没有协作项目。新建一个项目（支持套用模板），把目标拆成大家可认领的任务吧。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final proj in widget.detail.projects) ...[
            _projectCard(context, proj),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _projectCard(BuildContext context, TeamProject proj) {
    final colors = context.palette;
    final accent = Color(projectColorHex(proj.color));
    final canDelete =
        widget.detail.team.isOwner || proj.createdBy == widget.myUserId;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() {
        _selectedProjectId = proj.id;
        _stageFilter = 'all';
        _notesCtrl.text = proj.notes;
        _notesDirty = false;
      }),
      child: AccentStripCard(
        accent: accent,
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
                    projectStatusLabels[proj.status] ?? '进行中',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    proj.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (proj.dueOn != null)
                  Text(
                    '截止 ${proj.dueOn!.substring(5)}',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                IconButton(
                  tooltip: '编辑项目',
                  onPressed: widget.teams.busy
                      ? null
                      : () => _openProjectDialog(proj),
                  icon: const Icon(Icons.tune, size: 18),
                ),
                if (canDelete)
                  IconButton(
                    tooltip: '删除项目',
                    onPressed: widget.teams.busy
                        ? null
                        : () => widget.teams.deleteProject(
                            widget.detail.team.id,
                            proj.id,
                            widget.today,
                          ),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: colors.error,
                    ),
                  ),
              ],
            ),
            if (proj.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                proj.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: [
                Text(
                  '${proj.doneTasks} / ${proj.totalTasks} 完成',
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
                if (proj.doingTasks > 0)
                  Text(
                    '${proj.doingTasks} 进行中',
                    style: TextStyle(fontSize: 12, color: colors.primary),
                  ),
                if (proj.overdueTasks > 0)
                  Text(
                    '${proj.overdueTasks} 逾期',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFC06A4B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            JournalProgress(value: proj.ratio),
          ],
        ),
      ),
    );
  }

  Widget _projectBoardView(BuildContext context, TeamProject project) {
    final colors = context.palette;
    final accent = Color(projectColorHex(project.color));
    final allTasks = widget.detail.tasks
        .where((t) => t.projectId == project.id)
        .toList();
    final stages = {
      for (final t in allTasks)
        if (t.stageTitle.trim().isNotEmpty) t.stageTitle.trim(),
    }.toList();
    final filtered = _stageFilter == 'all'
        ? allTasks
        : allTasks.where((t) => t.stageTitle.trim() == _stageFilter).toList();
    final todo = filtered.where((t) => t.status == 'todo').toList();
    final doing = filtered.where((t) => t.status == 'doing').toList();
    final done = filtered.where((t) => t.status == 'done').toList();

    final workload = <String, ({String name, int active, int done})>{};
    for (final t in allTasks) {
      final key = t.assigneeUserId ?? 'unassigned';
      final name = t.assigneeName ?? '待认领';
      final cur = workload[key] ?? (name: name, active: 0, done: 0);
      workload[key] = (
        name: name,
        active: cur.active + (t.isDone ? 0 : 1),
        done: cur.done + (t.isDone ? 1 : 0),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccentStripCard(
          accent: accent,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _selectedProjectId = null),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const Text('返回项目列表'),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final code = widget.detail.team.inviteCode;
                      await Clipboard.setData(ClipboardData(text: code));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('已复制协作邀请码：$code（发给朋友在「小队」输入即可加入）'),
                          duration: const Duration(seconds: 3),
                        ),
                      );
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                    label: Text('邀请成员 · ${widget.detail.team.inviteCode}'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: widget.teams.busy
                        ? null
                        : () => _openProjectDialog(project),
                    child: const Text('项目设置'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      projectStatusLabels[project.status] ?? '进行中',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(project.title, style: Journal.heading(20)),
                  ),
                ],
              ),
              if (project.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  project.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (workload.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final w in workload.values)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Text(
                          '${w.name}：${w.active} 待办 · ${w.done} 已完',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _taskTitleCtrl,
                  enabled: !widget.teams.busy,
                  decoration: const InputDecoration(
                    hintText: '给这个协作项目添加任务…',
                    isDense: true,
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _addTask(project),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _taskStageCtrl,
                  enabled: !widget.teams.busy,
                  decoration: const InputDecoration(
                    hintText: '阶段标签（可选）',
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              FilterChip(
                label: const Text('认领', style: TextStyle(fontSize: 12)),
                selected: _assignToMe,
                onSelected: (v) => setState(() => _assignToMe = v),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: widget.teams.busy ? null : () => _addTask(project),
                child: const Text('添加'),
              ),
            ],
          ),
        ),
        if (stages.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('全部阶段'),
                selected: _stageFilter == 'all',
                onSelected: (_) => setState(() => _stageFilter = 'all'),
              ),
              for (final st in stages)
                ChoiceChip(
                  label: Text(st),
                  selected: _stageFilter == st,
                  onSelected: (_) => setState(() => _stageFilter = st),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final cols = [
              _teamCol(context, 'todo', '待办', todo),
              _teamCol(context, 'doing', '进行中', doing),
              _teamCol(context, 'done', '已完成', done),
            ];
            if (box.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in cols) ...[c, const SizedBox(height: 10)],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cols[0]),
                const SizedBox(width: 10),
                Expanded(child: cols[1]),
                const SizedBox(width: 10),
                Expanded(child: cols[2]),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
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
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '项目备忘 & 协作复盘',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: widget.teams.busy || !_notesDirty
                        ? null
                        : () => _saveNotes(project),
                    child: const Text('保存备忘'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                enabled: !widget.teams.busy,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: '记录共同约定、会议纪要或结项复盘…',
                ),
                onChanged: (v) {
                  final dirty = v != project.notes;
                  if (dirty != _notesDirty) setState(() => _notesDirty = dirty);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _teamCol(
    BuildContext context,
    String status,
    String label,
    List<TeamTask> items,
  ) {
    final colors = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text(
                '${items.length}',
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                '暂无任务',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            )
          else
            for (final task in items) ...[
              _teamTaskCard(context, status, task),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _teamTaskCard(BuildContext context, String status, TeamTask task) {
    final colors = context.palette;
    final isMine = task.assigneeUserId == widget.myUserId;
    final canDelete =
        widget.detail.team.isOwner || task.createdBy == widget.myUserId;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            task.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              decoration: task.isDone ? TextDecoration.lineThrough : null,
              color: task.isDone ? context.muted : colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (task.stageTitle.isNotEmpty)
                Text(
                  task.stageTitle,
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
              Text(
                task.assigneeName != null ? '认领：${task.assigneeName}' : '未认领',
                style: TextStyle(
                  fontSize: 11,
                  color: task.assigneeName != null
                      ? colors.primary
                      : context.muted,
                ),
              ),
              if (task.dueOn != null)
                Text(
                  '截止 ${task.dueOn!.substring(5)}',
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (!task.isDone)
                _miniBtn(
                  isMine ? '取消认领' : '我来认领',
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    claim: !isMine,
                    unclaim: isMine,
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'todo')
                _miniBtn(
                  '待办',
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'todo',
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'doing')
                _miniBtn(
                  '进行中',
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'doing',
                    day: widget.today,
                  ),
                  colors,
                ),
              if (status != 'done')
                _miniBtn(
                  '完成 ✓',
                  () => widget.teams.updateTask(
                    widget.detail.team.id,
                    task.id,
                    status: 'done',
                    day: widget.today,
                  ),
                  colors,
                  primary: true,
                ),
              if (canDelete)
                _miniBtn(
                  '删',
                  () => widget.teams.deleteTask(
                    widget.detail.team.id,
                    task.id,
                    widget.today,
                  ),
                  colors,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniBtn(
    String label,
    VoidCallback onTap,
    ColorScheme colors, {
    bool primary = false,
  }) => InkWell(
    borderRadius: BorderRadius.circular(7),
    onTap: widget.teams.busy ? null : onTap,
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
          fontSize: 11,
          fontWeight: primary ? FontWeight.w600 : FontWeight.normal,
          color: primary ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

class _TeamProjectFormDialog extends StatefulWidget {
  final TeamController teams;
  final String teamId;
  final String today;
  final TeamProject? editing;

  const _TeamProjectFormDialog({
    required this.teams,
    required this.teamId,
    required this.today,
    this.editing,
  });

  @override
  State<_TeamProjectFormDialog> createState() => _TeamProjectFormDialogState();
}

class _TeamProjectFormDialogState extends State<_TeamProjectFormDialog> {
  late final TextEditingController _title, _desc, _notes;
  late String _color, _status;
  String? _startOn, _dueOn;
  String _templateId = 'blank';

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _title = TextEditingController(text: e?.title ?? '');
    _desc = TextEditingController(text: e?.description ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _color = e?.color ?? 'ocean';
    _status = e?.status ?? 'active';
    _startOn = e?.startOn;
    _dueOn = e?.dueOn;
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) return;
    if (widget.editing != null) {
      final ok = await widget.teams.updateProject(
        widget.teamId,
        widget.editing!.id,
        title: _title.text,
        description: _desc.text,
        color: _color,
        status: _status,
        startOn: _startOn,
        clearStartOn: _startOn == null,
        dueOn: _dueOn,
        clearDueOn: _dueOn == null,
        notes: _notes.text,
        day: widget.today,
      );
      if (ok && mounted) Navigator.of(context).pop(widget.editing!.id);
    } else {
      final ok = await widget.teams.createProject(
        widget.teamId,
        title: _title.text,
        description: _desc.text,
        color: _color,
        startOn: _startOn,
        dueOn: _dueOn,
        notes: _notes.text,
        initialTasks: templateInitialTeamTasks(_templateId),
        day: widget.today,
      );
      if (ok && mounted) {
        final createdId = widget.teams.activeTeam?.projects.firstOrNull?.id;
        Navigator.of(context).pop(createdId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.editing == null ? '新建小队协作项目' : '编辑协作项目',
                style: Journal.heading(20),
              ),
              const SizedBox(height: 12),
              if (widget.editing == null) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tpl in projectTemplates)
                      ChoiceChip(
                        label: Text(tpl.name),
                        selected: _templateId == tpl.id,
                        onSelected: (_) => setState(() {
                          _templateId = tpl.id;
                          _color = tpl.defaultColor;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: '项目名称'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _desc,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '项目说明（可选）'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in projectColorOptions)
                    ChoiceChip(
                      selected: _color == opt.id,
                      avatar: CircleAvatar(
                        radius: 6,
                        backgroundColor: Color(opt.hex),
                      ),
                      label: Text(opt.label),
                      onSelected: (_) => setState(() => _color = opt.id),
                    ),
                ],
              ),
              if (widget.editing != null) ...[
                const SizedBox(height: 10),
                JournalSelect<String>(
                  label: '项目状态',
                  value: _status,
                  options: const [
                    JournalOption('active', '进行中'),
                    JournalOption('paused', '暂歇'),
                    JournalOption('completed', '已完成'),
                    JournalOption('archived', '已归档'),
                  ],
                  onChanged: (v) => setState(() => _status = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: '项目备忘（可选）'),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: widget.teams.busy ? null : _submit,
                    child: const Text('保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
