import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../domain/workspace_rules.dart';
import '../state/workspace_controller.dart';
import 'note_dialog.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';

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
  late final TextEditingController _title, _description;
  late String _kind, _status, _category;
  late bool _important, _urgent;
  String? _projectId, _scheduledOn, _startOn, _dueOn, _error;
  String? _reminderAt;
  String _frequency = 'none';
  int _count = 7, _interval = 2;
  bool _submitting = false;
  bool _confirmingDiscard = false;
  bool _lastHasChanges = false;
  bool get _canRepeat =>
      widget.task == null && !_isChild && _kind == 'task' && _status != 'done';
  bool get _repeating => _canRepeat && _frequency != 'none';
  String? get _anchor => _scheduledOn ?? _startOn;
  bool get _hasChildren =>
      widget.controller.state.tasks.any((t) => t.parentId == _original.id);
  bool get _isChild => _original.parentId != null;

  bool get _hasChanges =>
      _title.text != _original.title ||
      _description.text != _original.description ||
      _kind != _original.kind ||
      _status != _original.status ||
      _category != _original.category ||
      _important != _original.important ||
      _urgent != _original.urgent ||
      _projectId != _original.projectId ||
      _scheduledOn != _original.scheduledOn ||
      _startOn != _original.startOn ||
      _dueOn != _original.dueOn ||
      _reminderAt != _original.reminderAt ||
      _frequency != 'none';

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
    _original =
        widget.task ??
        TodoTask(
          id: newId(),
          title: '',
          projectId: widget.parent?.projectId ?? widget.projectId,
          parentId: widget.parent?.id,
          scheduledOn: widget.scheduledOn,
        );
    _title = TextEditingController(text: _original.title)
      ..addListener(_syncTextDirty);
    _description = TextEditingController(text: _original.description)
      ..addListener(_syncTextDirty);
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
    final date = await showJournalDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: '提醒日期',
    );
    if (date == null || !mounted) return;
    final time = await showJournalTimePicker(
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
        JournalSelect<String>(
          key: const Key('repeat-frequency'),
          label: '重复安排',
          value: _frequency,
          options: [
            for (final entry in repeats.entries)
              JournalOption(entry.key, entry.value),
          ],
          onChanged: busy ? null : (v) => setState(() => _frequency = v),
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
      const SizedBox(height: 16),
      _PickerField(
        label: '应用内提醒',
        icon: Icons.notifications_none_rounded,
        valueText: _reminderAt == null ? null : reminderLabel(_reminderAt!),
        placeholder: '未设置',
        enabled: !busy,
        clearTooltip: '清除提醒',
        onTap: _chooseReminder,
        onClear: _reminderAt == null
            ? null
            : () => setState(() => _reminderAt = null),
      ),
      if (_anchor != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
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
        ),
      if (_reminderAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            '仅在打开回响时提示，错过的提醒会在下次打开时显示。',
            style: TextStyle(color: context.muted, fontSize: 12),
          ),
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
      final hasChanges = _hasChanges;
      _lastHasChanges = hasChanges;
      return PopScope(
        canPop: !busy && !hasChanges,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !busy && hasChanges) {
            _handleDismissAttempt(busy);
          }
        },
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
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(top: 10, bottom: 10),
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
                          if (_isChild)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                '总任务：${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                              ),
                            ),
                          JournalSelect<String>(
                            label: '所属项目',
                            value: _projectId ?? '',
                            options: [
                              const JournalOption('', '个人待办'),
                              ...widget.controller.state.projects.map(
                                (p) => JournalOption(
                                  p.id,
                                  '${p.title}${p.status == 'archived'
                                      ? '（已归档）'
                                      : p.status == 'completed'
                                      ? '（已完成）'
                                      : ''}',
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
                                child: JournalSelect<String>(
                                  label: '类型',
                                  value: _kind,
                                  options: const [
                                    JournalOption('task', '普通任务'),
                                    JournalOption('stage', '总任务'),
                                  ],
                                  onChanged: busy || _isChild || _hasChildren
                                      ? null
                                      : (v) => setState(() => _kind = v),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: JournalSelect<String>(
                                  label: '状态',
                                  value: _status,
                                  options: const [
                                    JournalOption('todo', '待办'),
                                    JournalOption('doing', '进行中'),
                                    JournalOption('done', '已完成'),
                                  ],
                                  onChanged: busy || _hasChildren
                                      ? null
                                      : (v) => setState(() => _status = v),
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
                          JournalSelect<String>(
                            label: '活动类型',
                            value: _category,
                            options: const [
                              JournalOption('work', '工作'),
                              JournalOption('study', '学习'),
                              JournalOption('life', '生活'),
                              JournalOption('entertainment', '娱乐'),
                            ],
                            onChanged: busy
                                ? null
                                : (v) => setState(() => _category = v),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            children: [
                              FilterChip(
                                avatar: Icon(
                                  _important
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 16,
                                  color: _important
                                      ? context.palette.onSecondaryContainer
                                      : context.palette.secondary,
                                ),
                                label: const Text('重要'),
                                selected: _important,
                                selectedColor:
                                    context.palette.secondaryContainer,
                                side: BorderSide(
                                  color: _important
                                      ? context.palette.secondary.withValues(
                                          alpha: .45,
                                        )
                                      : context.palette.outlineVariant,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _important
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _important
                                      ? context.palette.onSecondaryContainer
                                      : context.palette.onSurface,
                                ),
                                onSelected: busy
                                    ? null
                                    : (v) => setState(() => _important = v),
                              ),
                              FilterChip(
                                avatar: Icon(
                                  Icons.bolt_rounded,
                                  size: 16,
                                  color: _urgent
                                      ? context.palette.onErrorContainer
                                      : context.palette.error,
                                ),
                                label: const Text('紧急'),
                                selected: _urgent,
                                selectedColor: context.palette.errorContainer,
                                side: BorderSide(
                                  color: _urgent
                                      ? context.palette.error.withValues(
                                          alpha: .45,
                                        )
                                      : context.palette.outlineVariant,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _urgent
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _urgent
                                      ? context.palette.onErrorContainer
                                      : context.palette.onSurface,
                                ),
                                onSelected: busy
                                    ? null
                                    : (v) => setState(() => _urgent = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          DateField(
                            label: '安排日期',
                            icon: Icons.calendar_today_outlined,
                            value: _scheduledOn,
                            enabled: !busy,
                            onChanged: (v) => setState(() => _scheduledOn = v),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: DateField(
                                  label: '开始日期',
                                  icon: Icons.event_outlined,
                                  value: _startOn,
                                  enabled: !busy,
                                  lastDay: _dueOn,
                                  onChanged: (v) =>
                                      setState(() => _startOn = v),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DateField(
                                  label: '截止日期',
                                  icon: Icons.flag_outlined,
                                  value: _dueOn,
                                  enabled: !busy,
                                  firstDay: _startOn,
                                  onChanged: (v) => setState(() => _dueOn = v),
                                ),
                              ),
                            ],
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
                  const SizedBox(height: 14),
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
  final IconData icon;
  final String? value, firstDay, lastDay;
  final bool enabled;
  final ValueChanged<String?> onChanged;
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon = Icons.calendar_today_outlined,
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
    final day = await showJournalDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: label,
    );
    if (day != null) onChanged(localDay(day));
  }

  @override
  Widget build(BuildContext context) => _PickerField(
    label: label,
    icon: icon,
    valueText: value,
    placeholder: '未设置',
    enabled: enabled,
    clearTooltip: '清空$label',
    onTap: () => _pick(context),
    onClear: value == null ? null : () => onChanged(null),
  );
}

class _PickerField extends StatefulWidget {
  final String label;
  final IconData icon;
  final String? valueText;
  final String placeholder;
  final bool enabled;
  final String clearTooltip;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _PickerField({
    required this.label,
    required this.icon,
    required this.valueText,
    required this.placeholder,
    required this.enabled,
    required this.clearTooltip,
    required this.onTap,
    this.onClear,
  });

  @override
  State<_PickerField> createState() => _PickerFieldState();
}

class _PickerFieldState extends State<_PickerField> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final hasValue = widget.valueText != null;
    final borderColor = _hovered && widget.enabled
        ? colors.outline.withValues(alpha: .7)
        : colors.outlineVariant;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: InputDecorator(
          isHovering: _hovered && widget.enabled,
          isEmpty: false,
          decoration: InputDecoration(
            labelText: widget.label,
            enabled: widget.enabled,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            contentPadding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 16,
                color: !widget.enabled
                    ? colors.onSurfaceVariant.withValues(alpha: .42)
                    : hasValue
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.valueText ?? widget.placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    fontFeatures: hasValue
                        ? const [FontFeature.tabularFigures()]
                        : null,
                    color: !widget.enabled
                        ? colors.onSurface.withValues(alpha: .45)
                        : hasValue
                        ? colors.onSurface
                        : colors.onSurfaceVariant.withValues(alpha: .72),
                  ),
                ),
              ),
              if (widget.onClear != null && widget.enabled) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: widget.clearTooltip,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: widget.onClear,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
