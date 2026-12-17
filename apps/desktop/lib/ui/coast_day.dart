import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'journal_theme.dart';
import 'window_chrome.dart';

/// The image spans the work area. Both columns start above its bottom edge.
class CoastDay extends StatelessWidget {
  final Size window;
  final DateTime date;
  final int? pending;
  final VoidCallback? onToday, onAdd;
  final Widget child;

  const CoastDay({
    super.key,
    required this.window,
    required this.date,
    required this.pending,
    required this.onToday,
    required this.onAdd,
    required this.child,
  });

  static double gutter(double width) => width < 760
      ? 16
      : width <= 1120
      ? 23
      : (width * .03).clamp(28, 52);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // The small-window scrolling sheet can be taller than the actual window.
      final visibleHeight = math.min(window.height, box.maxHeight);
      final height = math.min(
        (box.maxWidth * .254).clamp(215.0, 365.0),
        math.max(142.0, visibleHeight * .33),
      );
      final inset = gutter(window.width);
      final short = height < 195;
      final narrow = box.maxWidth < 850;
      final overlap = short ? 16.0 : 23.0;
      final dark = context.palette.brightness == Brightness.dark;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: height,
            child: ColoredBox(
              color: dark ? const Color(0xff1f3662) : const Color(0xff589fc5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    dark ? 'assets/coast-night.webp' : 'assets/coast-day.webp',
                    key: const Key('coast-image'),
                    fit: BoxFit.cover,
                    alignment: Alignment(window.width < 960 ? .6 : 0, -.16),
                    excludeFromSemantics: true,
                    gaplessPlayback: true,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: const Alignment(-1, -.55),
                        end: Alignment(narrow ? .38 : -.08, .42),
                        colors: dark
                            ? const [
                                Color(0x72122345),
                                Color(0x33122345),
                                Color(0x00122345),
                              ]
                            : narrow
                            ? const [
                                Color(0xaf0c355f),
                                Color(0x9916426a),
                                Color(0x0016426a),
                              ]
                            : const [
                                Color(0x900c355f),
                                Color(0x5516426a),
                                Color(0x0016426a),
                              ],
                      ),
                    ),
                  ),
                  const WindowDragArea(),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      short ? 14 : height * .14,
                      inset,
                      overlap + 7,
                    ),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _heading(height, short),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            left: inset,
            right: inset,
            top: height - overlap,
            bottom: short ? 8 : 16,
            child: child,
          ),
        ],
      );
    },
  );

  Widget _heading(double height, bool short) {
    final weekday = '一二三四五六日'[date.weekday - 1];
    final label = '${date.month}月${date.day}日';
    final fontSize = short ? 32.0 : (height * .18).clamp(37.0, 58.0);
    final button = FilledButton.styleFrom(
      backgroundColor: const Color(0xfffffdf2),
      foregroundColor: const Color(0xff254766),
      minimumSize: const Size(0, 37),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: const Color(0x50143859),
    );
    final subtitle = onToday == null
        ? '$label  星期$weekday'
        : '${date.year}年 · 星期$weekday';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          onToday == null ? '今天' : label,
          style: Journal.brand.copyWith(
            color: Colors.white,
            height: 1.15,
            fontSize: fontSize,
            letterSpacing: fontSize * .055,
            fontWeight: FontWeight.w500,
            shadows: const [
              Shadow(
                color: Color(0x85143451),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
              Shadow(
                color: Color(0x800d3869),
                blurRadius: 16,
                offset: Offset(0, 3),
              ),
            ],
          ),
        ),
        SizedBox(height: short ? 3 : 8),
        Text(
          pending == null
              ? subtitle
              : '$subtitle  ·  ${pending == 0 ? '已全部完成' : '$pending 件待完成'}',
          style: TextStyle(
            color: Colors.white,
            fontSize: short ? 13 : 15,
            height: 1.5,
            fontWeight: FontWeight.w500,
            letterSpacing: .65,
            shadows: const [
              Shadow(
                color: Color(0xe0143f6e),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
        SizedBox(height: short ? 8 : 18),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onToday != null) ...[
              FilledButton(
                style: button,
                onPressed: onToday,
                child: const Text('回到今天'),
              ),
              const SizedBox(width: 8),
            ],
            FilledButton.icon(
              style: button,
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 17),
              label: const Text('添加任务'),
            ),
          ],
        ),
      ],
    );
  }
}
