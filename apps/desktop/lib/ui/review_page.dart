import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/planner.dart';
import '../state/workspace_controller.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

class ReviewPage extends StatefulWidget {
  final WorkspaceController controller;
  final String today;
  final ValueChanged<TodoTask> onEdit;
  final ValueChanged<String> onAdd;
  const ReviewPage({
    super.key,
    required this.controller,
    required this.today,
    required this.onEdit,
    required this.onAdd,
  });

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  String? selected;
  String get day => selected ?? widget.today;

  Widget _stat(String label, String value, String unit) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: context.muted)),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: value,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: ' $unit'),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _note(String note) => Material(
    color: context.palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: Journal.corners,
      side: BorderSide(color: context.palette.outlineVariant),
    ),
    child: InkWell(
      key: const Key('edit-review-note'),
      onTap: () => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ReviewEditor(controller: widget.controller, day: day),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('留给明天的一句话', style: Journal.heading(17))),
                const Icon(Icons.edit_outlined, size: 17),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              note.isEmpty ? '今天有什么收获？明天从哪里开始？' : note,
              style: TextStyle(
                color: note.isEmpty ? context.muted : context.palette.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '点击编辑 · 仅保存在本机',
              style: TextStyle(color: context.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _group(
    String title,
    List<TodoTask> tasks,
    String empty, {
    String? addDay,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 18),
      Row(
        children: [
          Text(title, style: Journal.heading(17)),
          const SizedBox(width: 10),
          Text('${tasks.length}', style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          if (addDay != null)
            TextButton(
              key: const Key('review-add'),
              onPressed: () => widget.onAdd(addDay),
              child: Text('＋ 安排到 ${addDay.substring(5)}'),
            ),
        ],
      ),
      const Divider(),
      if (tasks.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            empty,
            style: TextStyle(fontSize: 12, color: context.muted),
          ),
        ),
      for (final task in tasks) ...[
        InkWell(
          onTap: () => widget.onEdit(task),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Icon(
                  task.status == 'done'
                      ? Icons.check
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: context.palette.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.title),
                      if (task.status != 'done' && task.nextStep.isNotEmpty)
                        Text(
                          task.nextStep,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      widget.controller.state.project(task.projectId)?.title ??
                          '个人待办',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: context.muted),
              ],
            ),
          ),
        ),
        const JournalRule(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final review = dailyReview(controller.state.tasks, day);
    final next = shiftDay(day, 1);
    final records = controller.focus.state.records
        .where((r) => localDay(r.completedAt.toLocal()) == day)
        .toList();
    final minutes =
        (records.fold<int>(0, (total, r) => total + r.durationMs) / 60000)
            .round();
    final ready = controller.focus.ready && controller.focus.error == null;
    final groups = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '按实际完成日期统计。待办和次日计划随当前安排更新，点击任务可编辑。',
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
        _group('当天完成', review.completed, '当天还没有完成记录。'),
        _group('仍未完成', review.pending, '当天计划中没有待办事项。'),
        _group('次日计划', review.tomorrow, '次日还没有安排。', addDay: next),
      ],
    );
    final note = _note(controller.state.reviewNotes[day] ?? '');
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$day · ${day == widget.today ? "今天" : "往日"}',
                      style: TextStyle(color: context.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    const JournalTitle('每日回顾'),
                  ],
                ),
              ),
              IconButton(
                key: const Key('review-previous'),
                tooltip: '前一天',
                onPressed: day == '0001-01-01'
                    ? null
                    : () => setState(() => selected = shiftDay(day, -1)),
                icon: const Icon(Icons.chevron_left),
              ),
              TextButton(
                onPressed: day == widget.today
                    ? null
                    : () => setState(() => selected = null),
                child: const Text('回到今天'),
              ),
              IconButton(
                tooltip: '后一天',
                onPressed: day.compareTo(widget.today) >= 0
                    ? null
                    : () => setState(
                        () => selected = next == widget.today ? null : next,
                      ),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: context.palette.primaryContainer,
              borderRadius: Journal.corners,
            ),
            child: Row(
              children: [
                _stat('实际完成', '${review.completed.length}', '件'),
                _stat('计划中待办', '${review.pending.length}', '件'),
                _stat(
                  '本机专注',
                  ready ? '$minutes' : '—',
                  ready ? '分钟 · ${records.length} 轮' : '',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 780
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: groups),
                      const SizedBox(width: 32),
                      SizedBox(width: 268, child: note),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [groups, const SizedBox(height: 18), note],
                  ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _ReviewEditor extends StatefulWidget {
  final WorkspaceController controller;
  final String day;
  const _ReviewEditor({required this.controller, required this.day});
  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  late final text = TextEditingController(
    text: widget.controller.state.reviewNotes[widget.day],
  );
  bool busy = false;
  String? error;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    final value = text.text.trim();
    final saved = await widget.controller.mutate((state) {
      final notes = {...state.reviewNotes};
      if (value.isEmpty) {
        notes.remove(widget.day);
      } else {
        notes[widget.day] = value;
      }
      return state.copyWith(reviewNotes: notes);
    });
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        busy = false;
        error = widget.controller.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 470),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('留给明天的一句话', style: Journal.heading(22)),
              Text(
                '${widget.day} · 仅保存在本机',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('review-note'),
                controller: text,
                autofocus: true,
                enabled: !busy,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(hintText: '今天有什么收获？明天从哪里开始？'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: busy ? null : _save,
                    child: Text(busy ? '保存中…' : '保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
