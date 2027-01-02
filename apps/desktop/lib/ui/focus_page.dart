import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'journal_theme.dart';
import 'journal_widgets.dart';
import 'note_dialog.dart';
import '../domain/models.dart';
import '../domain/focus.dart';
import '../domain/workspace_rules.dart';
import '../i18n/app_locale.dart';
import '../state/workspace_controller.dart';

class FocusPage extends StatefulWidget {
  final WorkspaceController controller;
  final String? initialTaskId;
  final double sideInset;
  final double topInset;
  final VoidCallback? onBack;
  const FocusPage({
    super.key,
    required this.controller,
    this.initialTaskId,
    this.sideInset = 0,
    this.topInset = 10,
    this.onBack,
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
        title: Text(dtr('自己的节奏', 'Your Own Pace', '自分のペース', '나만의 리듬')),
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
                  decoration: InputDecoration(
                    labelText: dtr(
                      '专注时长（1–180 分钟）',
                      'Focus duration (1–180 min)',
                      '集中時間（1〜180分）',
                      '집중 시간 (1~180분)',
                    ),
                  ),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 1 || n > 180
                        ? dtr(
                            '请输入 1–180 的整数',
                            'Enter an integer from 1 to 180',
                            '1〜180の整数を入力してください',
                            '1~180 사이의 정수를 입력해 주세요',
                          )
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: rest,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '休息时长（1–60 分钟）',
                      'Break duration (1–60 min)',
                      '休憩時間（1〜60分）',
                      '휴식 시간 (1~60분)',
                    ),
                  ),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 1 || n > 60
                        ? dtr(
                            '请输入 1–60 的整数',
                            'Enter an integer from 1 to 60',
                            '1〜60の整数を入力してください',
                            '1~60 사이의 정수를 입력해 주세요',
                          )
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('entertainment-budget-input'),
                  controller: entertainment,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: dtr(
                      '每日娱乐预算（0–720 分钟）',
                      'Daily leisure budget (0–720 min)',
                      '1日の娯楽予算（0〜720分）',
                      '일일 여가 예산 (0~720분)',
                    ),
                    helperText: dtr(
                      '达到 80% 温和提醒，达到 100% 询问继续或暂停',
                      'Gentle nudge at 80%; asks to continue or pause at 100%',
                      '80%でやさしく通知、100%で継続か一時停止を確認',
                      '80% 도달 시 부드럽게 알림, 100% 도달 시 계속 또는 일시정지 확인',
                    ),
                  ),
                  validator: (s) {
                    final n = int.tryParse(s ?? '');
                    return n == null || n < 0 || n > 720
                        ? dtr(
                            '请输入 0–720 的整数',
                            'Enter an integer from 0 to 720',
                            '0〜720の整数を入力してください',
                            '0~720 사이의 정수를 입력해 주세요',
                          )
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
            child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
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
            child: Text(dtr('保存', 'Save', '保存', '저장')),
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
      listenable: Listenable.merge([focus, appLangNotifier]),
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
        final linkedCompletedTask =
            session != null &&
                session.status == 'completed' &&
                session.mode == 'focus' &&
                session.taskId != null
            ? widget.controller.state.task(session.taskId!)
            : null;
        final dialAccent = mode == 'break'
            ? context.palette.secondary
            : context.palette.primary;
        final countupAngle =
            session != null && active && mode == 'countup'
            ? ((display % 60000) / 60000.0)
            : progress;
        final presets = mode == 'break'
            ? const [5, 10, 15]
            : const [15, 25, 45, 60];
        final currentPresetMinutes = mode == 'break'
            ? state.breakMinutes
            : state.focusMinutes;

        final paper = Paper(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  ViewSwitch(
                    options: {
                      'focus': dtr('倒计时', 'Countdown', 'カウントダウン', '카운트다운'),
                      'countup': dtr('正计时', 'Stopwatch', 'カウントアップ', '스톱워치'),
                      'break': dtr('短休息', 'Short Break', '小休憩', '짧은 휴식'),
                    },
                    value: mode,
                    enabled: !busy && !active,
                    onChanged: (value) => setState(() => _mode = value),
                  ),
                  if (!active && mode != 'countup')
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final mins in presets)
                          Material(
                            key: Key('focus-preset-$mins'),
                            color: currentPresetMinutes == mins
                                ? dialAccent.withValues(alpha: .16)
                                : context.palette.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(999),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: busy
                                  ? null
                                  : () => unawaited(
                                      mode == 'break'
                                          ? focus.settings(
                                              state.focusMinutes,
                                              mins,
                                            )
                                          : focus.settings(
                                              mins,
                                              state.breakMinutes,
                                            ),
                                    ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: currentPresetMinutes == mins
                                        ? dialAccent.withValues(alpha: .5)
                                        : context.palette.outlineVariant
                                              .withValues(alpha: .7),
                                  ),
                                ),
                                child: Text(
                                  dtr('$mins分', '${mins}m', '$mins分', '$mins분'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: currentPresetMinutes == mins
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: currentPresetMinutes == mins
                                        ? dialAccent
                                        : context.muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (!active && mode != 'break')
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: JournalSelect<String>(
                    key: ValueKey('focus-task-${selected?.id ?? "free"}'),
                    label: dtr(
                      '这轮准备做什么',
                      'What to focus on',
                      'このセッションで取り組むこと',
                      '이번 세션에 할 일',
                    ),
                    value: selected?.id ?? '',
                    options: [
                      JournalOption(
                        '',
                        dtr(
                          '不关联任务 · 独立专注',
                          'No linked task · Free focus',
                          'タスク未指定・自由集中',
                          '연결된 할 일 없음 · 자유 집중',
                        ),
                      ),
                      for (final task in tasks)
                        JournalOption(task.id, task.title),
                    ],
                    onChanged: busy
                        ? null
                        : (id) =>
                              setState(() => _taskId = id == '' ? null : id),
                  ),
                )
              else
                Column(
                  children: [
                    Text(
                      mode == 'break'
                          ? dtr('留一点空白', 'Take a breather', 'ひと息つく時間', '잠시 여백 두기')
                          : dtr('正在做的事', 'Focusing on', '取り組んでいること', '집중하고 있는 일'),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mode == 'break'
                          ? dtr(
                              '喝口水，活动一下',
                              'Sip some water and stretch',
                              'お水を飲んで、少しストレッチ',
                              '물 한 모금 마시고 가볍게 스트레칭해요',
                            )
                          : (session?.title == null || session!.title == '独立专注'
                                ? dtr('独立专注', 'Free Focus', '自由集中', '자유 집중')
                                : session.title),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, box) => SizedBox(
                  width: math.min(224, box.maxWidth),
                  height: math.min(224, box.maxWidth),
                  child: CustomPaint(
                    painter: _DialPainter(
                      progress: mode == 'countup' ? 0.0 : progress,
                      markerProgress: countupAngle,
                      showMarker: active || progress > 0,
                      accent: dialAccent,
                      track: dialAccent.withValues(alpha: .16),
                      tickColor: context.muted.withValues(alpha: .38),
                      surfaceColor: context.palette.surface,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 46,
                            height: 36,
                            child: CustomPaint(
                              painter: _FocusDoodlePainter(
                                isBreak: mode == 'break',
                                ink: context.palette.onSurface,
                                accent: dialAccent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _duration(display),
                            key: const Key('focus-time'),
                            style: const TextStyle(
                              fontSize: 44,
                              fontFeatures: [FontFeature.tabularFigures()],
                              fontWeight: FontWeight.w600,
                              letterSpacing: -1.8,
                              height: 1.08,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            session?.status == 'paused'
                                ? dtr('已暂停', 'Paused', '一時停止中', '일시정지됨')
                                : session?.status == 'completed' &&
                                      session?.mode == mode
                                ? dtr(
                                    '这一轮已结束',
                                    'Session finished',
                                    'このセッションは終了しました',
                                    '이번 세션이 끝났습니다',
                                  )
                                : active
                                ? dtr(
                                    '只做眼前这一件事',
                                    'Just this one thing right now',
                                    '目の前のひとつだけに集中',
                                    '지금 눈앞의 이 한 가지에만',
                                  )
                                : dtr(
                                    '准备好了，就开始吧。',
                                    'Whenever you’re ready, begin.',
                                    '準備ができたら始めましょう。',
                                    '준비가 되면 시작해 보세요.',
                                  ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: active ? FontWeight.w600 : null,
                              color: active ? dialAccent : context.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (!active)
                    FilledButton.icon(
                      key: const Key('focus-start'),
                      onPressed: busy
                          ? null
                          : () => focus.start(mode, task: selected),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        mode == 'break'
                            ? dtr('开始休息', 'Start Break', '休憩を始める', '휴식 시작')
                            : mode == 'countup'
                            ? dtr(
                                '开始正计时',
                                'Start Stopwatch',
                                'カウントアップ開始',
                                '스톱워치 시작',
                              )
                            : dtr('开始专注', 'Start Focus', '集中を始める', '집중 시작'),
                      ),
                    ),
                  if (active) ...[
                    FilledButton.icon(
                      key: const Key('focus-pause'),
                      onPressed: busy
                          ? null
                          : () => session!.status == 'running'
                                ? focus.pause()
                                : focus.resume(),
                      icon: Icon(
                        session!.status == 'running'
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 18,
                      ),
                      label: Text(
                        session.status == 'running'
                            ? dtr('暂停', 'Pause', '一時停止', '일시정지')
                            : dtr('继续', 'Resume', '再開', '계속'),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('focus-stop'),
                      onPressed: busy ? null : () => focus.stop(),
                      child: Text(
                        dtr(
                          '结束这一轮',
                          'End Session',
                          'このセッションを終了',
                          '이번 세션 종료',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (!active &&
                  session != null &&
                  session.status == 'completed' &&
                  session.mode == 'focus') ...[
                const SizedBox(height: 16),
                Container(
                  key: const Key('focus-completed-card'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.secondaryContainer.withValues(
                      alpha: .55,
                    ),
                    borderRadius: Journal.corners,
                    border: Border.all(
                      color: context.palette.secondary.withValues(alpha: .32),
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Text(
                        dtr(
                          '✦ 本轮专注已完成',
                          '✦ Focus session complete',
                          '✦ セッション完了',
                          '✦ 이번 집중 세션 완료',
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.onSecondaryContainer,
                        ),
                      ),
                      if (linkedCompletedTask != null &&
                          linkedCompletedTask.status != 'done')
                        FilledButton.tonalIcon(
                          key: const Key('focus-complete-linked-task'),
                          onPressed: busy || widget.controller.saving
                              ? null
                              : () => unawaited(
                                  widget.controller.mutate(
                                    (s) => WorkspaceRules.complete(
                                      s,
                                      linkedCompletedTask.id,
                                      true,
                                      DateTime.now(),
                                    ),
                                  ),
                                ),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.check_rounded, size: 15),
                          label: Text(
                            dtr(
                              '顺手完成「${linkedCompletedTask.title}」',
                              'Mark “${linkedCompletedTask.title}” done',
                              '「${linkedCompletedTask.title}」を完了にする',
                              '「${linkedCompletedTask.title}」 완료 표시',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      OutlinedButton.icon(
                        key: const Key('focus-start-break-after'),
                        onPressed: busy
                            ? null
                            : () {
                                setState(() => _mode = 'break');
                                unawaited(focus.start('break'));
                              },
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.coffee_outlined, size: 15),
                        label: Text(
                          dtr(
                            '休息 ${state.breakMinutes} 分钟',
                            'Break ${state.breakMinutes}m',
                            '${state.breakMinutes} 分休憩する',
                            '${state.breakMinutes}분 휴식',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                dtr(
                  '切换页面继续计时，重启可恢复。退出应用后没有系统提醒。',
                  'Timer keeps running across tabs and restores on reopen. No system alerts while app is closed.',
                  'ページを切り替えても計測は続き、再起動時も復元されます。アプリ終了中はシステム通知されません。',
                  '화면을 전환해도 타이머가 유지되며 재실행 시 복원됩니다. 앱 종료 후에는 시스템 알림이 울리지 않습니다.',
                ),
                style: TextStyle(fontSize: 11.5, color: context.muted),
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
              color: context.palette.primaryContainer.withValues(alpha: .72),
              border: context.palette.outlineVariant,
              shadow: false,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dtr('今天的计时', 'Today’s Sessions', '今日の記録', '오늘의 기록'),
                    style: Journal.heading(16),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${records.length}',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dtr('计时记录', 'Sessions', 'セッション数', '세션 수'),
                              style: TextStyle(
                                fontSize: 11.5,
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
                                fontSize: 26,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dtr('累计分钟', 'Total Minutes', '合計（分）', '누적 분'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    key: const Key('entertainment-budget-summary'),
                    dtr(
                      '今日娱乐：$entUsedMin / $budgetMinutes 分钟${ent.level == EntertainmentBudgetLevel.near ? '（已达 80%，剩余约 $entRemainMin 分钟）' : ent.level == EntertainmentBudgetLevel.reached ? '（已达今日预算）' : ''}',
                      'Leisure today: $entUsedMin / $budgetMinutes min${ent.level == EntertainmentBudgetLevel.near ? ' (80% used, ~$entRemainMin min left)' : ent.level == EntertainmentBudgetLevel.reached ? ' (budget reached)' : ''}',
                      '今日の娯楽：$entUsedMin / $budgetMinutes 分${ent.level == EntertainmentBudgetLevel.near ? '（80%到達・残り約 $entRemainMin 分）' : ent.level == EntertainmentBudgetLevel.reached ? '（本日の予算に到達）' : ''}',
                      '오늘 여가: $entUsedMin / $budgetMinutes분${ent.level == EntertainmentBudgetLevel.near ? ' (80% 도달, 약 $entRemainMin분 남음)' : ent.level == EntertainmentBudgetLevel.reached ? ' (오늘 예산 도달)' : ''}',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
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
                          Text(
                            dtr(
                              '今日娱乐预算已达到，是否继续本轮计时？',
                              'Daily leisure budget reached. Continue this session?',
                              '今日の娯楽予算に達しました。このセッションを続けますか？',
                              '오늘 여가 예산에 도달했습니다. 이번 타이머를 계속할까요?',
                            ),
                            style: const TextStyle(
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
                                child: Text(
                                  dtr('确认继续', 'Continue', '続ける', '계속하기'),
                                ),
                              ),
                              OutlinedButton(
                                key: const Key('entertainment-pause'),
                                onPressed: busy ? null : () => focus.pause(),
                                child: Text(
                                  dtr(
                                    '先暂停休息',
                                    'Pause for Now',
                                    'いったん休憩',
                                    '잠시 멈추기',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    dtr(
                      '倒计时到时、正计时结束后计入记录；娱乐提前结束也记录实际时长。',
                      'Logged when countdown finishes or stopwatch stops; leisure sessions also log actual time if ended early.',
                      'カウントダウン完了またはカウントアップ終了時に記録されます。娯楽は途中終了でも実時間が記録されます。',
                      '카운트다운 종료 또는 스톱워치 종료 시 기록되며, 여가 활동은 일찍 종료해도 실제 시간이 기록됩니다.',
                    ),
                    style: TextStyle(fontSize: 11.5, color: context.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Paper(
              color: context.palette.surface,
              border: context.palette.outlineVariant,
              shadow: false,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          dtr('自己的节奏', 'Your Own Pace', '自分のペース', '나만의 리듬'),
                          style: Journal.heading(16),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: busy || active ? null : _settings,
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        child: Text(
                          dtr('调整时长', 'Adjust', '時間を調整', '시간 조정'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${state.focusMinutes}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dtr('专注（分）', 'Focus (min)', '集中（分）', '집중(분)'),
                              style: TextStyle(
                                fontSize: 11.5,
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
                              '${state.breakMinutes}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dtr('休息（分）', 'Break (min)', '休憩（分）', '휴식(분)'),
                              style: TextStyle(
                                fontSize: 11.5,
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
                              '$budgetMinutes',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dtr('娱乐预算', 'Leisure Cap', '娯楽予算', '여가 예산'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    active
                        ? dtr(
                            '本轮进行中，结束后可调整时长。',
                            'Session in progress — adjust durations after it ends.',
                            'セッション進行中です。終了後に時間を調整できます。',
                            '세션 진행 중입니다. 종료 후 시간을 조정할 수 있습니다.',
                          )
                        : dtr(
                            '下一轮使用保存的时长，不会自动连开。',
                            'Next session uses saved durations; sessions never auto-chain.',
                            '次のセッションから適用されます（自動連続開始はしません）。',
                            '다음 세션부터 저장된 시간이 적용되며 자동으로 연속 시작되지 않습니다.',
                          ),
                    style: TextStyle(fontSize: 11.5, color: context.muted),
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
                widget.topInset,
                widget.sideInset,
                20,
              ),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: SizedBox(
                    width: 1040,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.only(bottom: 10),
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: context.palette.outlineVariant
                                    .withValues(alpha: .55),
                              ),
                            ),
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 14,
                              runSpacing: 8,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    JournalTitle(
                                      dtr('番茄钟', 'Pomodoro', 'ポモドーロ', '뽀모도로'),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Text(
                                        dtr(
                                          '只做眼前这一件事，时间会留下安静的刻度。',
                                          'Do just the one thing in front of you; time leaves quiet marks.',
                                          '目の前のひとつだけに集中すれば、時間は静かな目盛りを残してくれます。',
                                          '눈앞의 한 가지 일에만 집중하면 시간이 조용한 눈금을 남깁니다.',
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: context.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (widget.onBack != null)
                                  TextButton(
                                    onPressed: widget.onBack,
                                    child: Text(
                                      dtr(
                                        '回到清单 →',
                                        'Back to List →',
                                        'リストへ戻る →',
                                        '목록으로 →',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (focus.error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Paper(
                              color: context.palette.errorContainer,
                              border: context.palette.error.withValues(
                                alpha: .25,
                              ),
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
                                    child: Text(
                                      focus.ready
                                          ? dtr('重试保存', 'Retry Save', '再保存', '다시 저장')
                                          : dtr('重试读取', 'Retry Load', '再読み込み', '다시 불러오기'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (!focus.ready)
                          Text(
                            dtr(
                              '专注数据暂时无法读取，原记录未覆盖。',
                              'Focus data cannot be read right now. Existing records were not overwritten.',
                              '集中データを読み込めません。既存の記録は保護されています。',
                              '집중 데이터를 일시적으로 읽을 수 없습니다. 기존 기록은 덮어쓰이지 않았습니다.',
                            ),
                          )
                        else ...[
                          LayoutBuilder(
                            builder: (context, box) => box.maxWidth > 780
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: paper),
                                      const SizedBox(width: 24),
                                      SizedBox(width: 292, child: side),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      paper,
                                      const SizedBox(height: 22),
                                      side,
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 14),
                          Paper(
                            color: context.palette.surface.withValues(
                              alpha: .88,
                            ),
                            border: context.palette.outlineVariant,
                            shadow: false,
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SectionHeading(
                                  dtr(
                                    '今日记录',
                                    'Today’s Log',
                                    '今日の記録',
                                    '오늘의 기록',
                                  ),
                                  note: localDay(focus.now()),
                                ),
                                const SizedBox(height: 8),
                                if (records.isEmpty)
                                  Text(
                                    dtr(
                                      '还没有完成的专注轮次，先从一件小事开始。',
                                      'No completed sessions yet — start with one small thing.',
                                      'まだ完了したセッションはありません。小さなことから始めましょう。',
                                      '아직 완료한 집중 세션이 없습니다. 작은 일 하나부터 시작해 보세요.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.muted,
                                    ),
                                  ),
                                for (final record in records.reversed)
                                  _recordRow(record),
                                if (previous.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  SectionHeading(
                                    dtr(
                                      '此前记录',
                                      'Earlier Log',
                                      '以前の記録',
                                      '이전 기록',
                                    ),
                                    note: dtr(
                                      '最近 30 条',
                                      'Last 30',
                                      '直近 30 件',
                                      '최근 30개',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  for (final record in previous)
                                    _recordRow(record, showDate: true),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  dtr(
                                    '计时不代表持续投入，也不会自动勾选任务。正计时暂停期间不累计时长。',
                                    'Timers don’t auto-complete tasks, and paused stopwatch time isn’t counted.',
                                    'タイマー終了でタスクが自動完了することはありません。一時停止中の時間は加算されません。',
                                    '타이머가 끝난다고 할 일이 자동 완료되지는 않으며, 일시정지 중에는 시간이 누적되지 않습니다.',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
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
                child: Text(
                  record.title == '独立专注'
                      ? dtr('独立专注', 'Free Focus', '自由集中', '자유 집중')
                      : record.title,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 14),
              Text(
                dtr(
                  '${(record.durationMs / 60000).round()} 分钟',
                  '${(record.durationMs / 60000).round()} min',
                  '${(record.durationMs / 60000).round()} 分',
                  '${(record.durationMs / 60000).round()}분',
                ),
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
  final double markerProgress;
  final bool showMarker;
  final Color accent;
  final Color track;
  final Color tickColor;
  final Color surfaceColor;

  const _DialPainter({
    required this.progress,
    required this.markerProgress,
    required this.showMarker,
    required this.accent,
    required this.track,
    required this.tickColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 4;
    final ringRadius = outerRadius - 9;

    // Hand-drawn organic outer pencil rings
    final pencil = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = accent.withValues(alpha: .42);
    canvas.drawOval(
      Rect.fromCenter(
        center: center + const Offset(0.8, -0.6),
        width: outerRadius * 2,
        height: outerRadius * 1.985,
      ),
      pencil,
    );
    pencil.color = accent.withValues(alpha: .22);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerRadius + 1.8),
      -math.pi * 0.78,
      math.pi * 0.55,
      false,
      pencil,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerRadius + 1.5),
      math.pi * 0.18,
      math.pi * 0.52,
      false,
      pencil,
    );

    // Main track & progress arc
    final ringRect = Rect.fromCircle(center: center, radius: ringRadius);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.2
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(ringRect, trackPaint);

    if (progress > 0) {
      final activePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2
        ..strokeCap = StrokeCap.round
        ..color = accent;
      canvas.drawArc(
        ringRect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        activePaint,
      );
    }

    // 60 dial ticks inside the ring
    final tickInnerMajor = ringRadius - 18;
    final tickInnerMinor = ringRadius - 14;
    final tickOuter = ringRadius - 10;
    for (var i = 0; i < 60; i++) {
      final angle = -math.pi / 2 + (i * math.pi * 2 / 60);
      final isMajor = i % 5 == 0;
      final p1 = Offset(
        center.dx + math.cos(angle) * (isMajor ? tickInnerMajor : tickInnerMinor),
        center.dy + math.sin(angle) * (isMajor ? tickInnerMajor : tickInnerMinor),
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * tickOuter,
        center.dy + math.sin(angle) * tickOuter,
      );
      final tp = Paint()
        ..strokeWidth = isMajor ? 1.5 : 1.0
        ..strokeCap = StrokeCap.round
        ..color = isMajor ? accent.withValues(alpha: .58) : tickColor;
      canvas.drawLine(p1, p2, tp);
    }

    // Leading marker bead
    if (showMarker) {
      final markerAngle = -math.pi / 2 + math.pi * 2 * markerProgress;
      final pos = Offset(
        center.dx + math.cos(markerAngle) * ringRadius,
        center.dy + math.sin(markerAngle) * ringRadius,
      );
      canvas.drawCircle(pos, 5.5, Paint()..color = accent);
      canvas.drawCircle(
        pos,
        5.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = surfaceColor,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      progress != old.progress ||
      markerProgress != old.markerProgress ||
      showMarker != old.showMarker ||
      accent != old.accent ||
      track != old.track;
}

class _FocusDoodlePainter extends CustomPainter {
  final bool isBreak;
  final Color ink;
  final Color accent;
  const _FocusDoodlePainter({
    required this.isBreak,
    required this.ink,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink.withValues(alpha: .82);

    if (isBreak) {
      // Warm hand-drawn teacup + steam wisps
      final cupRect = RRect.fromRectAndCorners(
        Rect.fromCenter(center: Offset(cx - 2, 26), width: 24, height: 17),
        bottomLeft: const Radius.circular(9),
        bottomRight: const Radius.circular(9),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(
        cupRect,
        Paint()..color = const Color(0xFFFFDF9A).withValues(alpha: .72),
      );
      canvas.drawRRect(cupRect, line);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx + 11, 25), width: 9, height: 9),
        -math.pi / 2,
        math.pi,
        false,
        line,
      );
      final steam = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: .75);
      for (final dx in [-6.0, 0.0, 5.5]) {
        final path = Path()
          ..moveTo(cx - 2 + dx, 14)
          ..quadraticBezierTo(cx - 4 + dx, 10, cx - 1 + dx, 6);
        canvas.drawPath(path, steam);
      }
    } else {
      // Warm hand-drawn tomato + leafy calyx
      final bodyRect = Rect.fromCenter(
        center: Offset(cx, 25),
        width: 28,
        height: 23,
      );
      canvas.drawOval(
        bodyRect,
        Paint()..color = const Color(0xFFED8D74).withValues(alpha: .88),
      );
      canvas.drawArc(
        bodyRect.deflate(2.5),
        math.pi * 0.12,
        math.pi * 0.72,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFCE543D).withValues(alpha: .35),
      );
      canvas.drawOval(bodyRect, line);
      // Highlight
      canvas.drawArc(
        bodyRect.deflate(4.5),
        math.pi * 1.12,
        math.pi * 0.25,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFF6D9),
      );
      // Calyx leaves
      final leaf = Path()
        ..moveTo(cx, 14)
        ..lineTo(cx - 7, 11)
        ..moveTo(cx, 14)
        ..lineTo(cx + 7, 11)
        ..moveTo(cx, 14)
        ..lineTo(cx + 1.5, 8);
      canvas.drawPath(
        leaf,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF4E7E5D),
      );
    }
  }

  @override
  bool shouldRepaint(_FocusDoodlePainter old) =>
      isBreak != old.isBreak || ink != old.ink || accent != old.accent;
}
