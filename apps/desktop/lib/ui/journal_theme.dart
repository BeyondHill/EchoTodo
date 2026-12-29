import 'package:flutter/material.dart';
import 'journal_ink.dart';

extension JournalColors on BuildContext {
  ColorScheme get palette => Theme.of(this).colorScheme;
  Color get muted => palette.onSurfaceVariant;
  Color get progressPaper => palette.brightness == Brightness.dark
      ? const Color(0xff243953)
      : const Color(0xffeaf3f7);
  Duration get motion => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : const Duration(milliseconds: 170);
}

abstract final class Journal {
  static const corners = BorderRadius.all(Radius.circular(15));
  static const highlight = Color(0xffffdc86);
  static const brand = TextStyle(
    fontFamily: 'KaiTi',
    fontFamilyFallback: [
      'STKaiti',
      'Songti SC',
      'SimSun',
      'Yu Mincho',
      'Hiragino Mincho ProN',
      'Malgun Gothic',
      'Georgia',
      'Microsoft YaHei',
      'PingFang SC',
      'serif',
    ],
    fontSize: 26,
    fontWeight: FontWeight.w700,
  );
  static TextStyle heading(double size) =>
      TextStyle(fontSize: size, fontWeight: FontWeight.w600, height: 1.4);
  static final theme = _theme(Brightness.light);
  static final darkTheme = _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    Color tone(int day, int night) => Color(dark ? night : day);
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xff285e89),
          brightness: brightness,
        ).copyWith(
          primary: tone(0xff285e89, 0xffa5d4f6),
          onPrimary: tone(0xffffffff, 0xff142e44),
          primaryContainer: tone(0xffe5eff6, 0xff314864),
          onPrimaryContainer: tone(0xff254766, 0xffe3f0fc),
          secondary: tone(0xffa35f2a, 0xffffbc78),
          secondaryContainer: tone(0xfffff0bf, 0xff483a22),
          onSecondaryContainer: tone(0xff755016, 0xffffe7ac),
          tertiary: tone(0xffb04c36, 0xffffae91),
          tertiaryContainer: tone(0xfffbe9dc, 0xff493635),
          onTertiaryContainer: tone(0xff973e2d, 0xffffbca4),
          surface: tone(0xfffffefa, 0xff242f41),
          surfaceContainerLow: tone(0xfff8f5eb, 0xff1d2738),
          surfaceContainerHighest: tone(0xffe4e3da, 0xff3e4b60),
          surfaceTint: Colors.transparent,
          onSurface: tone(0xff2b3d50, 0xfff8f2e5),
          onSurfaceVariant: tone(0xff637080, 0xffbdc6d3),
          outline: tone(0xff81909e, 0xff9bacc3),
          outlineVariant: tone(0xffe3e3da, 0xff3e4b60),
          error: tone(0xffae4c3b, 0xffffb5a8),
          errorContainer: tone(0xffffede8, 0xff4c2b27),
          onErrorContainer: tone(0xff8b3b2e, 0xffffd2ca),
        );
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      brightness: brightness,
      fontFamily: 'Microsoft YaHei',
      fontFamilyFallback: const [
        'PingFang SC',
        'Yu Gothic UI',
        'Hiragino Sans',
        'Meiryo',
        'Malgun Gothic',
        'Apple SD Gothic Neo',
        'Segoe UI',
        'sans-serif',
      ],
      scaffoldBackgroundColor: tone(0xfffcfaf4, 0xff171f2e),
    );
    TextStyle themedHeading(double size) => TextStyle(
      fontFamily: 'Microsoft YaHei',
      fontFamilyFallback: const [
        'PingFang SC',
        'Yu Gothic UI',
        'Hiragino Sans',
        'Meiryo',
        'Malgun Gothic',
        'Apple SD Gothic Neo',
        'Segoe UI',
        'sans-serif',
      ],
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.4,
      color: colors.onSurface,
    );
    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface)
          .copyWith(
            bodyLarge: base.textTheme.bodyLarge!.copyWith(
              fontSize: 15,
              height: 1.5,
              color: colors.onSurface,
            ),
            bodyMedium: base.textTheme.bodyMedium!.copyWith(
              fontSize: 14,
              height: 1.55,
              color: colors.onSurface,
            ),
            bodySmall: base.textTheme.bodySmall!.copyWith(
              fontSize: 12,
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
            titleMedium: base.textTheme.titleMedium!.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: colors.onSurface,
            ),
            titleLarge: themedHeading(20),
            headlineSmall: themedHeading(23),
            headlineMedium: themedHeading(30),
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
          textStyle: base.textTheme.labelLarge!.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          backgroundColor: colors.surface,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(color: colors.outlineVariant),
          shape: shape,
          textStyle: base.textTheme.labelLarge!.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: shape,
          minimumSize: const Size(0, 32),
          textStyle: base.textTheme.labelLarge!.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.onSurfaceVariant,
          minimumSize: const Size.square(34),
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.all(6),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(
          color: colors.primary.withValues(alpha: .7),
          width: 1.45,
        ),
        shape: const InkCircleBorder(),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        isDense: true,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: colors.primary, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        hintStyle: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: colors.surface,
        selectedColor: colors.primaryContainer,
        side: BorderSide(color: colors.outlineVariant),
        shape: shape,
        showCheckmark: false,
        labelStyle: TextStyle(fontSize: 13, color: colors.onSurface),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: corners),
        titleTextStyle: themedHeading(23),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: dark ? const Color(0x55000000) : const Color(0x20253445),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant),
        ),
        elevation: 8,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: const WidgetStatePropertyAll(false),
        trackVisibility: const WidgetStatePropertyAll(false),
        thickness: const WidgetStatePropertyAll(5),
        radius: const Radius.circular(999),
        crossAxisMargin: 3,
        mainAxisMargin: 4,
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final base = colors.onSurfaceVariant;
          if (states.contains(WidgetState.dragged)) {
            return base.withValues(alpha: .52);
          }
          if (states.contains(WidgetState.hovered)) {
            return base.withValues(alpha: .38);
          }
          return base.withValues(alpha: .22);
        }),
      ),
      dividerColor: colors.outlineVariant,
      splashFactory: NoSplash.splashFactory,
    );
  }
}

class Paper extends StatelessWidget {
  final Widget child;
  final Color? color, border;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  const Paper({
    super.key,
    required this.child,
    this.color,
    this.border,
    this.padding = const EdgeInsets.all(20),
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? context.palette.surface,
      borderRadius: Journal.corners,
      border: Border.all(color: border ?? context.palette.outlineVariant),
      boxShadow: shadow
          ? const [
              BoxShadow(
                color: Color(0x0a41372c),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ]
          : null,
    ),
    child: child,
  );
}

class JournalTitle extends StatelessWidget {
  final String title;
  final double size;
  const JournalTitle(this.title, {super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: MarkerStroke(
      Journal.highlight.withValues(
        alpha: context.palette.brightness == Brightness.dark ? .31 : .88,
      ),
    ),
    child: Text(
      title,
      style: Journal.brand.copyWith(fontSize: size + 2, height: 1.3),
    ),
  );
}

class JournalRule extends StatelessWidget {
  final bool vertical;
  const JournalRule({super.key, this.vertical = false});
  @override
  Widget build(BuildContext context) => Container(
    width: vertical ? 1 : double.infinity,
    height: vertical ? double.infinity : 1,
    color: context.palette.outlineVariant,
  );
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
      color: context.palette.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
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
                      ? context.palette.surface
                      : Colors.transparent,
                  foregroundColor: value == entry.key
                      ? context.palette.primary
                      : context.muted,
                  minimumSize: const Size(62, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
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
