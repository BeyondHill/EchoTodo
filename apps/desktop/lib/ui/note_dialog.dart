import 'package:flutter/material.dart';
import 'journal_theme.dart';

class NoteDialog extends StatelessWidget {
  final Widget child;
  const NoteDialog({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Dialog(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -11,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Transform.rotate(
                angle: -.087,
                child: Container(
                  width: 60,
                  height: 23,
                  decoration: BoxDecoration(
                    color: Journal.butter.withValues(alpha: .78),
                    border: const Border.symmetric(
                      vertical: BorderSide(color: Color(0xffddcb91)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
