import 'package:flutter/material.dart';

/// Remembers the user's actual system keyboard height across chat screens so
/// the Compact Detent of [ExpandableEmojiSheet] matches the keyboard seamlessly.
class KeyboardHeightTracker {
  static double _savedHeight = 305.0;

  static double get compactHeight => _savedHeight;

  /// Call inside `build()` to capture non-zero keyboard heights cleanly.
  static void record(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset >= 180.0 && inset <= 440.0) {
      _savedHeight = inset;
    }
  }
}

/// Deterministic scroll-into-view helpers for `reverse: true` chat lists.
class ChatScrollSync {
  /// Preserves reading position when the bottom composer/picker changes height:
  /// - Near bottom (`offset <= 120`): keeps index 0 flush above composer.
  /// - Scrolled up reading history (`offset > 120`): compensates offset by
  ///   `heightDelta` so the exact message under the user's eyes stays stationary.
  static void preservePositionOnHeightDelta(
    ScrollController controller,
    double heightDelta,
  ) {
    if (!controller.hasClients || heightDelta == 0) return;
    final currentOffset = controller.offset;
    if (currentOffset <= 120.0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!controller.hasClients) return;
      final maxExtent = controller.position.maxScrollExtent;
      final target = (currentOffset + heightDelta).clamp(0.0, maxExtent);
      controller.jumpTo(target);
    });
  }

  /// Smoothly brings a swipe-to-reply target bubble into view if it is
  /// obscured behind the composer or open picker sheet.
  static void ensureReplyTargetVisible(BuildContext? targetContext) {
    if (targetContext == null || !targetContext.mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!targetContext.mounted) return;
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.78,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }
}
