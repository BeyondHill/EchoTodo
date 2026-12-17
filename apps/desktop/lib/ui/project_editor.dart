import 'package:flutter/material.dart';
import '../domain/models.dart';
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
  late final TextEditingController _title, _description;
  late String _status, _building;
  String? _error;
  @override
  void initState() {
    super.initState();
    _original = widget.project ?? TodoProject(id: newId(), title: '');
    _title = TextEditingController(text: _original.title);
    _description = TextEditingController(text: _original.description);
    _status = _original.status;
    _building = _original.building;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _original.copyWith(
      title: _title.text,
      description: _description.text,
      status: _status,
      building: _building,
    );
    final saved = await widget.controller.mutate(
      (state) => WorkspaceRules.upsertProject(state, draft),
    );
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
            width: 480,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                    maxLines: 5,
                    decoration: const InputDecoration(labelText: '说明'),
                  ),
                  const SizedBox(height: 18),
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
                  const SizedBox(height: 18),
                  JournalSelect<String>(
                    label: '项目标记',
                    value: _building,
                    options: const [
                      JournalOption('house', '小屋'),
                      JournalOption('lighthouse', '灯塔'),
                      JournalOption('garden', '花园'),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _building = v),
                  ),
                  const SizedBox(height: 12),
                  const Text('归档会保留任务，可在项目管理中恢复。'),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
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
