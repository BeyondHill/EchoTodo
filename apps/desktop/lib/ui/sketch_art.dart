import 'package:flutter/material.dart';

/// The same original vector artwork as Web's components/SketchArt.vue.
class SketchArt extends StatelessWidget {
  final String kind, building;
  final double width;
  const SketchArt({
    super.key,
    this.kind = 'buddy',
    this.building = 'house',
    this.width = 160,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width * 160 / 180,
    child: CustomPaint(painter: _SketchPainter(kind, building)),
  );
}

class _SketchPainter extends CustomPainter {
  final String kind, building;
  const _SketchPainter(this.kind, this.building);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 180, size.height / 160);
    void draw(
      String d, [
      int? fill,
      int stroke = 0xff353532,
      double width = 2.8,
    ]) {
      final path = _path(d);
      if (fill != null) canvas.drawPath(path, Paint()..color = Color(fill));
      canvas.drawPath(
        path,
        Paint()
          ..color = Color(stroke)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (kind == 'sprout') {
      draw(
        'M32 113 48 101 67 108 91 99 118 107 145 102 151 126 126 139 92 136 62 140 31 128Z',
        0xfff5e5b1,
      );
      draw('M88 110c4-21 8-34 3-55');
      draw('M91 78c-30 2-40-17-35-32 23 0 36 10 35 32Z', 0xffcddba0);
      draw('M93 62c0-23 17-36 37-33 1 23-14 36-37 33Z', 0xffdde7bc);
      draw('m70 119 13 2m24-3 12-2M44 127l10 2');
    } else if (kind == 'buddy') {
      canvas.drawOval(
        const Rect.fromLTWH(43, 141, 96, 10),
        Paint()..color = const Color(0xffeeede8),
      );
      draw('m71 130-2 13 15 1 2-14m20-1 2 14 16-1-5-14', 0xffeee9dc);
      draw(
        'M58 69C52 43 67 28 90 29c27-2 42 13 39 44l5 34c2 23-17 31-39 29-28 2-48-10-42-33Z',
        0xfffffdf5,
      );
      draw(
        'M89 29c-3-10-1-17 4-22m-3 14c-15 0-20-8-19-15 13-1 20 5 19 15Z',
        0xffcfdda1,
      );
      draw('M92 19c12-16 25-14 28-9-6 12-17 16-28 9Z', 0xffdce8b8);
      draw(
        'M59 78C41 68 43 57 37 56c-9 1-6 17 1 25 5 8 11 13 19 14',
        0xfffffdf5,
      );
      draw('m131 81 14-14m-16 25c14 4 22-2 21-11-1-6-7-8-12-6', 0xfffffdf5);
      draw('m146 56 8-17 6 3-8 18-5 3Z', 0xfff6d884);
      draw('m154 39 3-4 3 7m-14 14 6 3');
      draw('M69 105c17 5 34 5 49-1l-3 13-19-2-23 3Z', 0xfff7dfa0);
      draw('m110 117 5 9 6-2-5-11', 0xfff7dfa0);
      draw('M78 64v3m29-3v3', null, 0xff353532, 4);
      draw('M87 76q6 7 12-1');
      draw('m66 76 5 1m42-2 5-1', null, 0xffd8a08e, 5);
      draw('m24 139 3 5 4-10 4 9m107-3 4 3 4-7m-9-109 5-5m9 12 5 1');
      draw(
        'M23 28c6-4 10-1 9 5-3 7-10 6-12 1-1-2 0-4 3-6Z',
        0xffffe4a1,
        0xff353532,
        2,
      );
      draw('m17 19-3-3m17-4 1-4m8 16 5-2', null, 0xff353532, 2);
    } else {
      draw(
        'm13 131 3-16 6 7 2-11 7 9 5-10 5 10 7-6 4 7 8-8 5 7 7-8 5 8 10-6 6 7 8-9 6 8 9-7 4 8 8-6 7 8 7-9 7 7 7-10 5 12 7-7-1 27-30 4-29-2-33 3-31-3-23 1Z',
        0xffdfe8b9,
      );
      draw('M20 144c29 4 46-2 70 0 26 2 48 0 71-2', null, 0xffa1b469, 2);
      if (building == 'lighthouse') {
        draw('m77 68 4-39 23 1 5 39Z', 0xfffffdf5);
        draw('m81 30-4-6 33 1-6 5m-25 0V15l12-8 14 8v15', 0xfff8dfa0);
        draw('m76 16 33-1m-27 34 25 1m-17-18v11');
        draw('m60 28-9 4m68-3 10 3', null, 0xffc2cb94);
      } else if (building == 'garden') {
        draw(
          'M91 69V44m0 14c-16 3-24-5-24-16 14-1 23 5 24 16Zm1-12c0-16 9-23 21-21 0 14-8 21-21 21Z',
          0xffc9d999,
        );
        draw('m75 66 5 15 23 1 6-16Z', 0xffedcfb9);
        draw(
          'M57 58V42m-6-4c-6-10 7-14 9-5 7-5 13 6 4 8 3 8-10 11-10 3-9 2-10-9-3-6Z',
          0xfff7dfa0,
        );
      } else {
        draw('m63 69 2-29 27-21 28 24-2 26Z', 0xfffffdf5);
        draw('m57 42 35-28 34 29-7 7-27-22-29 20Z', 0xffeed0ba);
        draw('m86 68 1-19 12-1 1 20m7-32 6 1-1 8-6-1Z', 0xfff7e4ab);
        draw('m110 26 1-12 7 1-1 17');
      }
      draw('m84 108-1 21 12-1 1-20', 0xffe9dcc0);
      draw('m26 72 127 2-1 40-126-2Z', 0xfffff9e7);
      draw('m30 78 118 1m-117 28 116 2', null, 0xffe7d7ad, 2);
      draw('m33 132 4-5 4 5m76 0 4-6 4 4m21-3 3-7 4 7', null, 0xff353532, 2);
    }
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      kind != old.kind || building != old.building;
}

// Only the M/L/H/V/C/Q/Z commands used by the fixed shared artwork.
Path _path(String source) {
  final tokens = RegExp(
    r'[a-zA-Z]|-?\d+(?:\.\d+)?',
  ).allMatches(source).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0, command = 'M';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double number() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'[a-zA-Z]').hasMatch(tokens[i])) command = tokens[i++];
    final relative = command == command.toLowerCase();
    final upper = command.toUpperCase();
    if (upper == 'Z') {
      path.close();
      x = sx;
      y = sy;
      continue;
    }
    final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
    switch (upper) {
      case 'M':
      case 'L':
        x = number() + ox;
        y = number() + oy;
        if (upper == 'M') {
          path.moveTo(x, y);
          sx = x;
          sy = y;
          command = relative ? 'l' : 'L';
        } else {
          path.lineTo(x, y);
        }
      case 'H':
        x = number() + ox;
        path.lineTo(x, y);
      case 'V':
        y = number() + oy;
        path.lineTo(x, y);
      case 'C':
        final x1 = number() + ox,
            y1 = number() + oy,
            x2 = number() + ox,
            y2 = number() + oy;
        x = number() + ox;
        y = number() + oy;
        path.cubicTo(x1, y1, x2, y2, x, y);
      case 'Q':
        final x1 = number() + ox, y1 = number() + oy;
        x = number() + ox;
        y = number() + oy;
        path.quadraticBezierTo(x1, y1, x, y);
      default:
        throw FormatException('Unsupported sketch path: $command');
    }
  }
  return path;
}
