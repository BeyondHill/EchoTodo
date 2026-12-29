import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../i18n/app_locale.dart';
import 'journal_theme.dart';

class NativeWindowBridge {
  static const _channel = MethodChannel('dev.echotodo/window');
  static final ValueNotifier<bool> maximized = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> minimizeToTray = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> miniMode = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> alwaysOnTop = ValueNotifier<bool>(false);
  static final ValueNotifier<double> opacity = ValueNotifier<double>(1.0);
  static VoidCallback? onQuickCapture;
  static bool _listening = false;

  static bool get isWindows => !kIsWeb && Platform.isWindows;

  static void _ensureListening() {
    if (!isWindows || _listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'maximizedChanged' && call.arguments is bool) {
        maximized.value = call.arguments as bool;
      } else if (call.method == 'miniModeChanged' && call.arguments is bool) {
        miniMode.value = call.arguments as bool;
      } else if (call.method == 'alwaysOnTopChanged' &&
          call.arguments is bool) {
        alwaysOnTop.value = call.arguments as bool;
      } else if (call.method == 'quickCapture') {
        onQuickCapture?.call();
      }
    });
  }

  static Future<void> setMiniMode(bool enabled) async {
    _ensureListening();
    if (!isWindows) {
      miniMode.value = enabled;
      alwaysOnTop.value = enabled;
      if (!enabled) opacity.value = 1.0;
      return;
    }
    if (!enabled) opacity.value = 1.0;
    try {
      await _channel.invokeMethod<bool>('setMiniMode', enabled);
    } catch (_) {
      miniMode.value = enabled;
      alwaysOnTop.value = enabled;
    }
  }

  static Future<void> setAlwaysOnTop(bool enabled) async {
    alwaysOnTop.value = enabled;
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<bool>('setAlwaysOnTop', enabled);
    } catch (_) {}
  }

  static Future<void> setOpacity(double value) async {
    final clamped = value.clamp(0.55, 1.0);
    opacity.value = clamped;
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<double>('setOpacity', clamped);
    } catch (_) {}
  }

  static Future<void> setMinimizeToTray(bool enabled) async {
    minimizeToTray.value = enabled;
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<bool>('setMinimizeToTray', enabled);
    } catch (_) {}
  }

  static Future<void> exitApp() async {
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<void>('exitApp');
    } catch (_) {}
  }

  static Future<void> startDrag() async {
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<void>('startDrag');
    } catch (_) {}
  }

  static Future<void> startResize(String edge) async {
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<void>('startResize', edge);
    } catch (_) {}
  }

  static Future<void> minimize() async {
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<void>('minimize');
    } catch (_) {}
  }

  static Future<bool> toggleMaximize() async {
    if (!isWindows) return false;
    try {
      final next = await _channel.invokeMethod<bool>('toggleMaximize') ?? false;
      maximized.value = next;
      return next;
    } catch (_) {
      return maximized.value;
    }
  }

  static Future<bool> syncMaximized() async {
    if (!isWindows) return false;
    _ensureListening();
    try {
      final next = await _channel.invokeMethod<bool>('isMaximized') ?? false;
      maximized.value = next;
      return next;
    } catch (_) {
      return maximized.value;
    }
  }

  static Future<void> close() async {
    if (!isWindows) return;
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {}
  }
}

/// Non-overlapping drag-to-move and double-click-to-maximize region for Windows.
class WindowDragArea extends StatelessWidget {
  final Widget? child;
  final VoidCallback? onDoubleTap;

  const WindowDragArea({super.key, this.child, this.onDoubleTap});

  @override
  Widget build(BuildContext context) {
    if (!NativeWindowBridge.isWindows) {
      return child ?? const SizedBox.shrink();
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => NativeWindowBridge.startDrag(),
      onDoubleTap: onDoubleTap ?? NativeWindowBridge.toggleMaximize,
      child: child ?? const SizedBox.expand(),
    );
  }
}

/// Floating macOS-inspired soft rounded window controls on Windows.
class WindowChromeOverlay extends StatefulWidget {
  final Widget child;
  final bool overHero;

  const WindowChromeOverlay({
    super.key,
    required this.child,
    this.overHero = false,
  });

  @override
  State<WindowChromeOverlay> createState() => _WindowChromeOverlayState();
}

class _WindowChromeOverlayState extends State<WindowChromeOverlay> {
  @override
  void initState() {
    super.initState();
    NativeWindowBridge.syncMaximized();
  }

  @override
  Widget build(BuildContext context) {
    if (!NativeWindowBridge.isWindows) return widget.child;
    final dark = context.palette.brightness == Brightness.dark;
    final pillFill = widget.overHero
        ? (dark ? const Color(0x66162235) : const Color(0x88fffdf8))
        : (dark ? const Color(0x99202b3d) : const Color(0xb8fffdf8));
    final pillBorder = widget.overHero
        ? (dark ? const Color(0x38ffffff) : const Color(0x66ffffff))
        : context.palette.outlineVariant.withValues(alpha: .85);
    final iconColor = dark
        ? const Color(0xffeaf0f8)
        : const Color(0xff2c3e50);

    return ValueListenableBuilder<bool>(
      valueListenable: NativeWindowBridge.miniMode,
      builder: (context, mini, _) => ValueListenableBuilder<bool>(
        valueListenable: NativeWindowBridge.maximized,
        builder: (context, maximized, _) {
          final radius = maximized && !mini
              ? BorderRadius.zero
              : BorderRadius.circular(14);
          final frameBorder = dark
              ? const Color(0x2effffff)
              : const Color(0x22253445);
          return Stack(
            children: [
              ClipRRect(
                key: const Key('window-chrome-body'),
                borderRadius: radius,
                child: widget.child,
              ),
              if (!mini)
                Positioned.fill(
                  key: const Key('window-chrome-border'),
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: maximized
                              ? null
                              : Border.all(color: frameBorder, width: 1),
                        ),
                      ),
                    ),
                  ),
                ),
              if (!mini)
                // Floating macOS-inspired rounded pill controls at top-right.
                Positioned(
                  key: const Key('window-chrome-controls'),
                  top: 10,
                  right: 12,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        key: const Key('window-controls-pill'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: pillFill,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: pillBorder, width: 1),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _WindowDotButton(
                              key: const Key('window-mini-mode'),
                              tooltip: dtr(
                                '右上角悬浮便签',
                                'Floating Sticky Note',
                                '右上常駐付箋モード',
                                '우측 상단 스티커 메모',
                              ),
                              icon: Icons.picture_in_picture_alt_rounded,
                              iconSize: 13,
                              iconColor: iconColor,
                              hoverFill: const Color(0xff5b9bd5),
                              hoverIconColor: Colors.white,
                              onPressed: () =>
                                  NativeWindowBridge.setMiniMode(true),
                            ),
                            const SizedBox(width: 4),
                            _WindowDotButton(
                              key: const Key('window-minimize'),
                              tooltip: dtr('最小化', 'Minimize', '最小化', '최소화'),
                              icon: Icons.remove_rounded,
                              iconColor: iconColor,
                              hoverFill: const Color(0xfff4bd50),
                              hoverIconColor: const Color(0xff5a3c00),
                              onPressed: NativeWindowBridge.minimize,
                            ),
                            const SizedBox(width: 4),
                            _WindowDotButton(
                              key: const Key('window-maximize'),
                              tooltip: maximized
                                  ? dtr('还原窗口', 'Restore', '元に戻す', '이전 크기로')
                                  : dtr('最大化', 'Maximize', '最大化', '최대화'),
                              icon: maximized
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              iconSize: 12,
                              iconColor: iconColor,
                              hoverFill: const Color(0xff62c554),
                              hoverIconColor: const Color(0xff12440b),
                              onPressed: NativeWindowBridge.toggleMaximize,
                            ),
                            const SizedBox(width: 4),
                            _WindowDotButton(
                              key: const Key('window-close'),
                              tooltip: dtr('关闭', 'Close', '閉じる', '닫기'),
                              icon: Icons.close_rounded,
                              iconColor: iconColor,
                              hoverFill: const Color(0xffed6a5e),
                              hoverIconColor: Colors.white,
                              onPressed: NativeWindowBridge.close,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _WindowDotButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final Color hoverFill;
  final Color hoverIconColor;
  final VoidCallback onPressed;

  const _WindowDotButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.iconSize = 14,
    required this.iconColor,
    required this.hoverFill,
    required this.hoverIconColor,
    required this.onPressed,
  });

  @override
  State<_WindowDotButton> createState() => _WindowDotButtonState();
}

class _WindowDotButtonState extends State<_WindowDotButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.tooltip,
    excludeSemantics: true,
    child: Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: _hovered
                  ? widget.hoverFill
                  : widget.iconColor.withValues(alpha: .08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hovered ? widget.hoverIconColor : widget.iconColor,
            ),
          ),
        ),
      ),
    ),
  );
}
