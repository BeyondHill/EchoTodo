import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../i18n/app_locale.dart';
import 'journal_theme.dart';
import 'window_chrome.dart';

/// The image spans the work area. Both columns start above its bottom edge.
class CoastDay extends StatelessWidget {
  final Size window;
  final DateTime date;
  final int? pending;
  final String? lunarLabel;
  final String? echoQuote;
  final VoidCallback? onToday, onAdd, onOpenReview;
  final Widget child;

  const CoastDay({
    super.key,
    required this.window,
    required this.date,
    required this.pending,
    required this.onToday,
    required this.onAdd,
    required this.child,
    this.lunarLabel,
    this.echoQuote,
    this.onOpenReview,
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
        (box.maxWidth * .208).clamp(180.0, 286.0),
        math.max(134.0, visibleHeight * .265),
      );
      final inset = gutter(window.width);
      final short = height < 185;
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
                      short ? 10 : height * .11,
                      inset,
                      overlap + 6,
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
    final label = formatDesktopMonthDay(date);
    final weekdayText = formatDesktopWeekdayLong(date);
    final fontSize = short ? 30.0 : (height * .195).clamp(34.0, 50.0);
    final button = FilledButton.styleFrom(
      backgroundColor: const Color(0xfffffdf2),
      foregroundColor: const Color(0xff254766),
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: const Color(0x50143859),
    );
    final baseDate = onToday == null
        ? '$label  $weekdayText'
        : '${formatDesktopYearLabel(date)} · $weekdayText';
    final subtitle = (lunarLabel != null && lunarLabel!.isNotEmpty)
        ? '$baseDate  ·  $lunarLabel'
        : baseDate;
    final quote = echoQuote?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          onToday == null ? dtr('今天', 'Today', '今日', '오늘') : label,
          style: Journal.brand.copyWith(
            color: Colors.white,
            height: 1.12,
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
        SizedBox(height: short ? 2 : 5),
        Text(
          pending == null
              ? subtitle
              : '$subtitle  ·  ${pending == 0 ? dtr('已全部完成', 'All done', 'すべて完了', '모두 완료') : dtr('$pending 件待完成', '$pending pending', '残り $pending 件', '$pending개 남음')}',
          style: TextStyle(
            color: Colors.white,
            fontSize: short ? 12.5 : 14.5,
            height: 1.45,
            fontWeight: FontWeight.w500,
            letterSpacing: .5,
            shadows: const [
              Shadow(
                color: Color(0xe0143f6e),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
        SizedBox(height: short ? 7 : 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (onToday != null)
              FilledButton(
                style: button,
                onPressed: onToday,
                child: Text(dtr('回到今天', 'Today', '今日へ戻る', '오늘로 이동')),
              ),
            FilledButton.icon(
              style: button,
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 16),
              label: Text(dtr('添加任务', 'Add Task', 'タスクを追加', '할 일 추가')),
            ),
            if (quote.isNotEmpty)
              Material(
                color: const Color(0x5212263C),
                shape: const StadiumBorder(
                  side: BorderSide(color: Color(0x4DFFFFFF)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onOpenReview,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 13,
                            color: Color(0xFFFFE08A),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${dtr('昨日回响', 'Yesterday’s Echo', '昨日の響き', '어제의 울림')}：$quote',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
