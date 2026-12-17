import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import '../domain/models.dart';
import '../domain/focus.dart';
import '../state/workspace_controller.dart';

class FocusPage extends StatefulWidget {
  final WorkspaceController controller;
  final String? initialTaskId;
  final double sideInset;
  const FocusPage({
    super.key,
    required this.controller,
    this.initialTaskId,
    this.sideInset = 0,
  });
  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  String _mode = 'focus';
  late String? _taskId = widget.initialTaskId;
  String _duration(int ms) {
    final seconds = (ms / 1000).ceil();
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _settings() async {
    final focus = widget.controller.focus;
    final work = TextEditingController(text: '${focus.state.focusMinutes}');
    final rest = TextEditingController(text: '${focus.state.breakMinutes}');
    final entertainment = TextEditingController(
      text: '${widget.controller.state.settings.dailyEntertainmentMinutes}',
    );
    final form = GlobalKey<FormState>();
    final values = await showJournalDialog<(int, int, int)>(
      context: context,
      reduceMotion: widget.controller.state.settings.reduceMotion,
      builder: (context) => AlertDialog(
        title: const Text('自己的节奏'),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Form(
              key: form,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: work,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '专注时长（1–180 分钟）',
                  ),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 1 || n > 180
                        ? '请输入 1–180 的整数'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: rest,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '休息时长（1–60 分钟）'),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 1 || n > 60 ? '请输入 1–60 的整数' : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('entertainment-budget-input'),
                  controller: entertainment,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '每日娱乐预算（0–720 分钟）',
                    helperText: '达到 80% 温和提醒，达到 100% 询问继续或暂停',
                  ),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 0 || n > 720
                        ? '请输入 0–720 的整数'
                        : null;
                  },
                ),
              ],
            ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, (
                  int.parse(work.text),
                  int.parse(rest.text),
                  int.parse(entertainment.text),
                ));
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    work.dispose();
    rest.dispose();
    entertainment.dispose();
    if (values != null && mounted) {
      if (values.$1 != focus.state.focusMinutes ||
          values.$2 != focus.state.breakMinutes) {
        await focus.settings(values.$1, values.$2);
      }
      if (values.$3 !=
          widget.controller.state.settings.dailyEntertainmentMinutes) {
        await widget.controller.mutate(
          (s) => s.copyWith(
            settings: WorkspaceSettings(
              reduceMotion: s.settings.reduceMotion,
              dailyEntertainmentMinutes: values.$3,
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.controller.focus;
    return ListenableBuilder(
      listenable: focus,
      builder: (context, _) {
        final state = focus.state, session = focus.state.session;
        final active = state.active;
        final mode = active ? session!.mode : _mode;
        final busy =
            focus.loading ||
            focus.saving ||
            focus.closing ||
            !focus.ready ||
            widget.controller.closing;
        final parents = widget.controller.state.tasks
            .map((t) => t.parentId)
            .whereType<String>()
            .toSet();
        final tasks = widget.controller.state.tasks
            .where((t) => t.status != 'done' && !parents.contains(t.id))
            .toList();
        final selected = tasks.where((t) => t.id == _taskId).firstOrNull;
        final records = state.records
            .where(
              (r) => localDay(r.completedAt.toLocal()) == localDay(focus.now()),
            )
            .toList();
        final minutes =
            (records.fold(0, (sum, r) => sum + r.durationMs) / 60000).round();
        final previous = state.records.reversed
            .where(
              (r) => localDay(r.completedAt.toLocal()) != localDay(focus.now()),
            )
            .take(30)
            .toList();
        final display = session != null && (active || session.mode == mode)
            ? session.mode == 'countup'
                  ? session.elapsed(focus.now())
                  : session.remaining(focus.now())
            : mode == 'countup'
            ? 0
            : (mode == 'break' ? state.breakMinutes : state.focusMinutes) *
                  60000;
        final progress =
            session != null && session.mode == mode && mode != 'countup'
            ? (session.elapsed(focus.now()) / session.durationMs).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        final paper = Paper(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              ViewSwitch(
                options: const {
                  'focus': '倒计时',
                  'countup': '正计时',
                  'break': '短休息',
                },
                value: mode,
                enabled: !busy && !active,
                onChanged: (value) => setState(() => _mode = value),
              ),
              const SizedBox(height: 25),
              if (!active && mode != 'break')
                JournalSelect<String>(
                  key: ValueKey('focus-task-${selected?.id ?? "free"}'),
                  label: '这轮准备做什么',
                  value: selected?.id ?? '',
                  options: [
                    const JournalOption('', '不关联任务 · 独立专注'),
                    for (final task in tasks)
                      JournalOption(task.id, task.title),
                  ],
                  onChanged: busy
                      ? null
                      : (id) => setState(() => _taskId = id == '' ? null : id),
                )
              else
                Column(
                  children: [
                    Text(
                      mode == 'break' ? '留一点空白' : '正在做的事',
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      mode == 'break' ? '喝口水，活动一下' : session?.title ?? '独立专注',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              const SizedBox(height: 25),
              LayoutBuilder(
                builder: (context, box) => SizedBox(
                  width: math.min(258, box.maxWidth),
                  height: math.min(258, box.maxWidth),
                  child: CustomPaint(
                    painter: _DialPainter(
                      progress,
                      mode == 'break'
                          ? context.palette.secondary
                          : context.palette.primary,
                      context.palette.surfaceContainerHighest,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _duration(display),
                            key: const Key('focus-time'),
                            style: TextStyle(
                              fontSize: 52,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              fontWeight: FontWeight.w500,
                              letterSpacing: -2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            session?.status == 'paused'
                                ? '已暂停'
                                : session?.status == 'completed' &&
                                      session?.mode == mode
                                ? '这一轮已结束'
                                : active
                                ? '只做眼前这一件事'
                                : '准备好了，就开始吧。',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 25),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (!active)
                    FilledButton(
                      key: const Key('focus-start'),
                      onPressed: busy
                          ? null
                          : () => focus.start(mode, task: selected),
                      child: Text(
                        mode == 'break'
                            ? '开始休息'
                            : mode == 'countup'
                            ? '开始正计时'
                            : '开始专注',
                      ),
                    ),
                  if (active) ...[
                    FilledButton(
                      key: const Key('focus-pause'),
                      onPressed: busy
                          ? null
                          : () => session!.status == 'running'
                                ? focus.pause()
                                : focus.resume(),
                      child: Text(session!.status == 'running' ? '暂停' : '继续'),
                    ),
                    OutlinedButton(
                      key: const Key('focus-stop'),
                      onPressed: busy ? null : () => focus.stop(),
                      child: const Text('结束这一轮'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              Text(
                '切换页面继续计时，重启可恢复。退出应用后没有系统提醒。',
                style: TextStyle(fontSize: 12, color: context.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
        final budgetMinutes =
            widget.controller.state.settings.dailyEntertainmentMinutes;
        final ent = entertainmentBudget(state, budgetMinutes, focus.now());
        final entUsedMin = (ent.usedMs / 60000).floor();
        final entRemainMin = (ent.remainingMs / 60000).ceil();
        final needsConfirm = entertainmentNeedsConfirmation(
          state,
          budgetMinutes,
          focus.now(),
        );
        final side = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Paper(
              color: context.palette.primaryContainer.withValues(alpha: .68),
              border: context.palette.outlineVariant,
              shadow: false,
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('今天的计时', style: Journal.heading(18)),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${records.length}',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '计时记录',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$minutes',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '累计分钟',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    key: const Key('entertainment-budget-summary'),
                    '今日娱乐：$entUsedMin / $budgetMinutes 分钟${ent.level == EntertainmentBudgetLevel.near ? '（已达 80%，剩余约 $entRemainMin 分钟）' : ent.level == EntertainmentBudgetLevel.reached ? '（已达今日预算）' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: ent.level == EntertainmentBudgetLevel.normal
                          ? null
                          : FontWeight.w600,
                      color: ent.level == EntertainmentBudgetLevel.reached
                          ? context.palette.error
                          : ent.level == EntertainmentBudgetLevel.near
                          ? context.palette.primary
                          : context.muted,
                    ),
                  ),
                  if (needsConfirm) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const Key('entertainment-confirm-card'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.palette.surface,
                        borderRadius: Journal.corners,
                        border: Border.all(
                          color: context.palette.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '今日娱乐预算已达到，是否继续本轮计时？',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilledButton(
                                key: const Key('entertainment-continue'),
                                onPressed: busy
                                    ? null
                                    : () => focus.acknowledgeEntertainment(),
                                child: const Text('确认继续'),
                              ),
                              OutlinedButton(
                                key: const Key('entertainment-pause'),
                                onPressed: busy ? null : () => focus.pause(),
                                child: const Text('先暂停休息'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    '倒计时到时、正计时结束后计入记录；娱乐提前结束也记录实际时长。',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Paper(
              color: context.palette.surface,
              border: context.palette.outlineVariant,
              shadow: false,
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('自己的节奏', style: Journal.heading(18)),
                  const SizedBox(height: 18),
                  const Text('专注时长（分钟）', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 8),
                  Text(
                    '${state.focusMinutes}',
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 16),
                  const Text('休息时长（分钟）', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 8),
                  Text(
                    '${state.breakMinutes}',
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 16),
                  const Text('每日娱乐预算（分钟）', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 8),
                  Text(
                    '$budgetMinutes',
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: busy || active ? null : _settings,
                    child: const Text('调整时长'),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    active ? '本轮进行中，结束后可调整时长。' : '下一轮使用保存的时长，不会自动连开。',
                    style: TextStyle(fontSize: 12, color: context.muted),
                  ),
                ],
              ),
            ),
          ],
        );
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                widget.sideInset,
                0,
                widget.sideInset,
                20,
              ),
              sliver: SliverList.list(
                children: [
                  if (focus.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Paper(
                        color: context.palette.errorContainer,
                        border: context.palette.error.withValues(alpha: .25),
                        shadow: false,
                        child: Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(focus.error!),
                            TextButton(
                              onPressed: focus.loading || focus.saving
                                  ? null
                                  : focus.retry,
                              child: Text(focus.ready ? '重试保存' : '重试读取'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (!focus.ready)
                    const Text('专注数据暂时无法读取，原记录未覆盖。')
                  else ...[
                    LayoutBuilder(
                      builder: (context, box) => box.maxWidth > 800
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: paper),
                                const SizedBox(width: 28),
                                SizedBox(width: 285, child: side),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [paper, const SizedBox(height: 22), side],
                            ),
                    ),
                    const SizedBox(height: 30),
                    SectionHeading('今日记录', note: localDay(focus.now())),
                    const SizedBox(height: 18),
                    if (records.isEmpty)
                      Text(
                        '还没有完成的专注轮次，先从一件小事开始。',
                        style: TextStyle(fontSize: 12, color: context.muted),
                      ),
                    for (final record in records.reversed) _recordRow(record),
                    if (previous.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      const SectionHeading('此前记录', note: '最近 30 条'),
                      const SizedBox(height: 18),
                      for (final record in previous)
                        _recordRow(record, showDate: true),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      '计时不代表持续投入，也不会自动勾选任务。正计时暂停期间不累计时长。',
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: BottomHorizonScene(
                    scene: 'focus',
                    height: 210,
                    alignment: Alignment(0, .18),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _recordRow(FocusRecord record, {bool showDate = false}) {
    final local = record.completedAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Row(
            children: [
              Icon(
                Icons.check_rounded,
                size: 16,
                color: context.palette.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(record.title, style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 14),
              Text(
                '${(record.durationMs / 60000).round()} 分钟',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(width: 14),
              Text(
                showDate ? '${localDay(local)} $time' : time,
                style: TextStyle(fontSize: 12, color: context.muted),
              ),
            ],
          ),
        ),
        const JournalRule(),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  final double progress;
  final Color accent, track;
  const _DialPainter(this.progress, this.accent, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(4, 4, size.width - 8, size.height - 8);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(rect, paint);
    paint.color = accent;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, paint);
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      progress != old.progress || accent != old.accent || track != old.track;
}
