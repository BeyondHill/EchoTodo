import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'note_dialog.dart';
import 'journal_theme.dart';

class TaskEditor extends StatefulWidget {
  final WorkspaceController controller;
  final TodoTask? task, parent;
  final String? projectId, scheduledOn;
  const TaskEditor({
    super.key,
    required this.controller,
    this.task,
    this.parent,
    this.projectId,
    this.scheduledOn,
  });
  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  late final TodoTask _original;
  late final TextEditingController _title, _description, _nextStep;
  late String _kind, _status, _category;
  late bool _important, _urgent;
  String? _projectId, _scheduledOn, _startOn, _dueOn, _error;
  String? _reminderAt;
  String _frequency = 'none';
  int _count = 7, _interval = 2;
  bool _submitting = false;
  bool get _canRepeat =>
      widget.task == null && !_isChild && _kind == 'task' && _status != 'done';
  bool get _repeating => _canRepeat && _frequency != 'none';
  String? get _anchor => _scheduledOn ?? _startOn;
  bool get _hasChildren =>
      widget.controller.state.tasks.any((t) => t.parentId == _original.id);
  bool get _isChild => _original.parentId != null;

  @override
  void initState() {
    super.initState();
    _original =
        widget.task ??
        TodoTask(
          id: newId(),
          title: '',
          projectId: widget.parent?.projectId ?? widget.projectId,
          parentId: widget.parent?.id,
          scheduledOn: widget.scheduledOn,
        );
    _title = TextEditingController(text: _original.title);
    _description = TextEditingController(text: _original.description);
    _nextStep = TextEditingController(text: _original.nextStep);
    _kind = _original.kind;
    _status = _original.status;
    _category = _original.category;
    _important = _original.important;
    _urgent = _original.urgent;
    _projectId = _original.projectId;
    _scheduledOn = _original.scheduledOn;
    _startOn = _original.startOn;
    _dueOn = _original.dueOn;
    _reminderAt = _original.reminderAt;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _nextStep.dispose();
    super.dispose();
  }

  void _preset(int offset) {
    final day = DateTime.parse(_anchor!);
    final reminder = DateTime(
      day.year,
      day.month,
      day.day + offset,
      offset == 0 ? 9 : 20,
    );
    setState(() => _reminderAt = reminder.toUtc().toIso8601String());
  }

  Future<void> _chooseReminder() async {
    final initial = _reminderAt != null
        ? DateTime.parse(_reminderAt!).toLocal()
        : _anchor != null
        ? DateTime.parse('${_anchor}T09:00')
        : DateTime.now().add(const Duration(minutes: 10));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: '提醒日期',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: '提醒时间',
    );
    if (!mounted || time == null) return;
    final reminder = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() => _reminderAt = reminder.toUtc().toIso8601String());
  }

  Widget _repeatOptions(bool busy) {
    String? preview, issue;
    if (_repeating) {
      try {
        final last = repeatDates(
          _scheduledOn ?? '',
          _frequency,
          _count,
          _interval,
        ).last;
        preview = '至 $last，共创建 $_count 件独立任务。提醒和截止日期随每次安排顺延。';
      } on FormatException catch (e) {
        issue = e.message;
      }
    }
    Widget number(String label, int value, ValueChanged<int> change) =>
        Expanded(
          child: TextFormField(
            key: ValueKey(label),
            initialValue: value.toString(),
            enabled: !busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: label),
            onChanged: (v) => setState(() => change(int.tryParse(v) ?? 0)),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: const Key('repeat-frequency'),
          initialValue: _frequency,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '重复安排'),
          items: [
            for (final entry in repeats.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: busy ? null : (v) => setState(() => _frequency = v!),
        ),
        if (_repeating) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              if (_frequency == 'custom') ...[
                number('间隔天数', _interval, (n) => _interval = n),
                const SizedBox(width: 12),
              ],
              number('总次数（含首次）', _count, (n) => _count = n),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            issue ?? preview!,
            style: TextStyle(
              fontSize: 12,
              color: issue == null
                  ? context.muted
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _reminderOptions(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: busy ? null : _chooseReminder,
              icon: const Icon(Icons.notifications_none, size: 18),
              label: Text(
                _reminderAt == null
                    ? '设置应用内提醒'
                    : '提醒  ${reminderLabel(_reminderAt!)}',
              ),
            ),
          ),
          if (_reminderAt != null)
            IconButton(
              tooltip: '清除提醒',
              onPressed: busy ? null : () => setState(() => _reminderAt = null),
              icon: const Icon(Icons.close, size: 18),
            ),
        ],
      ),
      if (_anchor != null)
        Wrap(
          spacing: 6,
          children: [
            TextButton(
              onPressed: busy ? null : () => _preset(0),
              child: const Text('当天 09:00'),
            ),
            if (_anchor != '0001-01-01')
              TextButton(
                onPressed: busy ? null : () => _preset(-1),
                child: const Text('前一天 20:00'),
              ),
          ],
        ),
      if (_reminderAt != null)
        Text(
          '仅在打开回响时提示，错过的提醒会在下次打开时显示。',
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
    ],
  );

  Future<void> _save() async {
    if (_submitting) return;
    if (_repeating) {
      try {
        repeatDates(_scheduledOn ?? '', _frequency, _count, _interval);
      } on FormatException catch (e) {
        setState(() => _error = e.message);
        return;
      }
    }
    _submitting = true;
    final now = DateTime.now();
    final draft = _original.copyWith(
      title: _title.text,
      description: _description.text,
      nextStep: _nextStep.text,
      kind: _kind,
      status: _status,
      category: _category,
      important: _important,
      urgent: _urgent,
      projectId: _projectId,
      scheduledOn: _scheduledOn,
      startOn: _startOn,
      dueOn: _dueOn,
      reminderAt: _reminderAt,
      completedAt: _status == 'done'
          ? _original.completedAt ?? now.toUtc().toIso8601String()
          : null,
    );
    final saved = await widget.controller.mutate(
      (state) => _repeating
          ? addSeries(state, draft, _frequency, _count, _interval)
          : WorkspaceRules.upsertTask(state, draft, now),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _error = widget.controller.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final busy = widget.controller.saving || widget.controller.closing;
      return PopScope(
        canPop: !busy,
        child: NoteDialog(
          sidePanel: widget.task != null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 540,
              maxHeight: MediaQuery.sizeOf(context).height - 48,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '事情便签',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              widget.task != null
                                  ? '编辑任务'
                                  : _isChild
                                  ? '添加子任务'
                                  : '记一件事',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _title,
                            autofocus: true,
                            enabled: !busy,
                            maxLength: 200,
                            decoration: const InputDecoration(
                              labelText: '任务标题',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nextStep,
                            enabled: !busy,
                            maxLength: 500,
                            decoration: const InputDecoration(
                              labelText: '下一步',
                              hintText: '下次从哪里继续？',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _description,
                            enabled: !busy,
                            minLines: 2,
                            maxLines: 5,
                            decoration: const InputDecoration(labelText: '说明'),
                          ),
                          const SizedBox(height: 18),
                          if (_isChild)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                '总任务：${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                              ),
                            ),
                          DropdownButtonFormField<String>(
                            initialValue: _projectId ?? '',
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: '所属项目',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('个人待办'),
                              ),
                              ...widget.controller.state.projects.map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    '${p.title}${p.status == 'archived'
                                        ? '（已归档）'
                                        : p.status == 'completed'
                                        ? '（已完成）'
                                        : ''}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: busy || _isChild
                                ? null
                                : (v) => setState(
                                    () => _projectId = v == '' ? null : v,
                                  ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: _kind,
                                  decoration: const InputDecoration(
                                    labelText: '类型',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'task',
                                      child: Text('普通任务'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'stage',
                                      child: Text('总任务'),
                                    ),
                                  ],
                                  onChanged: busy || _isChild || _hasChildren
                                      ? null
                                      : (v) => setState(() => _kind = v!),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: _status,
                                  decoration: const InputDecoration(
                                    labelText: '状态',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'todo',
                                      child: Text('待办'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'doing',
                                      child: Text('进行中'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'done',
                                      child: Text('已完成'),
                                    ),
                                  ],
                                  onChanged: busy || _hasChildren
                                      ? null
                                      : (v) => setState(() => _status = v!),
                                ),
                              ),
                            ],
                          ),
                          if (_hasChildren)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text('总任务状态由子任务进度决定。'),
                            ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration: const InputDecoration(
                              labelText: '活动类型',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'work',
                                child: Text('工作'),
                              ),
                              DropdownMenuItem(
                                value: 'study',
                                child: Text('学习'),
                              ),
                              DropdownMenuItem(
                                value: 'life',
                                child: Text('生活'),
                              ),
                              DropdownMenuItem(
                                value: 'entertainment',
                                child: Text('娱乐'),
                              ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) => setState(() => _category = v!),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            children: [
                              FilterChip(
                                label: const Text('重要'),
                                selected: _important,
                                onSelected: busy
                                    ? null
                                    : (v) => setState(() => _important = v),
                              ),
                              FilterChip(
                                label: const Text('紧急'),
                                selected: _urgent,
                                onSelected: busy
                                    ? null
                                    : (v) => setState(() => _urgent = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          DateField(
                            label: '安排日期',
                            value: _scheduledOn,
                            enabled: !busy,
                            onChanged: (v) => setState(() => _scheduledOn = v),
                          ),
                          const SizedBox(height: 8),
                          DateField(
                            label: '开始日期',
                            value: _startOn,
                            enabled: !busy,
                            lastDay: _dueOn,
                            onChanged: (v) => setState(() => _startOn = v),
                          ),
                          const SizedBox(height: 8),
                          DateField(
                            label: '截止日期',
                            value: _dueOn,
                            enabled: !busy,
                            firstDay: _startOn,
                            onChanged: (v) => setState(() => _dueOn = v),
                          ),
                          if (_canRepeat) _repeatOptions(busy),
                          _reminderOptions(busy),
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
                  const SizedBox(height: 20),
                  const JournalRule(),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: busy ? null : _save,
                        child: Text(
                          busy
                              ? '正在保存…'
                              : _repeating
                              ? '创建 $_count 件任务'
                              : '保存',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class DateField extends StatelessWidget {
  final String label;
  final String? value, firstDay, lastDay;
  final bool enabled;
  final ValueChanged<String?> onChanged;
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.firstDay,
    this.lastDay,
  });
  Future<void> _pick(BuildContext context) async {
    final first = firstDay == null ? DateTime(1) : DateTime.parse(firstDay!);
    final last = lastDay == null
        ? DateTime(9999, 12, 31)
        : DateTime.parse(lastDay!);
    var initial = value == null ? DateTime.now() : DateTime.parse(value!);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: label,
    );
    if (day != null) onChanged(localDay(day));
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          onPressed: enabled ? () => _pick(context) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('$label：${value ?? '未设置'}'),
          ),
        ),
      ),
      if (value != null)
        IconButton(
          tooltip: '清空$label',
          onPressed: enabled ? () => onChanged(null) : null,
          icon: const Icon(Icons.close, size: 18),
        ),
    ],
  );
}
