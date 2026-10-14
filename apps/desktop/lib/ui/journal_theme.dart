import 'package:flutter/material.dart';

// Matches apps/web/src/sketch.css, which overrides the base Web theme.
abstract final class Journal {
  static const page = Color(0xffffffff), sidebar = Color(0xfffbfbf8);
  static const ink = Color(0xff30312f), muted = Color(0xff72736c);
  static const pencil = Color(0xff42433d), line = Color(0xffe4e4dd);
  static const butter = Color(0xfff9e5a0), soft = Color(0xfffff4ce);
  static const grass = Color(0xffd6e2af), paper = Color(0xfffffdf6);
  static const corners = BorderRadius.only(
    topLeft: Radius.circular(12),
    topRight: Radius.circular(17),
    bottomLeft: Radius.circular(15),
    bottomRight: Radius.circular(13),
  );
  static TextStyle heading(double size) => TextStyle(
    fontFamily: 'KaiTi',
    fontFamilyFallback: const ['STKaiti', 'Songti SC', 'SimSun', 'serif'],
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: ink,
    height: 1.4,
  );
  static ThemeData get theme {
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(10),
        topRight: Radius.circular(14),
        bottomLeft: Radius.circular(13),
        bottomRight: Radius.circular(11),
      ),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: const BorderSide(color: Color(0xffc4c6b7)),
    );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'Microsoft YaHei',
      fontFamilyFallback: const ['PingFang SC', 'Segoe UI', 'sans-serif'],
      scaffoldBackgroundColor: page,
      colorScheme: const ColorScheme.light(
        primary: ink,
        onPrimary: Colors.white,
        primaryContainer: soft,
        onPrimaryContainer: ink,
        secondary: grass,
        onSecondary: ink,
        secondaryContainer: grass,
        onSecondaryContainer: ink,
        surface: page,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceTint: Colors.transparent,
        outline: line,
        outlineVariant: line,
        error: Color(0xff92503c),
        errorContainer: Color(0xfffff7ed),
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: ink, displayColor: ink)
          .copyWith(
            bodyMedium: const TextStyle(fontSize: 13, height: 1.7, color: ink),
            bodySmall: const TextStyle(fontSize: 11, height: 1.8, color: muted),
            titleMedium: heading(19),
            titleLarge: heading(21),
            headlineSmall: heading(27),
            headlineMedium: heading(36),
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: shape,
          side: const BorderSide(color: pencil, width: 1.5),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: Colors.white,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: shape,
          side: const BorderSide(color: Color(0xff77786e)),
          textStyle: const TextStyle(fontSize: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xff565a43),
          textStyle: const TextStyle(fontSize: 12),
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: muted,
          minimumSize: const Size(32, 32),
          padding: const EdgeInsets.all(6),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? butter : Colors.white,
        ),
        checkColor: const WidgetStatePropertyAll(ink),
        side: const BorderSide(color: Color(0xff626457), width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: pencil, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        labelStyle: const TextStyle(fontSize: 12, color: muted),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xff888a7e)),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: Colors.white,
        selectedColor: soft,
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        showCheckmark: false,
        labelStyle: const TextStyle(fontSize: 12, color: ink),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xfffffef9),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: const BorderSide(color: Color(0xff5d6052), width: 1.5),
        ),
        titleTextStyle: heading(27),
      ),
      cardTheme: const CardThemeData(
        color: paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(color: Color(0xffb5b6a9)),
        ),
      ),
      dividerColor: line,
      splashFactory: NoSplash.splashFactory,
    );
  }
}

class Paper extends StatelessWidget {
  final Widget child;
  final Color color, border;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  const Paper({
    super.key,
    required this.child,
    this.color = Journal.paper,
    this.border = Journal.pencil,
    this.padding = const EdgeInsets.all(20),
    this.shadow = true,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: Journal.corners,
      border: Border.all(color: border, width: 1.3),
      boxShadow: shadow
          ? const [BoxShadow(color: Color(0xffefeee2), offset: Offset(3, 3))]
          : null,
    ),
    child: child,
  );
}

class JournalTitle extends StatelessWidget {
  final String title;
  final double size;
  const JournalTitle(this.title, {super.key, this.size = 36});
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 0,
        bottom: 4,
        child: Transform.rotate(
          angle: -.035,
          child: Container(
            width: size * 2,
            height: 10,
            decoration: BoxDecoration(
              color: Journal.butter,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
      ),
      Text(title, style: Journal.heading(size)),
    ],
  );
}

class DashedRule extends StatelessWidget {
  final Color color;
  final bool vertical;
  const DashedRule({
    super.key,
    this.color = Journal.line,
    this.vertical = false,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: vertical ? 1 : double.infinity,
    height: vertical ? double.infinity : 1,
    child: CustomPaint(painter: _DashPainter(color, vertical)),
  );
}

class _DashPainter extends CustomPainter {
  final Color color;
  final bool vertical;
  const _DashPainter(this.color, this.vertical);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final length = vertical ? size.height : size.width;
    for (double i = 0; i < length; i += 7) {
      final end = (i + 4).clamp(0, length).toDouble();
      canvas.drawLine(
        vertical ? Offset(0, i) : Offset(i, 0),
        vertical ? Offset(0, end) : Offset(end, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      color != old.color || vertical != old.vertical;
}

class ViewSwitch extends StatelessWidget {
  final Map<String, String> options;
  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;
  const ViewSwitch({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xfff3f3ee),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in options.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: TextButton(
                key: Key('layout-${entry.key}'),
                onPressed: enabled ? () => onChanged(entry.key) : null,
                style: TextButton.styleFrom(
                  backgroundColor: value == entry.key
                      ? Colors.white
                      : Colors.transparent,
                  foregroundColor: value == entry.key
                      ? Journal.ink
                      : Journal.muted,
                  minimumSize: const Size(60, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: Text(entry.value),
              ),
            ),
        ],
      ),
    ),
  );
}
