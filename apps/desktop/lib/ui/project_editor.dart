import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/projects.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'sketch_art.dart';

class ProjectEditor extends StatefulWidget {
  final WorkspaceController controller;
  final TodoProject? project;
  const ProjectEditor({super.key, required this.controller, this.project});
  @override
  State<ProjectEditor> createState() => _ProjectEditorState();
}

class _ProjectEditorState extends State<ProjectEditor> {
  late final TodoProject _original;
  late final TextEditingController _title, _description, _notes;
  late String _status, _building, _color;
  String? _startOn, _dueOn;
  String _templateId = 'blank';
  String? _error;

  @override
  void initState() {
    super.initState();
    _original = widget.project ?? TodoProject(id: newId(), title: '');
    _title = TextEditingController(text: _original.title);
    _description = TextEditingController(text: _original.description);
    _notes = TextEditingController(text: _original.notes);
    _status = _original.status;
    _building = _original.building;
    _color = _original.color;
    _startOn = _original.startOn;
    _dueOn = _original.dueOn;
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
    listenable: widget.controller,
    builder: (context, _) {
      final busy = widget.controller.saving || widget.controller.closing;
      final colors = context.palette;
      return PopScope(
        canPop: !busy,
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
                    '归档会保留任务，可在项目管理中恢复。结束前请先处理未完成事项。',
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
              onPressed: busy ? null : _save,
              child: Text(busy ? '正在保存…' : '保存'),
            ),
          ],
        ),
      );
    },
  );
}
