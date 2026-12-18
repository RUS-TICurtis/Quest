import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Top-pinned WhatsApp/Instagram-style segmented progress bar.
/// Drives the active segment at 60/120fps via [ValueListenableBuilder]
/// without rebuilding the parent story viewer tree.
class StorySegmentedProgressBar extends StatelessWidget {
  final int segmentCount;
  final int currentIndex;
  final ValueListenable<double> activeProgress;
  final double height;
  final double gap;

  const StorySegmentedProgressBar({
    super.key,
    required this.segmentCount,
    required this.currentIndex,
    required this.activeProgress,
    this.height = 2.5,
    this.gap = 3.0,
  });

  @override
  Widget build(BuildContext context) {
    if (segmentCount <= 0) return const SizedBox.shrink();

    return Row(
      children: List.generate(segmentCount, (index) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index == segmentCount - 1 ? 0 : gap),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2.0),
              child: SizedBox(
                height: height,
                child: _buildSegment(index),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildSegment(int index) {
    if (index < currentIndex) {
      return const ColoredBox(color: Colors.white);
    }
    if (index > currentIndex) {
      return ColoredBox(color: Colors.white.withValues(alpha: 0.35));
    }

    return ValueListenableBuilder<double>(
      valueListenable: activeProgress,
      builder: (context, value, _) {
        return LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: height,
          backgroundColor: Colors.white.withValues(alpha: 0.35),
          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
        );
      },
    );
  }
}
