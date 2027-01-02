import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../domain/lunar.dart';
import '../domain/models.dart';
import '../domain/planning.dart';
import '../i18n/app_locale.dart';
import 'journal_theme.dart';
import 'journal_ink.dart';
import 'note_dialog.dart';
import '../state/focus_controller.dart';

class SproutMark extends StatelessWidget {
  final double size;
  const SproutMark({super.key, this.size = 38});
  @override
  Widget build(BuildContext context) {
    final dark = context.palette.brightness == Brightness.dark;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _SproutPainter(dark: dark)),
    );
  }
}

class _SproutPainter extends CustomPainter {
  final bool dark;
  const _SproutPainter({required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);

    // Warm journal squircle badge background
    final badgeRect = const Rect.fromLTWH(2.5, 2.5, 43, 43);
    final badgeRRect = RRect.fromRectAndRadius(
      badgeRect,
      const Radius.circular(12.5),
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFCF2), Color(0xFFF2E5C9)],
        ).createShader(badgeRect),
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = dark ? const Color(0x55FFF6DF) : const Color(0xFFD8CAA9),
    );

    // Soft concentric echo ripples ("凡有所行，皆有回响")
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(24, 36.2), width: 27, height: 8.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x576CA0C2),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(24, 36.2), width: 16.8, height: 5.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.55
        ..color = const Color(0x9E6CA0C2),
    );

    // Left sunlit honey-gold leaf
    final leftLeaf = Path()
      ..moveTo(23.5, 29.2)
      ..cubicTo(14.8, 29.8, 10.2, 25.2, 10.2, 18.2)
      ..cubicTo(18.6, 17.6, 23.6, 21.4, 23.5, 29.2)
      ..close();
    canvas.drawPath(
      leftLeaf,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFCE08B), Color(0xFFEBB648)],
        ).createShader(const Rect.fromLTWH(10, 17, 14, 13)),
    );

    // Right fresh sage-green leaf
    final rightLeaf = Path()
      ..moveTo(24.2, 25.6)
      ..cubicTo(23.5, 15.6, 29.8, 10.4, 38.4, 10.8)
      ..cubicTo(38.6, 19.6, 33.2, 25.8, 24.2, 25.6)
      ..close();
    canvas.drawPath(
      rightLeaf,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF96CFA4), Color(0xFF58976D)],
        ).createShader(const Rect.fromLTWH(23, 10, 16, 16)),
    );

    // Warm dark-navy hand-drawn outlines & veins
    final pen = Paint()
      ..color = const Color(0xFF2C3E55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(leftLeaf, pen);
    canvas.drawPath(rightLeaf, pen);
    canvas.drawPath(
      Path()
        ..moveTo(23.8, 36.2)
        ..quadraticBezierTo(23.3, 24.2, 32.8, 16.4),
      pen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(23.6, 29.6)
        ..quadraticBezierTo(20.2, 24.6, 15.6, 22.0),
      pen..strokeWidth = 1.55,
    );

    // Two playful echo sparkle ticks near top
    canvas.drawPath(
      Path()
        ..moveTo(21.2, 12.2)
        ..lineTo(19.8, 9.2)
        ..moveTo(25.6, 10.6)
        ..lineTo(26.2, 7.6),
      Paint()
        ..color = const Color(0xFF6CA0C2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.55
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SproutPainter oldDelegate) => oldDelegate.dark != dark;
}

/// Gently swaying hand-drawn EchoTodo sprout mascot with soft expanding "echo"
/// ripples for empty states. Clicking or hovering gives it a playful little hop.
class AnimatedSproutLogo extends StatefulWidget {
  final double size;
  final bool reduceMotion;

  const AnimatedSproutLogo({
    super.key,
    this.size = 104,
    this.reduceMotion = false,
  });

  @override
  State<AnimatedSproutLogo> createState() => _AnimatedSproutLogoState();
}

class _AnimatedSproutLogoState extends State<AnimatedSproutLogo>
    with TickerProviderStateMixin {
  late final AnimationController _breeze;
  late final AnimationController _nudge;

  bool get _shouldAnimate {
    if (widget.reduceMotion) return false;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _breeze = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    _nudge = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = _shouldAnimate && !MediaQuery.disableAnimationsOf(context);
    if (enabled) {
      if (!_breeze.isAnimating) _breeze.repeat();
    } else {
      _breeze.stop();
      _breeze.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedSproutLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    final enabled = _shouldAnimate && !MediaQuery.disableAnimationsOf(context);
    if (enabled && !_breeze.isAnimating) {
      _breeze.repeat();
    } else if (!enabled && _breeze.isAnimating) {
      _breeze.stop();
      _breeze.value = 0;
    }
  }

  void _playNudge() {
    if (!_shouldAnimate || MediaQuery.disableAnimationsOf(context)) return;
    _nudge.forward(from: 0);
  }

  @override
  void dispose() {
    _breeze.dispose();
    _nudge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _playNudge(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _playNudge,
          child: AnimatedBuilder(
            animation: Listenable.merge([_breeze, _nudge]),
            builder: (context, child) {
              final angle = _breeze.value * math.pi * 2;
              final n = _nudge.value;
              final nudgeRot = n > 0 && n < 1
                  ? math.sin(n * math.pi * 3) * (1 - n) * .12
                  : 0.0;
              final nudgeHop = n > 0 && n < 1
                  ? -math.sin(n * math.pi) * 6.0
                  : 0.0;
              final sway = math.sin(angle) * .045 + nudgeRot;
              final bob = math.sin(angle * 2) * 2.0 + nudgeHop;
              final breath = 1.0 + math.sin(angle * 2) * .018;
              return SizedBox(
                width: widget.size + 28,
                height: widget.size + 18,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _MascotEchoBackdropPainter(
                          ink: colors.primary,
                          dark: dark,
                          phase: _breeze.value,
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, bob - 4),
                      child: Transform.rotate(
                        angle: sway,
                        alignment: Alignment.bottomCenter,
                        child: Transform.scale(scale: breath, child: child),
                      ),
                    ),
                  ],
                ),
              );
            },
            child: Image.asset(
              'assets/sprout-mascot.png',
              width: widget.size,
              height: widget.size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _MascotEchoBackdropPainter extends CustomPainter {
  final Color ink;
  final bool dark;
  final double phase;

  const _MascotEchoBackdropPainter({
    required this.ink,
    required this.dark,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height - 10.0;
    final angle = phase * math.pi * 2;

    // Expanding concentric "echo" ripple rings beneath the mascot's feet.
    for (final offset in [0.0, 0.5]) {
      final t = (phase + offset) % 1.0;
      final rx = 18.0 + t * (size.width * .30);
      final ry = 3.5 + t * 6.5;
      final alpha = (1.0 - t) * (1.0 - t) * (dark ? .34 : .25);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, groundY),
          width: rx * 2,
          height: ry * 2,
        ),
        Paint()
          ..color = ink.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.35,
      );
    }

    // Soft warm ground shadow under the feet.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, groundY), width: 46, height: 8),
      Paint()
        ..color = (dark ? Colors.black : ink).withValues(
          alpha: dark ? .26 : .08,
        ),
    );

    // Subtle twinkling golden hand-drawn sparkles.
    void drawSparkle(Offset center, double r, double sparklePhase) {
      final pulse = .4 + .6 * ((math.sin(sparklePhase) + 1) * .5);
      final p = Paint()
        ..color = Journal.highlight.withValues(
          alpha: (dark ? .85 : .95) * pulse,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      final len = r * (.75 + .25 * pulse);
      canvas.drawLine(
        Offset(center.dx - len, center.dy),
        Offset(center.dx + len, center.dy),
        p,
      );
      canvas.drawLine(
        Offset(center.dx, center.dy - len),
        Offset(center.dx, center.dy + len),
        p,
      );
    }

    drawSparkle(Offset(14, size.height * .26), 4.2, angle + .4);
    drawSparkle(Offset(size.width - 14, size.height * .20), 3.4, angle + 2.3);
  }

  @override
  bool shouldRepaint(_MascotEchoBackdropPainter old) =>
      old.ink != ink || old.dark != dark || old.phase != phase;
}

class WeekStrip extends StatelessWidget {
  final String day, today;
  final bool enabled;
  final ValueChanged<String> onSelect;
  final List<TodoTask> tasks;
  const WeekStrip({
    super.key,
    required this.day,
    required this.today,
    required this.onSelect,
    required this.tasks,
    required this.enabled,
  });
  @override
  Widget build(BuildContext context) {
    final selected = DateTime.parse(day);
    final monday = DateTime(
      selected.year,
      selected.month,
      selected.day - selected.weekday + 1,
    );
    final parents = tasks.map((t) => t.parentId).whereType<String>().toSet();
    final pending = <String, bool>{};
    for (final task in tasks) {
      final date = task.scheduledOn;
      if (date != null && !parents.contains(task.id)) {
        pending[date] = (pending[date] ?? false) || task.status != 'done';
      }
    }
    return Paper(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: dtr('上一周', 'Previous week', '前の週', '이전 주'),
            onPressed: enabled
                ? () => onSelect(
                    localDay(
                      DateTime(selected.year, selected.month, selected.day - 7),
                    ),
                  )
                : null,
            icon: const Icon(Icons.chevron_left, size: 19),
          ),
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _day(
                context,
                DateTime(monday.year, monday.month, monday.day + i),
                pending,
              ),
            ),
          IconButton(
            tooltip: dtr('下一周', 'Next week', '次の週', '다음 주'),
            onPressed: enabled
                ? () => onSelect(
                    localDay(
                      DateTime(selected.year, selected.month, selected.day + 7),
                    ),
                  )
                : null,
            icon: const Icon(Icons.chevron_right, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, DateTime date, Map<String, bool> pending) {
    final id = localDay(date), selected = id == day;
    final colors = context.palette;
    return Semantics(
      selected: selected,
      label: id,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('week-$id'),
          onTap: enabled ? () => onSelect(id) : null,
          borderRadius: Journal.corners,
          child: Column(
            children: [
              Text(
                desktopShortWeekdays()[date.weekday - 1],
                style: TextStyle(
                  fontSize: 12,
                  color: selected ? colors.primary : context.muted,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: context.motion,
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  shape: InkCircleBorder(
                    side: selected
                        ? BorderSide(color: colors.tertiary, width: 1.9)
                        : BorderSide.none,
                  ),
                  color: selected
                      ? colors.tertiaryContainer
                      : id == today
                      ? colors.primaryContainer
                      : Colors.transparent,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? colors.tertiary
                        : id == today
                        ? colors.primary
                        : colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (pending[id]) {
                    true => colors.primary,
                    false => colors.outline,
                    null => Colors.transparent,
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  final String title, note;
  const SectionHeading(this.title, {super.key, this.note = ''});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 12),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Journal.heading(17))),
        if (note.isNotEmpty)
          Text(note, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class TodayRail extends StatelessWidget {
  final List<TodoTask> tasks;
  final Workspace state;
  final bool isToday, busy;
  final String day;
  final FocusController focus;
  final VoidCallback onFocus;
  final VoidCallback onInbox, onNewProject;
  final ValueChanged<TodoProject> onProject;
  final ValueChanged<String> onSelect;
  const TodayRail({
    super.key,
    required this.tasks,
    required this.state,
    required this.isToday,
    required this.day,
    required this.focus,
    required this.onFocus,
    required this.busy,
    required this.onInbox,
    required this.onNewProject,
    required this.onProject,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    final done = tasks.where((t) => t.status == 'done').length;
    final parents = state.tasks
        .map((t) => t.parentId)
        .whereType<String>()
        .toSet();
    final inbox = state.tasks
        .where(
          (t) =>
              t.scheduledOn == null &&
              t.status != 'done' &&
              !parents.contains(t.id),
        )
        .length;
    final projects = state.projects.where((p) => p.status == 'active').toList();
    final planned = {
      for (final task in state.tasks)
        if (task.scheduledOn != null &&
            task.status != 'done' &&
            !parents.contains(task.id))
          task.scheduledOn!,
    };
    final minutes =
        (focus.state.records
                    .where((r) => localDay(r.completedAt.toLocal()) == day)
                    .fold(0, (sum, r) => sum + r.durationMs) /
                60000)
            .round();
    final ratio = tasks.isEmpty ? 0.0 : done / tasks.length;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Paper(
            key: const Key('daily-progress'),
            color: context.progressPaper,
            border: context.palette.primary.withValues(alpha: .10),
            shadow: false,
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 8),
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
                            isToday
                                ? dtr('今日进度', 'Today’s Progress', '今日の進捗', '오늘 진행률')
                                : dtr('当天进度', 'Day Progress', 'この日の進捗', '이 날의 진행률'),
                            style: Journal.brand.copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 6),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$done',
                                  style: TextStyle(
                                    color: context.palette.primary,
                                    fontSize: 29,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: dtr(
                                    ' / ${tasks.length} 件完成',
                                    ' / ${tasks.length} done',
                                    ' / ${tasks.length} 完了',
                                    ' / ${tasks.length} 완료',
                                  ),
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
                    ),
                    CustomPaint(
                      painter: ProgressRing(context.palette.primary, ratio),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 56),
                        child: SizedBox.square(
                          dimension: 64,
                          child: Center(
                            child: Text(
                              '${(ratio * 100).round()}%',
                              style: TextStyle(
                                color: context.palette.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const JournalRule(),
                TextButton(
                  onPressed: onFocus,
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 17),
                      const SizedBox(width: 8),
                      Text(dtr('专注计时', 'Focus Time', '集中時間', '집중 시간')),
                      const Spacer(),
                      Text(
                        focus.ready && focus.error == null
                            ? dtr('$minutes 分钟', '${minutes}m', '$minutes分', '$minutes분')
                            : '—',
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
                const JournalRule(),
                TextButton(
                  onPressed: onInbox,
                  child: Row(
                    children: [
                      const Icon(Icons.inbox_outlined, size: 17),
                      const SizedBox(width: 8),
                      Text(dtr('待安排', 'Inbox', '未定ボックス', '대기함')),
                      const Spacer(),
                      Text('$inbox'),
                      const SizedBox(width: 14),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _MiniCalendar(
            day: day,
            onSelect: onSelect,
            planned: planned,
            busy: busy,
          ),
          const SizedBox(height: 14),
          Paper(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            shadow: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        dtr('进行中的项目', 'Active Projects', '進行中のプロジェクト', '진행 중인 프로젝트'),
                        style: Journal.heading(16),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : onNewProject,
                      child: Text(dtr('＋ 新建', '＋ New', '＋ 新規', '＋ 새로 만들기')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (projects.isEmpty)
                  Text(
                    dtr('暂无进行中的项目', 'No active projects', '進行中のプロジェクトはありません', '진행 중인 프로젝트가 없습니다'),
                    style: TextStyle(fontSize: 11, color: context.muted),
                  ),
                for (final project in projects)
                  Builder(
                    builder: (context) {
                      final items = state.tasks.where(
                        (t) =>
                            t.projectId == project.id &&
                            !parents.contains(t.id),
                      );
                      final total = items.length,
                          completed = items
                              .where((t) => t.status == 'done')
                              .length;
                      return InkWell(
                        onTap: () => onProject(project),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      project.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '$completed / $total',
                                    style: TextStyle(
                                      color: context.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: total == 0 ? 0 : completed / total,
                                backgroundColor:
                                    context.palette.surfaceContainerHighest,
                                color: context.palette.primary,
                                minHeight: 4,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class JournalProgress extends StatelessWidget {
  final double value;
  const JournalProgress({super.key, required this.value});
  @override
  Widget build(BuildContext context) => Semantics(
    value: '${(value * 100).round()}%',
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      borderRadius: BorderRadius.circular(6),
      color: context.palette.primary,
      backgroundColor: context.palette.surfaceContainerHighest,
    ),
  );
}

class _MiniCalendar extends StatelessWidget {
  final String day;
  final Set<String> planned;
  final bool busy;
  final ValueChanged<String> onSelect;
  const _MiniCalendar({
    required this.day,
    required this.planned,
    required this.busy,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final current = DateTime.parse(day);
    final days = monthDays(day);
    final today = localDay(DateTime.now());
    final colors = context.palette;
    final showLunar = appLangNotifier.value.showChineseLunar;
    final selectedLunar = showLunar ? lunarDateLabel(day) : null;
    final selectedFestival = showLunar ? calendarFestival(day) : null;
    final selectedLunarSummary = [
      if (selectedLunar != null) '农历${selectedLunar.full}',
      if (selectedFestival != null) selectedFestival,
    ].join(' · ');

    Widget dateButton(DateTime date) {
      final id = localDay(date), selected = id == day;
      final outside = date.month != current.month;
      final lunar = showLunar ? lunarDateLabel(id) : null;
      final festival = showLunar ? calendarFestival(id) : null;
      final subLabel = festival ?? lunar?.label ?? '';
      final isLunarFirst = festival == null && lunar?.dayLabel == '初一';
      final subColor = selected
          ? colors.tertiary
          : outside
          ? colors.outline.withValues(alpha: .68)
          : festival != null
          ? colors.tertiary
          : isLunarFirst
          ? colors.primary
          : colors.onSurfaceVariant.withValues(alpha: .82);
      return Expanded(
        child: Semantics(
          label: subLabel.isEmpty ? id : '$id $subLabel',
          selected: selected,
          child: InkWell(
            key: Key('mini-$id'),
            borderRadius: BorderRadius.circular(10),
            onTap: busy ? null : () => onSelect(id),
            child: SizedBox(
              height: 44,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: selected
                          ? colors.tertiaryContainer
                          : id == today
                          ? colors.primaryContainer
                          : null,
                      shape: InkCircleBorder(
                        side: selected
                            ? BorderSide(color: colors.tertiary, width: 1.5)
                            : BorderSide.none,
                      ),
                    ),
                    child: Text(
                      '${date.day}',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.0,
                        fontWeight: selected || id == today
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: selected
                            ? colors.tertiary
                            : outside
                            ? colors.outline
                            : colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subLabel,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.15,
                      fontWeight: festival != null || isLunarFirst
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: subColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: planned.contains(id)
                          ? (selected ? colors.tertiary : colors.primary)
                          : Colors.transparent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Paper(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dtr(
                        '${current.year}年 ${current.month}月',
                        '${formatDesktopMonthDay(DateTime(current.year, current.month, 1)).split(' ').first} ${current.year}',
                        '${current.year}年 ${current.month}月',
                        '${current.year}년 ${current.month}월',
                      ),
                      style: Journal.heading(15),
                    ),
                    if (selectedLunarSummary.isNotEmpty)
                      Text(
                        selectedLunarSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              for (final step in [-1, 1])
                IconButton(
                  tooltip: step < 0
                      ? dtr('上个月', 'Previous month', '前の月', '이전 달')
                      : dtr('下个月', 'Next month', '次の月', '다음 달'),
                  onPressed: busy
                      ? null
                      : () => onSelect(shiftMonth(day, step)),
                  icon: Icon(
                    step < 0 ? Icons.chevron_left : Icons.chevron_right,
                    size: 18,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final name in desktopShortWeekdays())
                Expanded(
                  child: Center(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var start = 0; start < days.length; start += 7)
            Row(
              children: [
                for (final date in days.skip(start).take(7)) dateButton(date),
              ],
            ),
        ],
      ),
    );
  }
}

class JournalOption<T> {
  final T value;
  final String label;

  const JournalOption(this.value, this.label);
}

/// macOS-inspired soft rounded dropdown field with inset pill selection menu.
class JournalSelect<T> extends StatefulWidget {
  final String label;
  final T value;
  final List<JournalOption<T>> options;
  final ValueChanged<T>? onChanged;

  const JournalSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  State<JournalSelect<T>> createState() => _JournalSelectState<T>();
}

class _JournalSelectState<T> extends State<JournalSelect<T>> {
  bool _open = false;
  bool _hovered = false;

  bool get _enabled => widget.onChanged != null;

  String get _currentLabel {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.label;
    }
    return widget.options.isEmpty ? '' : widget.options.first.label;
  }

  Future<void> _showMenu() async {
    if (!_enabled || _open || widget.options.isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final triggerRect = topLeft & box.size;
    setState(() => _open = true);
    final picked = await Navigator.of(context).push<T>(
      _JournalSelectRoute<T>(
        triggerRect: triggerRect,
        overlaySize: overlay.size,
        selectedValue: widget.value,
        options: widget.options,
      ),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked != null && picked != widget.value) {
      widget.onChanged?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final borderColor = _open
        ? colors.primary
        : _hovered && _enabled
        ? colors.outline.withValues(alpha: .7)
        : colors.outlineVariant;
    return MouseRegion(
      cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled ? _showMenu : null,
        child: InputDecorator(
          isFocused: _open,
          isHovering: _hovered && _enabled,
          isEmpty: false,
          decoration: InputDecoration(
            labelText: widget.label,
            enabled: _enabled,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.primary, width: 1.4),
            ),
            contentPadding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _currentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: _enabled
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: .48),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _open ? .5 : 0,
                duration: context.motion,
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 19,
                  color: _open
                      ? colors.primary
                      : _enabled
                      ? colors.onSurfaceVariant
                      : colors.onSurfaceVariant.withValues(alpha: .45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalSelectRoute<T> extends PopupRoute<T> {
  final Rect triggerRect;
  final Size overlaySize;
  final T selectedValue;
  final List<JournalOption<T>> options;

  _JournalSelectRoute({
    required this.triggerRect,
    required this.overlaySize,
    required this.selectedValue,
    required this.options,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel =>
      dtr('关闭下拉菜单', 'Close dropdown menu', 'メニューを閉じる', '드롭다운 닫기');

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    const margin = 12.0;
    const gap = 6.0;
    final spaceBelow = math.max(
      0.0,
      overlaySize.height - triggerRect.bottom - gap - margin,
    );
    final spaceAbove = math.max(0.0, triggerRect.top - gap - margin);
    final openDown = spaceBelow >= 140 || spaceBelow >= spaceAbove;
    final maxHeight = math.min(280.0, openDown ? spaceBelow : spaceAbove);
    final menuWidth = triggerRect.width
        .clamp(140.0, overlaySize.width - 20.0)
        .toDouble();
    final left = triggerRect.left
        .clamp(10.0, math.max(10.0, overlaySize.width - menuWidth - 10.0))
        .toDouble();
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final menu = FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: .97, end: 1.0).animate(curved),
        alignment: openDown ? Alignment.topCenter : Alignment.bottomCenter,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: menuWidth,
            constraints: BoxConstraints(maxHeight: math.max(48.0, maxHeight)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dark
                    ? colors.outlineVariant.withValues(alpha: .9)
                    : colors.outlineVariant,
              ),
              boxShadow: [
                BoxShadow(
                  color: dark
                      ? const Color(0x55000000)
                      : const Color(0x1c253445),
                  blurRadius: 22,
                  spreadRadius: -2,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in options)
                      _JournalSelectItem(
                        label: option.label,
                        selected: option.value == selectedValue,
                        onTap: () => Navigator.of(context).pop(option.value),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        if (openDown)
          Positioned(
            left: left,
            top: triggerRect.bottom + gap,
            child: menu,
          )
        else
          Positioned(
            left: left,
            bottom: overlaySize.height - triggerRect.top + gap,
            child: menu,
          ),
      ],
    );
  }
}

class _JournalSelectItem extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _JournalSelectItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_JournalSelectItem> createState() => _JournalSelectItemState();
}

class _JournalSelectItemState extends State<_JournalSelectItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final fill = widget.selected
        ? colors.primaryContainer
        : _hovered
        ? colors.onSurface.withValues(alpha: .055)
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: widget.selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 16, color: colors.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class JournalMenuEntry<T> {
  final T? value;
  final String label;
  final IconData? icon;
  final bool selected;
  final bool isDivider;

  const JournalMenuEntry.item({
    required T this.value,
    required this.label,
    this.icon,
    this.selected = false,
  }) : isDivider = false;

  const JournalMenuEntry.divider()
    : value = null,
      label = '',
      icon = null,
      selected = false,
      isDivider = true;
}

/// macOS-inspired floating rounded popover menu anchored to a rect or point.
Future<T?> showJournalMenu<T>({
  required BuildContext context,
  required Rect anchorRect,
  required List<JournalMenuEntry<T>> entries,
  double width = 168,
  bool preferUp = false,
}) {
  final overlay =
      Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
  if (overlay == null) return Future.value(null);
  return Navigator.of(context).push<T>(
    _JournalMenuRoute<T>(
      anchorRect: anchorRect,
      overlaySize: overlay.size,
      entries: entries,
      width: width,
      preferUp: preferUp,
    ),
  );
}

class _JournalMenuRoute<T> extends PopupRoute<T> {
  final Rect anchorRect;
  final Size overlaySize;
  final List<JournalMenuEntry<T>> entries;
  final double width;
  final bool preferUp;

  _JournalMenuRoute({
    required this.anchorRect,
    required this.overlaySize,
    required this.entries,
    required this.width,
    required this.preferUp,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => dtr('关闭菜单', 'Close menu', 'メニューを閉じる', '메뉴 닫기');

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    const margin = 10.0;
    const gap = 6.0;
    final estimatedHeight =
        12.0 +
        entries.fold<double>(
          0,
          (sum, e) => sum + (e.isDivider ? 9.0 : 36.0),
        );
    final spaceBelow = math.max(
      0.0,
      overlaySize.height - anchorRect.bottom - gap - margin,
    );
    final spaceAbove = math.max(0.0, anchorRect.top - gap - margin);
    final openUp = preferUp
        ? (spaceAbove >= estimatedHeight || spaceAbove >= spaceBelow)
        : (spaceBelow < estimatedHeight && spaceAbove > spaceBelow);
    final maxHeight = math.min(
      340.0,
      openUp ? spaceAbove : spaceBelow,
    );
    final menuWidth = width.clamp(140.0, overlaySize.width - 20.0).toDouble();
    final left = anchorRect.left
        .clamp(margin, math.max(margin, overlaySize.width - menuWidth - margin))
        .toDouble();
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final menu = FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: .96, end: 1.0).animate(curved),
        alignment: openUp ? Alignment.bottomLeft : Alignment.topLeft,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: menuWidth,
            constraints: BoxConstraints(maxHeight: math.max(48.0, maxHeight)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dark
                    ? colors.outlineVariant.withValues(alpha: .9)
                    : colors.outlineVariant,
              ),
              boxShadow: [
                BoxShadow(
                  color: dark
                      ? const Color(0x5a000000)
                      : const Color(0x1e253445),
                  blurRadius: 22,
                  spreadRadius: -2,
                  offset: Offset(0, openUp ? -6 : 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in entries)
                      if (entry.isDivider)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Container(
                            height: 1,
                            color: colors.outlineVariant,
                          ),
                        )
                      else
                        _JournalMenuItemRow(
                          label: entry.label,
                          icon: entry.icon,
                          selected: entry.selected,
                          onTap: () => Navigator.of(context).pop(entry.value),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        if (openUp)
          Positioned(
            left: left,
            bottom: overlaySize.height - anchorRect.top + gap,
            child: menu,
          )
        else
          Positioned(
            left: left,
            top: anchorRect.bottom + gap,
            child: menu,
          ),
      ],
    );
  }
}

class _JournalMenuItemRow extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _JournalMenuItemRow({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_JournalMenuItemRow> createState() => _JournalMenuItemRowState();
}

class _JournalMenuItemRowState extends State<_JournalMenuItemRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final fill = widget.selected
        ? colors.primaryContainer
        : _hovered
        ? colors.onSurface.withValues(alpha: .055)
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 16,
                  color: widget.selected
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: widget.selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 15, color: colors.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-bleed bottom horizon Studio Ghibli illustration that anchors flush to
/// the left divider, right edge, and bottom window edge while its upper sky
/// dissolves seamlessly into the notebook paper canvas (zero box, zero seam).
class BottomHorizonScene extends StatelessWidget {
  final String scene;
  final double height;
  final Alignment alignment;

  const BottomHorizonScene({
    super.key,
    required this.scene,
    this.height = 220,
    this.alignment = const Alignment(0, .35),
  });

  @override
  Widget build(BuildContext context) {
    final dark = context.palette.brightness == Brightness.dark;
    final paper = Theme.of(context).scaffoldBackgroundColor;
    final asset = 'assets/$scene-${dark ? 'night' : 'day'}.jpg';
    return ExcludeSemantics(
      child: IgnorePointer(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: dark ? .70 : .78,
                child: AnimatedSwitcher(
                  duration: context.motion,
                  child: Image.asset(
                    asset,
                    key: ValueKey(asset),
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    alignment: alignment,
                    excludeFromSemantics: true,
                    gaplessPlayback: true,
                  ),
                ),
              ),
              // Long, silky top gradient so the upper sky melts invisibly into paper.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.26, 0.56, 0.84, 1.0],
                    colors: [
                      paper,
                      paper.withValues(alpha: .90),
                      paper.withValues(alpha: .42),
                      paper.withValues(alpha: .08),
                      paper.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact macOS-inspired warm-paper calendar date picker.
Future<DateTime?> showJournalDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) => showJournalDialog<DateTime>(
  context: context,
  barrierColor: const Color(0x36142030),
  builder: (context) => _JournalDatePickerDialog(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: helpText,
  ),
);

class _JournalDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;

  const _JournalDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
  });

  @override
  State<_JournalDatePickerDialog> createState() =>
      _JournalDatePickerDialogState();
}

class _JournalDatePickerDialogState extends State<_JournalDatePickerDialog> {
  late DateTime _selected;
  late DateTime _month;
  bool _pickingYear = false;

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _selected = _dayOnly(widget.initialDate);
    _month = DateTime(_selected.year, _selected.month, 1);
  }

  bool _inRange(DateTime day) {
    final first = _dayOnly(widget.firstDate);
    final last = _dayOnly(widget.lastDate);
    return !day.isBefore(first) && !day.isAfter(last);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  void _pick(DateTime day) {
    final target = _dayOnly(day);
    if (!_inRange(target)) return;
    Navigator.of(context).pop(target);
  }

  List<DateTime> _calendarDays() {
    final firstOfMonth = DateTime(_month.year, _month.month, 1);
    final leading = firstOfMonth.weekday - 1;
    final start = DateTime(
      firstOfMonth.year,
      firstOfMonth.month,
      1 - leading,
    );
    return List.generate(
      42,
      (i) => DateTime(start.year, start.month, start.day + i),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final today = _dayOnly(DateTime.now());
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final nextMonday = DateTime(
      today.year,
      today.month,
      today.day + (8 - today.weekday),
    );
    final days = _calendarDays();

    Widget quickChip(String label, DateTime target) {
      final enabled = _inRange(target);
      final active = target == _selected;
      return InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? () => _pick(target) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: active
                ? colors.primaryContainer
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? colors.primary.withValues(alpha: .35)
                  : colors.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: !enabled
                  ? colors.onSurfaceVariant.withValues(alpha: .4)
                  : active
                  ? colors.onPrimaryContainer
                  : colors.onSurface,
            ),
          ),
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 332,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x66000000) : const Color(0x1f253445),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.helpText != null) ...[
              Text(
                widget.helpText!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _pickingYear = !_pickingYear),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          dtr(
                            '${_month.year}年 ${_month.month}月',
                            '${formatDesktopMonthDay(DateTime(_month.year, _month.month, 1)).split(' ').first} ${_month.year}',
                            '${_month.year}年 ${_month.month}月',
                            '${_month.year}년 ${_month.month}월',
                          ),
                          style: Journal.heading(17).copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _pickingYear
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (!_pickingYear) ...[
                  IconButton(
                    tooltip: dtr('上个月', 'Previous month', '前の月', '이전 달'),
                    onPressed: () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: dtr('下个月', 'Next month', '次の月', '다음 달'),
                    onPressed: () => _shiftMonth(1),
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                quickChip(dtr('今天', 'Today', '今日', '오늘'), today),
                quickChip(dtr('明天', 'Tomorrow', '明日', '내일'), tomorrow),
                quickChip(dtr('下周一', 'Next Mon', '来週月曜', '다음 주 월요일'), nextMonday),
              ],
            ),
            const SizedBox(height: 12),
            if (_pickingYear)
              SizedBox(
                height: 236,
                child: GridView.builder(
                  itemCount: 25,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    childAspectRatio: 2.2,
                  ),
                  itemBuilder: (context, index) {
                    final year = today.year - 5 + index;
                    final current = year == _month.year;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() {
                        _month = DateTime(year, _month.month, 1);
                        _pickingYear = false;
                      }),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: current
                              ? colors.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$year',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: current
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: current
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )
            else ...[
              Row(
                children: [
                  for (final name in desktopShortWeekdays())
                    Expanded(
                      child: Center(
                        child: Text(
                          name,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var row = 0; row < 6; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      for (final day in days.skip(row * 7).take(7))
                        Expanded(
                          child: _JournalCalendarCell(
                            day: day,
                            inMonth: day.month == _month.month,
                            selected: day == _selected,
                            isToday: day == today,
                            enabled: _inRange(day),
                            onTap: () => _pick(day),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 6),
            const JournalRule(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: _inRange(_selected) ? () => _pick(_selected) : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                  ),
                  child: Text(dtr('确定', 'OK', '決定', '확인')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalCalendarCell extends StatefulWidget {
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool isToday;
  final bool enabled;
  final VoidCallback onTap;

  const _JournalCalendarCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.isToday,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_JournalCalendarCell> createState() => _JournalCalendarCellState();
}

class _JournalCalendarCellState extends State<_JournalCalendarCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final fill = widget.selected
        ? colors.primary
        : _hovered && widget.enabled
        ? colors.primaryContainer.withValues(alpha: .65)
        : Colors.transparent;
    final textColor = !widget.enabled
        ? colors.onSurfaceVariant.withValues(alpha: .28)
        : widget.selected
        ? colors.onPrimary
        : widget.isToday
        ? colors.tertiary
        : widget.inMonth
        ? colors.onSurface
        : colors.onSurfaceVariant.withValues(alpha: .42);

    return Center(
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: widget.isToday && !widget.selected
                  ? Border.all(color: colors.tertiary, width: 1.3)
                  : null,
            ),
            child: Text(
              '${widget.day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: widget.selected || widget.isToday
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact macOS-inspired warm-paper time picker for task reminders.
Future<TimeOfDay?> showJournalTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
}) => showJournalDialog<TimeOfDay>(
  context: context,
  barrierColor: const Color(0x36142030),
  builder: (context) =>
      _JournalTimePickerDialog(initialTime: initialTime, helpText: helpText),
);

class _JournalTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String? helpText;

  const _JournalTimePickerDialog({required this.initialTime, this.helpText});

  @override
  State<_JournalTimePickerDialog> createState() =>
      _JournalTimePickerDialogState();
}

class _JournalTimePickerDialogState extends State<_JournalTimePickerDialog> {
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
  }

  String _pad(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    const presets = [
      (9, 0),
      (12, 0),
      (14, 0),
      (18, 0),
      (20, 0),
      (21, 30),
    ];

    Widget columnList({
      required String title,
      required int count,
      required int selected,
      required ValueChanged<int> onPick,
    }) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(title, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 6),
          Container(
            height: 184,
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(5),
              itemCount: count,
              itemBuilder: (context, index) {
                final active = index == selected;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onPick(index),
                  child: Container(
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _pad(index),
                      style: TextStyle(
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 312,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x66000000) : const Color(0x1f253445),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  widget.helpText ??
                      dtr('选择时间', 'Select time', '時刻を選択', '시간 선택'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Spacer(),
                Text(
                  '${_pad(_hour)} : ${_pad(_minute)}',
                  style: Journal.heading(20).copyWith(
                    color: colors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (h, m) in presets)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() {
                      _hour = h;
                      _minute = m;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _hour == h && _minute == m
                            ? colors.primaryContainer
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Text(
                        '${_pad(h)}:${_pad(m)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          fontWeight: _hour == h && _minute == m
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _hour == h && _minute == m
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                columnList(
                  title: dtr('时', 'Hour', '時', '시'),
                  count: 24,
                  selected: _hour,
                  onPick: (v) => setState(() => _hour = v),
                ),
                const SizedBox(width: 12),
                columnList(
                  title: dtr('分', 'Min', '分', '분'),
                  count: 60,
                  selected: _minute,
                  onPick: (v) => setState(() => _minute = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const JournalRule(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(dtr('取消', 'Cancel', 'キャンセル', '취소')),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(TimeOfDay(hour: _hour, minute: _minute)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                  ),
                  child: Text(dtr('确定', 'OK', '決定', '확인')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth height + fade + subtle vertical glide collapsible container.
/// Unmounts [child] once fully collapsed so closed sections remain invisible
/// to focus traversal, hit-testing, semantics, and widget tests.
class JournalCollapsible extends StatefulWidget {
  final bool expanded;
  final Widget child;
  final bool reduceMotion;
  final Duration duration;
  final Duration reverseDuration;

  const JournalCollapsible({
    super.key,
    required this.expanded,
    required this.child,
    this.reduceMotion = false,
    this.duration = const Duration(milliseconds: 240),
    this.reverseDuration = const Duration(milliseconds: 200),
  });

  @override
  State<JournalCollapsible> createState() => _JournalCollapsibleState();
}

class _JournalCollapsibleState extends State<JournalCollapsible>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _sizeAnimation;
  late final CurvedAnimation _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: widget.expanded ? 1.0 : 0.0,
      duration: widget.duration,
      reverseDuration: widget.reverseDuration,
    )..addStatusListener(_handleStatus);
    _sizeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.85, curve: Curves.easeIn),
    );
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant JournalCollapsible oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    _controller.reverseDuration = widget.reverseDuration;
    if (widget.expanded != oldWidget.expanded) {
      final instant =
          widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
      if (instant) {
        _controller.value = widget.expanded ? 1.0 : 0.0;
      } else if (widget.expanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _sizeAnimation.dispose();
    _fadeAnimation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.expanded && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final sizeT = _sizeAnimation.value.clamp(0.0, 1.0);
          final fadeT = _fadeAnimation.value.clamp(0.0, 1.0);
          return Align(
            alignment: Alignment.topCenter,
            heightFactor: sizeT,
            child: Opacity(
              opacity: fadeT,
              child: Transform.translate(
                offset: Offset(0, (1 - sizeT) * -6),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}
