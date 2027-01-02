import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// The Quest owl mascot inside a brand badge.
///
/// Uses the same transparent owl artwork as the native splash and onboarding
/// so app-owned icons stay consistent across sign-in and onboarding surfaces.
class QuestBrandMark extends StatelessWidget {
  const QuestBrandMark({
    super.key,
    this.size = 44,
    this.borderRadius,
    this.padding,
    this.glow = false,
  });

  final double size;

  /// Rounded-rectangle corner radius. When null the badge is a circle.
  final double? borderRadius;

  /// Inner padding around the owl artwork. Defaults to 10% of [size].
  final double? padding;

  /// Adds the soft brand-blue glow used on header marks.
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding ?? 0),
      decoration: glow
          ? BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colors.questBlue.withValues(alpha: 0.35),
                  blurRadius: size * 0.34,
                  spreadRadius: size * 0.02,
                ),
              ],
            )
          : null,
      child: Image.asset(
        'assets/branding/quest_logo_transparent.webp',
        filterQuality: FilterQuality.high,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}
