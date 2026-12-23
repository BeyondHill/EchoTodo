import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/models.dart';
import '../domain/projects.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import 'sketch_art.dart';

class ProjectEditor extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject? project;
  final void Function(String teamId, String projectId)? onOpenTeamProject;

  const ProjectEditor({
    super.key,
    required this.controller,
    this.project,
    this.onOpenTeamProject,
  });

  @override
  State<ProjectEditor> createState() => _ProjectEditorState();
}

class _ProjectEditorState extends State<ProjectEditor> {
  late final TodoProject _original;
  late final TextEditingController _title, _description, _notes;
  late String _status, _building, _color;
  String? _startOn, _dueOn;
  String _templateId = 'blank';
  String _mode = 'personal'; // 'personal' | 'team'
  String _targetTeamId = '__new__';
  String? _error;
  bool _copied = false;
  bool _confirmingDiscard = false;
  bool _lastHasChanges = false;
  ({String teamId, String projectId, String inviteCode, String teamName})?
  _teamResult;

  bool get _hasChanges =>
      _teamResult == null &&
      (_title.text != _original.title ||
          _description.text != _original.description ||
          _notes.text != _original.notes ||
          _status != _original.status ||
          _building != _original.building ||
          _color != _original.color ||
          _startOn != _original.startOn ||
          _dueOn != _original.dueOn);

  void _syncTextDirty() {
    final dirty = _hasChanges;
    if (dirty != _lastHasChanges && mounted) {
      setState(() => _lastHasChanges = dirty);
    }
  }

  Future<void> _handleDismissAttempt(bool busy) async {
    if (busy || _confirmingDiscard) return;
    _confirmingDiscard = true;
    try {
      final discard = await confirmDiscardChanges(context);
      if (discard && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _confirmingDiscard = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _original = widget.project ?? TodoProject(id: newId(), title: '');
    _title = TextEditingController(text: _original.title)
      ..addListener(_syncTextDirty);
    _description = TextEditingController(text: _original.description)
      ..addListener(_syncTextDirty);
    _notes = TextEditingController(text: _original.notes)
      ..addListener(_syncTextDirty);
    _status = _original.status;
    _building = _original.building;
    _color = _original.color;
    _startOn = _original.startOn;
    _dueOn = _original.dueOn;
    if (widget.project == null &&
        widget.controller.isLoggedIn &&
        widget.controller.teams.teams.isEmpty) {
      Future.microtask(
        () => widget.controller.teams.refreshAll(localDay(DateTime.now())),
      );
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final current = isStart ? _startOn : _dueOn;
    final initial = current != null
        ? (DateTime.tryParse(current) ?? DateTime.now())
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startOn = localDay(picked);
      } else {
        _dueOn = localDay(picked);
      }
    });
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (widget.project == null && _mode == 'team') {
      if (!widget.controller.isLoggedIn) {
        setState(() => _error = '创建多人协作项目需要先登录云端账号');
        return;
      }
      if (_title.text.trim().isEmpty) {
        setState(() => _error = '请填写项目名称');
        return;
      }
      final created = await widget.controller.teams.launchCollaborativeProject(
        existingTeamId: _targetTeamId == '__new__' ? null : _targetTeamId,
        newTeamName: _title.text,
        title: _title.text,
        description: _description.text,
        color: _color,
        startOn: _startOn,
        dueOn: _dueOn,
        notes: _notes.text,
        initialTasks: templateInitialTeamTasks(_templateId),
        day: localDay(DateTime.now()),
      );
      if (!mounted) return;
      if (created != null) {
        setState(() => _teamResult = created);
      } else {
        setState(
          () => _error = widget.controller.teams.error ?? '创建协作项目失败',
        );
      }
      return;
    }

    final draft = _original.copyWith(
      title: _title.text,
      description: _description.text,
      status: _status,
      building: _building,
      color: _color,
      startOn: _startOn,
      dueOn: _dueOn,
      notes: _notes.text,
    );
    final saved = await widget.controller.mutate((state) {
      var next = WorkspaceRules.upsertProject(state, draft);
      if (widget.project == null && _templateId != 'blank') {
        final now = DateTime.now();
        final starter = instantiateProjectTemplate(draft.id, _templateId);
        for (final t in starter) {
          next = WorkspaceRules.upsertTask(next, t, now);
        }
      }
      return next;
    });
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(draft.id);
    } else {
      setState(() => _error = widget.controller.error);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controller, widget.controller.teams]),
    builder: (context, _) {
      final busy =
          widget.controller.saving ||
          widget.controller.closing ||
          widget.controller.teams.busy;
      final colors = context.palette;

      if (_teamResult != null) {
        final res = _teamResult!;
        return AlertDialog(
          title: Text('✨ 多人协作项目已创建', style: Journal.heading(22)),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '已在协作组「${res.teamName}」中创建项目。把下方 6 位邀请码发给朋友，他们在「小队 → 输入邀请码加入」即可一起认领任务与推进看板！',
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
              child: const Text('完成'),
            ),
            if (widget.onOpenTeamProject != null)
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenTeamProject!(res.teamId, res.projectId);
                },
                child: const Text('进入协作看板 →'),
              ),
          ],
        );
      }

      final teamOptions = <JournalOption<String>>[
        const JournalOption('__new__', '＋ 自动新建同名协作组并生成邀请码（推荐）'),
        for (final t in widget.controller.teams.teams)
          JournalOption(t.id, '放入已有小队：${t.name}（${t.memberCount}人）'),
      ];

      final hasChanges = _hasChanges;
      _lastHasChanges = hasChanges;
      return PopScope(
        canPop: !busy && !hasChanges,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy && hasChanges) {
            _handleDismissAttempt(busy);
          }
        },
        child: AlertDialog(
          title: Row(
            children: [
              const SketchArt(kind: 'sprout', width: 50),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '项目便签',
                      style: TextStyle(fontSize: 10, color: context.muted),
                    ),
                    Text(
                      widget.project == null ? '新建项目' : '项目设置',
                      style: Journal.heading(27),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.project == null) ...[
                    Text(
                      '协作方式',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          selected: _mode == 'personal',
                          label: const Text('个人项目'),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _mode = 'personal'),
                        ),
                        ChoiceChip(
                          selected: _mode == 'team',
                          label: const Text('👥 多人协作（可拉别人加入）'),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _mode = 'team'),
                        ),
                      ],
                    ),
                    JournalCollapsible(
                      expanded: _mode == 'team',
                      reduceMotion:
                          widget.controller.state.settings.reduceMotion,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: !widget.controller.isLoggedIn
                            ? Text(
                                '创建多人协作项目需要先登录云端账号（左下角账号入口）。',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: colors.error,
                                ),
                              )
                            : JournalSelect<String>(
                                label: '协作组归属',
                                value: teamOptions.any(
                                      (o) => o.value == _targetTeamId,
                                    )
                                    ? _targetTeamId
                                    : '__new__',
                                options: teamOptions,
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => _targetTeamId = v),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '手帐模板',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tpl in projectTemplates)
                          ChoiceChip(
                            selected: _templateId == tpl.id,
                            label: Text(tpl.name),
                            tooltip: tpl.summary,
                            onSelected: busy
                                ? null
                                : (_) => setState(() {
                                    _templateId = tpl.id;
                                    _color = tpl.defaultColor;
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _title,
                    autofocus: true,
                    enabled: !busy,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: '项目名称',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _description,
                    enabled: !busy,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: '说明'),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '主题色标',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final opt in projectColorOptions)
                        ChoiceChip(
                          selected: _color == opt.id,
                          avatar: CircleAvatar(
                            radius: 6,
                            backgroundColor: Color(opt.hex),
                          ),
                          label: Text(opt.label),
                          onSelected: busy
                              ? null
                              : (_) => setState(() => _color = opt.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => _pickDate(true),
                          icon: const Icon(Icons.event_outlined, size: 16),
                          label: Text(_startOn == null ? '开始日期' : '开始 $_startOn'),
                        ),
                      ),
                      if (_startOn != null)
                        IconButton(
                          tooltip: '清空开始日期',
                          onPressed: busy
                              ? null
                              : () => setState(() => _startOn = null),
                          icon: const Icon(Icons.clear, size: 16),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => _pickDate(false),
                          icon: const Icon(Icons.flag_outlined, size: 16),
                          label: Text(_dueOn == null ? '目标截止' : '截止 $_dueOn'),
                        ),
                      ),
                      if (_dueOn != null)
                        IconButton(
                          tooltip: '清空截止日期',
                          onPressed: busy
                              ? null
                              : () => setState(() => _dueOn = null),
                          icon: const Icon(Icons.clear, size: 16),
                        ),
                    ],
                  ),
                  if (widget.project != null || _mode == 'personal') ...[
                    const SizedBox(height: 16),
                    JournalSelect<String>(
                      label: '项目状态',
                      value: _status,
                      options: const [
                        JournalOption('active', '进行中'),
                        JournalOption('paused', '暂歇'),
                        JournalOption('completed', '已完成'),
                        JournalOption('archived', '已归档'),
                      ],
                      onChanged: busy ? null : (v) => setState(() => _status = v),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: _notes,
                    enabled: !busy,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: '项目备忘 / 结项复盘（可选）',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.project == null && _mode == 'team'
                        ? '创建后会生成 6 位邀请码，朋友加入即可共同认领任务与看板协作。'
                        : '归档会保留任务，可在项目管理中恢复。结束前请先处理未完成事项。',
                    style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: busy ||
                      (widget.project == null &&
                          _mode == 'team' &&
                          !widget.controller.isLoggedIn)
                  ? null
                  : _save,
              child: Text(
                busy
                    ? '正在保存…'
                    : (widget.project == null && _mode == 'team'
                          ? '创建并生成邀请码'
                          : '保存'),
              ),
            ),
          ],
        ),
      );
    },
  );
}
