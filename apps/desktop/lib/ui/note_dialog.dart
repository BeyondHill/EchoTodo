import 'package:flutter/material.dart';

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
      shape: const RoundedRectangleBorder(),
      child: SizedBox(
        key: const Key('task-details'),
        width: 440,
        height: double.infinity,
        child: child,
      ),
    );
  }
}
