import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../domain/workspace_rules.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';
import 'note_dialog.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';

String _repeatOptionLabel(String key, String fallback) => switch (key) {
  'none' => dtr('不重复', 'Does not repeat', '繰り返さない', '반복 안 함'),
  'daily' => dtr('每天', 'Daily', '毎日', '매일'),
  'weekday' => dtr(
    '工作日（周一至周五）',
    'Weekdays (Mon–Fri)',
    '平日（月〜金）',
    '평일 (월~금)',
  ),
  'weekly' => dtr('每周', 'Weekly', '毎週', '매주'),
  'custom' => dtr('每隔几天', 'Every few days', '数日ごと', '며칠마다'),
  _ => fallback,
};

String _localizeRepeatIssue(String message) => switch (message) {
  '日期超出范围' => dtr('日期超出范围', 'Date out of range', '日付が範囲外です', '날짜 범위를 벗어났습니다'),
  '请先选择安排日期' => dtr(
    '请先选择安排日期',
    'Please pick a scheduled date first',
    '先に予定日を選択してください',
    '먼저 예정일을 선택해 주세요',
  ),
  '总次数应为 2 到 52 次' => dtr(
    '总次数应为 2 到 52 次',
    'Total occurrences must be between 2 and 52',
    '回数は2〜52回の間で指定してください',
    '총 횟수는 2~52회 사이여야 합니다',
  ),
  '间隔应为 1 到 365 天' => dtr(
    '间隔应为 1 到 365 天',
    'Interval must be between 1 and 365 days',
    '間隔は1〜365日の間で指定してください',
    '간격은 1~365일 사이여야 합니다',
  ),
  '首次安排请选择周一至周五' => dtr(
    '首次安排请选择周一至周五',
    'First date must be Monday through Friday',
    '初回は月曜〜金曜を選択してください',
    '첫 일정은 월요일~금요일로 선택해 주세요',
  ),
  '请为新建的普通任务选择安排日期' => dtr(
    '请为新建的普通任务选择安排日期',
    'Please pick a scheduled date for the new task',
    '新しい通常タスクに予定日を選択してください',
    '새 일반 할 일에 예정일을 선택해 주세요',
  ),
  '超出 5000 件任务上限，请减少次数' => dtr(
    '超出 5000 件任务上限，请减少次数',
    'Exceeds the 5,000-task limit; please reduce occurrences',
    '上限の5,000件を超えています。回数を減らしてください',
    '할 일 상한(5,000개)을 초과합니다. 횟수를 줄여 주세요',
  ),
  _ => message,
};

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
      helpText: dtr('提醒日期', 'Reminder Date', 'リマインダーの日付', '알림 날짜'),
    );
    if (date == null || !mounted) return;
    final time = await showJournalTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: dtr('提醒时间', 'Reminder Time', 'リマインダーの時刻', '알림 시간'),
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
        preview = dtr(
          '至 $last，共创建 $_count 件独立任务。提醒和截止日期随每次安排顺延。',
          'Through $last — creates $_count independent tasks. Reminders and due dates shift accordingly.',
          '$last まで合計 $_count 件の独立したタスクを作成します。リマインダーと期限も順延されます。',
          '$last까지 총 $_count개의 개별 할 일을 생성합니다. 알림과 마감일도 함께 순연됩니다.',
        );
      } on FormatException catch (e) {
        issue = _localizeRepeatIssue(e.message);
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
          label: dtr('重复安排', 'Repeat', '繰り返し', '반복 설정'),
          value: _frequency,
          options: [
            for (final entry in repeats.entries)
              JournalOption(
                entry.key,
                _repeatOptionLabel(entry.key, entry.value),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => _frequency = v),
        ),
        if (_repeating) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              if (_frequency == 'custom') ...[
                number(
                  dtr('间隔天数', 'Interval (days)', '間隔（日数）', '간격(일)'),
                  _interval,
                  (n) => _interval = n,
                ),
                const SizedBox(width: 12),
              ],
              number(
                dtr(
                  '总次数（含首次）',
                  'Occurrences (incl. first)',
                  '合計回数（初回含む）',
                  '총 횟수(첫 일정 포함)',
                ),
                _count,
                (n) => _count = n,
              ),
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
        label: dtr('应用内提醒', 'In-app Reminder', 'アプリ内リマインダー', '앱 내 알림'),
        icon: Icons.notifications_none_rounded,
        valueText: _reminderAt == null ? null : reminderLabel(_reminderAt!),
        placeholder: dtr('未设置', 'Not set', '未設定', '설정 안 함'),
        enabled: !busy,
        clearTooltip: dtr('清除提醒', 'Clear reminder', 'リマインダーを消去', '알림 지우기'),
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
                child: Text(
                  dtr('当天 09:00', 'Same day 09:00', '当日 09:00', '당일 09:00'),
                ),
              ),
              if (_anchor != '0001-01-01')
                TextButton(
                  onPressed: busy ? null : () => _preset(-1),
                  child: Text(
                    dtr(
                      '前一天 20:00',
                      'Day before 20:00',
                      '前日 20:00',
                      '전날 20:00',
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (_reminderAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            dtr(
              '仅在打开回响时提示，错过的提醒会在下次打开时显示。',
              'Shown only while EchoTodo is open; missed reminders appear next time you open the app.',
              'EchoTodoを開いている間のみ通知され、見逃した通知は次回起動時に表示されます。',
              'EchoTodo가 열려 있을 때만 알려주며, 놓친 알림은 다음에 열 때 표시됩니다.',
            ),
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
        setState(() => _error = _localizeRepeatIssue(e.message));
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
    listenable: Listenable.merge([widget.controller, appLangNotifier]),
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
                              dtr('事情便签', 'Task Note', 'タスクメモ', '할 일 메모'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              widget.task != null
                                  ? dtr('编辑任务', 'Edit Task', 'タスクを編集', '할 일 편집')
                                  : _isChild
                                  ? dtr(
                                      '添加子任务',
                                      'Add Subtask',
                                      'サブタスクを追加',
                                      '하위 할 일 추가',
                                    )
                                  : dtr('记一件事', 'New Task', '新しいタスク', '새 할 일'),
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: dtr('关闭', 'Close', '閉じる', '닫기'),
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
                            decoration: InputDecoration(
                              labelText: dtr(
                                '任务标题',
                                'Task Title',
                                'タスク名',
                                '할 일 제목',
                              ),
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _description,
                            enabled: !busy,
                            minLines: 2,
                            maxLines: 5,
                            decoration: InputDecoration(
                              labelText: dtr('说明', 'Notes', 'メモ・詳細', '설명'),
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (_isChild)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                dtr(
                                  '总任务：${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                                  'Parent task: ${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                                  '親タスク：${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                                  '상위 할 일: ${widget.controller.state.task(_original.parentId!)?.title ?? ''}',
                                ),
                              ),
                            ),
                          JournalSelect<String>(
                            label: dtr(
                              '所属项目',
                              'Project',
                              'プロジェクト',
                              '소속 프로젝트',
                            ),
                            value: _projectId ?? '',
                            options: [
                              JournalOption(
                                '',
                                dtr('个人待办', 'Personal', '個人タスク', '개인 할 일'),
                              ),
                              ...widget.controller.state.projects.map(
                                (p) => JournalOption(
                                  p.id,
                                  '${p.title}${p.status == 'archived'
                                      ? dtr('（已归档）', ' (Archived)', '（アーカイブ）', ' (보관됨)')
                                      : p.status == 'completed'
                                      ? dtr('（已完成）', ' (Completed)', '（完了）', ' (완료됨)')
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
                                  label: dtr('类型', 'Type', '種類', '유형'),
                                  value: _kind,
                                  options: [
                                    JournalOption(
                                      'task',
                                      dtr('普通任务', 'Task', '通常タスク', '일반 할 일'),
                                    ),
                                    JournalOption(
                                      'stage',
                                      dtr('总任务', 'Stage / Group', '親タスク', '상위 할 일'),
                                    ),
                                  ],
                                  onChanged: busy || _isChild || _hasChildren
                                      ? null
                                      : (v) => setState(() => _kind = v),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: JournalSelect<String>(
                                  label: dtr('状态', 'Status', 'ステータス', '상태'),
                                  value: _status,
                                  options: [
                                    JournalOption(
                                      'todo',
                                      dtr('待办', 'To Do', '未着手', '할 일'),
                                    ),
                                    JournalOption(
                                      'doing',
                                      dtr('进行中', 'In Progress', '進行中', '진행 중'),
                                    ),
                                    JournalOption(
                                      'done',
                                      dtr('已完成', 'Completed', '完了済み', '완료됨'),
                                    ),
                                  ],
                                  onChanged: busy || _hasChildren
                                      ? null
                                      : (v) => setState(() => _status = v),
                                ),
                              ),
                            ],
                          ),
                          if (_hasChildren)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                dtr(
                                  '总任务状态由子任务进度决定。',
                                  'Parent task status follows its subtasks’ progress.',
                                  '親タスクのステータスはサブタスクの進捗によって決まります。',
                                  '상위 할 일의 상태는 하위 할 일 진행도에 따라 결정됩니다.',
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          JournalSelect<String>(
                            label: dtr('活动类型', 'Category', 'カテゴリ', '활동 유형'),
                            value: _category,
                            options: [
                              JournalOption(
                                'work',
                                dtr('工作', 'Work', '仕事', '업무'),
                              ),
                              JournalOption(
                                'study',
                                dtr('学习', 'Study', '学習', '학습'),
                              ),
                              JournalOption(
                                'life',
                                dtr('生活', 'Life', '生活', '생활'),
                              ),
                              JournalOption(
                                'entertainment',
                                dtr('娱乐', 'Leisure', '娯楽', '여가'),
                              ),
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
                                label: Text(dtr('重要', 'Priority', '重要', '중요')),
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
                                label: Text(dtr('紧急', 'Urgent', '緊急', '긴급')),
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
                            label: dtr('安排日期', 'Scheduled Date', '予定日', '예정일'),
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
                                  label: dtr('开始日期', 'Start Date', '開始日', '시작일'),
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
                                  label: dtr('截止日期', 'Due Date', '期限日', '마감일'),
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
                        child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: busy ? null : _save,
                        child: Text(
                          busy
                              ? dtr('正在保存…', 'Saving…', '保存中…', '저장 중…')
                              : _repeating
                              ? dtr(
                                  '创建 $_count 件任务',
                                  'Create $_count tasks',
                                  '$_count 件作成',
                                  '$_count개 할 일 만들기',
                                )
                              : dtr('保存', 'Save', '保存', '저장'),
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
    placeholder: dtr('未设置', 'Not set', '未設定', '설정 안 함'),
    enabled: enabled,
    clearTooltip: dtr('清空$label', 'Clear $label', '$labelをクリア', '$label 지우기'),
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
