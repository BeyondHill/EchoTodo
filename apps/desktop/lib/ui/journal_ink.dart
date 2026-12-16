import 'package:flutter/material.dart';

/// Slightly tilted, starting at the top so the same line can show progress.
Path _loop(Rect r) {
  final x = r.left, y = r.top, w = r.width, h = r.height;
  return Path()
    ..moveTo(x + .49 * w, y + .02 * h)
    ..cubicTo(
      x + .78 * w,
      y - .04 * h,
      x + 1.02 * w,
      y + .13 * h,
      x + .99 * w,
      y + .48 * h,
    )
    ..cubicTo(
      x + .97 * w,
      y + .77 * h,
      x + .72 * w,
      y + 1.02 * h,
      x + .44 * w,
      y + .99 * h,
    )
    ..cubicTo(
      x + .12 * w,
      y + .98 * h,
      x - .04 * w,
      y + .77 * h,
      x + .02 * w,
      y + .48 * h,
    )
    ..cubicTo(
      x + .06 * w,
      y + .23 * h,
      x + .22 * w,
      y + .05 * h,
      x + .49 * w,
      y + .02 * h,
    )
    ..close();
}

Paint _pen(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..color = color
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width;

/// Keep Flutter's checkbox animation, focus treatment and accessibility.
class InkCircleBorder extends CircleBorder {
  const InkCircleBorder({super.side});

  @override
  bool get preferPaintInterior => false;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _loop(rect);

  @override
  InkCircleBorder copyWith({BorderSide? side, double? eccentricity}) =>
      InkCircleBorder(side: side ?? this.side);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || rect.isEmpty) return;
    canvas.drawPath(_loop(rect), _pen(side.color, side.width));
    final w = rect.width, x = rect.left, y = rect.top;
    canvas.drawPath(
      Path()
        ..moveTo(x + .01 * w, y + .32 * w)
        ..cubicTo(
          x + .08 * w,
          y + .12 * w,
          x + .43 * w,
          y - .12 * w,
          x + .72 * w,
          y + .065 * w,
        ),
      _pen(side.color.withValues(alpha: .62), side.width * .68),
    );
  }
}

class MarkerStroke extends CustomPainter {
  final Color color;
  const MarkerStroke(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(-2, h * .67)
        ..quadraticBezierTo(w * .53, h * .6, w + 5, h * .58)
        ..lineTo(w + 3, h * .73)
        ..lineTo(w + 4, h * .8)
        ..quadraticBezierTo(w * .51, h * .81, -4, h * .9)
        ..close(),
      Paint()..color = color,
    );
    canvas.drawLine(
      Offset(-2, h * .93),
      Offset(w * .79, h * .85),
      _pen(color, h * .03),
    );
  }

  @override
  bool shouldRepaint(MarkerStroke old) => old.color != color;
}

class ProgressRing extends CustomPainter {
  final Color color;
  final double ratio;
  const ProgressRing(this.color, this.ratio);

  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width - size.height;
    final bounds = Rect.fromLTWH(left, 0, size.height, size.height).deflate(3);
    final ring = _loop(bounds);
    canvas.drawPath(ring, _pen(color.withValues(alpha: .16), 5));
    final guide = _loop(
      bounds.shift(const Offset(1.5, -1)),
    ).computeMetrics().first;
    final dot = _pen(color.withValues(alpha: .55), 1.25);
    for (var d = 0.0; d < guide.length; d += 4.5) {
      canvas.drawPath(guide.extractPath(d, d + .6), dot);
    }
    if (ratio > 0) {
      final stroke = ring.computeMetrics().first;
      canvas.drawPath(
        stroke.extractPath(0, stroke.length * ratio),
        _pen(color, 5),
      );
    }
    // Wavy postmark lines connect the progress ring to the day's count.
    final wave = _pen(color.withValues(alpha: .22), 1.1);
    for (final y in [size.height * .4, size.height * .5, size.height * .6]) {
      final line = Path()..moveTo(left - 54, y);
      for (var step = 0; step < 3; step++) {
        line.relativeCubicTo(6, -7, 13, 7, 19, 0);
      }
      canvas.drawPath(line, wave);
    }
  }

  @override
  bool shouldRepaint(ProgressRing old) =>
      old.ratio != ratio || old.color != color;
}
