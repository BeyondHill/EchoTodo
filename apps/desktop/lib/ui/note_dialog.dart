import 'package:flutter/material.dart';

/// Opens a modal dialog with a gentle macOS-style fade + scale + lift motion.
Future<T?> showJournalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool reduceMotion = false,
  Color barrierColor = const Color(0x3a142030),
}) {
  final instant = reduceMotion || MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor,
    transitionDuration: instant
        ? Duration.zero
        : const Duration(milliseconds: 210),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (_, animation, _, child) {
      if (instant) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .028),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: .95, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

class NoteDialog extends StatelessWidget {
  final Widget child;
  final bool sidePanel;
  const NoteDialog({super.key, required this.child, this.sidePanel = false});

  @override
  Widget build(BuildContext context) {
    if (!sidePanel || MediaQuery.sizeOf(context).width < 900)
      return Dialog(child: child);
    return Dialog(
      alignment: Alignment.centerRight,
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(18)),
      ),
      child: SizedBox(
        key: const Key('task-details'),
        width: 440,
        height: double.infinity,
        child: child,
      ),
    );
  }
}
