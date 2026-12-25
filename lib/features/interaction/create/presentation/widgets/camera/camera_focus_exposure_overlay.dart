import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// iOS / Snapchat-style tap-to-focus reticle paired with a vertical
/// sun/exposure scrubber rail.
///
/// Automatically flips the brightness rail to the left of the reticle when
/// the tap occurs near the right edge of the viewfinder, and smoothly fades
/// out when [visible] becomes `false` so no trace remains on screen.
class CameraFocusExposureOverlay extends StatelessWidget {
  final Offset? focusPoint;
  final bool visible;
  final double normalizedExposure; // -1.0 (darkest) .. +1.0 (brightest)
  final Size viewportSize;

  static const double _reticleSize = 62.0;
  static const double _railHeight = 104.0;
  static const double _railGap = 14.0;

  const CameraFocusExposureOverlay({
    super.key,
    required this.focusPoint,
    required this.visible,
    required this.normalizedExposure,
    required this.viewportSize,
  });

  @override
  Widget build(BuildContext context) {
    final pt = focusPoint;
    if (pt == null) return const SizedBox.shrink();

    const accent = Color(0xFFFFD54F); // Soft warm amber/white iOS tone
    final clampedX = pt.dx.clamp(42.0, (viewportSize.width - 42.0).clamp(42.0, double.infinity));
    final clampedY = pt.dy.clamp(64.0, (viewportSize.height - 64.0).clamp(64.0, double.infinity));
    final placeRailOnLeft = clampedX > viewportSize.width - 96.0;

    // Normalized 0.0 (top = brightest +1) .. 1.0 (bottom = darkest -1)
    final sunFraction = ((1.0 - normalizedExposure.clamp(-1.0, 1.0)) / 2.0)
        .clamp(0.0, 1.0);

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: Stack(
          children: [
            // 1. Sleek thin focus reticle with spring settle
            Positioned(
              left: clampedX - _reticleSize / 2,
              top: clampedY - _reticleSize / 2,
              child: TweenAnimationBuilder<double>(
                key: ValueKey('${pt.dx.toStringAsFixed(1)}_${pt.dy.toStringAsFixed(1)}'),
                tween: Tween(begin: 1.28, end: 1.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: _reticleSize,
                  height: _reticleSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.95),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 2. Vertical sun / brightness scrubber beside reticle
            Positioned(
              left: placeRailOnLeft
                  ? clampedX - _reticleSize / 2 - _railGap - 24
                  : clampedX + _reticleSize / 2 + _railGap,
              top: (clampedY - _railHeight / 2)
                  .clamp(24.0, (viewportSize.height - _railHeight - 24.0).clamp(24.0, double.infinity)),
              child: SizedBox(
                width: 24,
                height: _railHeight,
                child: LayoutBuilder(
                  builder: (context, box) {
                    const iconBox = 20.0;
                    final travel = (box.maxHeight - iconBox).clamp(1.0, double.infinity);
                    final sunTop = sunFraction * travel;

                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // Upper track
                        Positioned(
                          top: 0,
                          height: (sunTop - 3).clamp(0.0, box.maxHeight),
                          child: Container(
                            width: 1.6,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                        // Lower track (active fill)
                        Positioned(
                          top: (sunTop + iconBox + 3).clamp(0.0, box.maxHeight),
                          bottom: 0,
                          child: Container(
                            width: 1.8,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                        // Sun glyph
                        Positioned(
                          top: sunTop,
                          child: Container(
                            width: iconBox,
                            height: iconBox,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.sun,
                              size: 13.5,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
