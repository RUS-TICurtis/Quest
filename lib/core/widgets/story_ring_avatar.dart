import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Visual mode for [StoryRingAvatar].
enum StoryRingMode {
  /// WhatsApp-style segmented arcs around the avatar (Stories tab).
  /// Each segment is colored individually (unseen vs. seen) clockwise from 12 o'clock.
  segmented,

  /// Snapchat-style continuous 360° ring (Chats list).
  /// Shows an unbroken ring when unviewed and supports live story thumbnail swap.
  continuous,
}

/// Reusable state-driven avatar ring widget for Stories and Chats.
///
/// - Unseen color defaults to `context.colors.questBlue`.
/// - Seen color defaults to muted gray (`context.colors.textMuted` at 55% alpha).
class StoryRingAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final double radius;
  final double fontSize;
  final double strokeWidth;
  final double gapWidth;
  final StoryRingMode mode;

  /// Per-story viewed flags in chronological order (`false` = unseen, `true` = seen).
  /// When empty, no ring is drawn (State 0).
  final List<bool> seenStates;

  /// Optional live preview image for the latest unviewed story
  /// (used in [StoryRingMode.continuous] when at least one segment is unseen).
  final String? unviewedThumbnailUrl;
  final String? unviewedLocalThumbnailPath;

  final Color? unseenColor;
  final Color? seenColor;

  /// Whether to hide the ring completely when all segments are viewed.
  /// Defaults to `false` in [StoryRingMode.segmented] and `true` in [StoryRingMode.continuous].
  final bool? hideRingWhenAllSeen;

  const StoryRingAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.radius = 24,
    this.fontSize = 16,
    this.strokeWidth = 2.4,
    this.gapWidth = 2.6,
    this.mode = StoryRingMode.segmented,
    this.seenStates = const [],
    this.unviewedThumbnailUrl,
    this.unviewedLocalThumbnailPath,
    this.unseenColor,
    this.seenColor,
    this.hideRingWhenAllSeen,
  });

  bool get _hasStories => seenStates.isNotEmpty;
  bool get _hasUnseen => seenStates.any((seen) => !seen);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final resolvedUnseen = unseenColor ?? colors.questBlue;
    final resolvedSeen = seenColor ?? colors.textMuted.withValues(alpha: 0.55);
    final shouldHideAllSeen =
        hideRingWhenAllSeen ?? (mode == StoryRingMode.continuous);

    final showRing = _hasStories && (_hasUnseen || !shouldHideAllSeen);
    final showLiveThumbnail = _hasUnseen &&
        ((unviewedThumbnailUrl != null && unviewedThumbnailUrl!.startsWith('http')) ||
            (unviewedLocalThumbnailPath != null &&
                unviewedLocalThumbnailPath!.isNotEmpty));

    final avatarChild = showLiveThumbnail
        ? _buildThumbnailOrAvatar(colors)
        : AppAvatar(
            name: name,
            avatarUrl: avatarUrl,
            radius: radius,
            fontSize: fontSize,
          );

    if (!showRing) {
      return SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Center(child: avatarChild),
      );
    }

    final outerSize = (radius + gapWidth + strokeWidth) * 2;
    return SizedBox(
      width: outerSize,
      height: outerSize,
      child: CustomPaint(
        painter: _StoryRingPainter(
          mode: mode,
          seenStates: seenStates,
          unseenColor: resolvedUnseen,
          seenColor: resolvedSeen,
          strokeWidth: strokeWidth,
        ),
        child: Center(
          child: SizedBox(
            width: radius * 2,
            height: radius * 2,
            child: avatarChild,
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnailOrAvatar(AppColorsExtension colors) {
    final fallback = AppAvatar(
      name: name,
      avatarUrl: avatarUrl,
      radius: radius,
      fontSize: fontSize,
    );

    final localPath = unviewedLocalThumbnailPath;
    if (localPath != null && localPath.isNotEmpty) {
      final file = File(localPath);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      }
    }

    final url = unviewedThumbnailUrl;
    if (url != null && url.startsWith('http')) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: url,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      );
    }

    return fallback;
  }
}

class _StoryRingPainter extends CustomPainter {
  final StoryRingMode mode;
  final List<bool> seenStates;
  final Color unseenColor;
  final Color seenColor;
  final double strokeWidth;

  const _StoryRingPainter({
    required this.mode,
    required this.seenStates,
    required this.unseenColor,
    required this.seenColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (seenStates.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final arcRadius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: arcRadius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final count = seenStates.length;

    // Continuous ring mode (Chats list) or single active segment.
    if (mode == StoryRingMode.continuous || count == 1) {
      final hasUnseen = seenStates.any((seen) => !seen);
      paint.color = hasUnseen ? unseenColor : seenColor;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, paint);
      return;
    }

    // Segmented mode (Stories tab): N equal arcs clockwise from 12 o'clock (-90°).
    // Gap shrinks smoothly for high counts so > ~50 items blend cleanly.
    const fullCircleDeg = 360.0;
    final gapDeg = (fullCircleDeg / (count * 4.0)).clamp(1.5, 4.0);
    final effectiveGapDeg = count > 50 ? 0.6 : gapDeg;
    final sweepDeg = (fullCircleDeg / count) - effectiveGapDeg;
    if (sweepDeg <= 0) return;

    final stepRad = ((sweepDeg + effectiveGapDeg) * math.pi) / 180.0;
    final sweepRad = (sweepDeg * math.pi) / 180.0;
    const startBaseRad = -math.pi / 2;

    for (var i = 0; i < count; i++) {
      paint.color = seenStates[i] ? seenColor : unseenColor;
      canvas.drawArc(
        rect,
        startBaseRad + (i * stepRad),
        sweepRad,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StoryRingPainter oldDelegate) {
    if (oldDelegate.mode != mode ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.unseenColor != unseenColor ||
        oldDelegate.seenColor != seenColor ||
        oldDelegate.seenStates.length != seenStates.length) {
      return true;
    }
    for (var i = 0; i < seenStates.length; i++) {
      if (oldDelegate.seenStates[i] != seenStates[i]) return true;
    }
    return false;
  }
}
