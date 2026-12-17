import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors.dart';

@immutable
class SnapGuideState {
  final bool snappedX;
  final bool snappedY;
  final bool snappedRotation;

  const SnapGuideState({
    this.snappedX = false,
    this.snappedY = false,
    this.snappedRotation = false,
  });

  static const none = SnapGuideState();

  bool get isActive => snappedX || snappedY || snappedRotation;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SnapGuideState &&
        other.snappedX == snappedX &&
        other.snappedY == snappedY &&
        other.snappedRotation == snappedRotation;
  }

  @override
  int get hashCode => Object.hash(snappedX, snappedY, snappedRotation);
}

/// Paints subtle glowing cyan/QuestBlue center alignment guides only while an
/// overlay is magnetically snapped.
class CaptionSnapGuides extends StatelessWidget {
  final ValueNotifier<SnapGuideState> notifier;

  const CaptionSnapGuides({
    super.key,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<SnapGuideState>(
        valueListenable: notifier,
        builder: (context, snap, _) {
          if (!snap.isActive) return const SizedBox.shrink();
          return CustomPaint(
            size: Size.infinite,
            painter: _SnapGuidesPainter(snap),
          );
        },
      ),
    );
  }
}

class _SnapGuidesPainter extends CustomPainter {
  final SnapGuideState snap;

  _SnapGuidesPainter(this.snap);

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..color = AppColors.questBlue.withValues(alpha: 0.35)
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final linePaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 1.5;

    if (snap.snappedX) {
      final cx = size.width / 2;
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), glowPaint);
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), linePaint);
    }

    if (snap.snappedY) {
      final cy = size.height / 2;
      canvas.drawLine(Offset(0, cy), Offset(size.width, cy), glowPaint);
      canvas.drawLine(Offset(0, cy), Offset(size.width, cy), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnapGuidesPainter oldDelegate) {
    return oldDelegate.snap != snap;
  }
}
