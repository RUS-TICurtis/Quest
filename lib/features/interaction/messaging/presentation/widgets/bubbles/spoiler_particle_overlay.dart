import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Telegram-style animated shimmering particle noise + blur overlay that
/// obscures spoiler media until the recipient taps to dissolve it.
class SpoilerParticleOverlay extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final BorderRadius borderRadius;

  const SpoilerParticleOverlay({
    super.key,
    required this.child,
    required this.enabled,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  @override
  State<SpoilerParticleOverlay> createState() => _SpoilerParticleOverlayState();
}

class _SpoilerParticleOverlayState extends State<SpoilerParticleOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    if (widget.enabled) {
      _shimmerCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant SpoilerParticleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_revealed && !_shimmerCtrl.isAnimating) {
      _shimmerCtrl.repeat();
    } else if (!widget.enabled && _shimmerCtrl.isAnimating) {
      _shimmerCtrl.stop();
    }
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  void _reveal() {
    HapticFeedback.lightImpact();
    setState(() => _revealed = true);
    _shimmerCtrl.stop();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _revealed) {
      return widget.child;
    }

    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _reveal,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: AnimatedBuilder(
                  animation: _shimmerCtrl,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _SpoilerNoisePainter(phase: _shimmerCtrl.value),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.eyeOff,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Tap to reveal',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpoilerNoisePainter extends CustomPainter {
  final double phase;

  _SpoilerNoisePainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.black.withValues(alpha: 0.32);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final dotPaint = Paint()..style = PaintingStyle.fill;
    const count = 90;
    for (int i = 0; i < count; i++) {
      final seed = (i * 2654435761) & 0xFFFFFFFF;
      final rx = ((seed % 1000) / 1000.0) * size.width;
      final ry = (((seed >> 10) % 1000) / 1000.0) * size.height;
      final drift = math.sin((phase * math.pi * 2) + i * 0.7) * 4.0;
      final alpha =
          (0.25 + 0.55 * (0.5 + 0.5 * math.sin((phase * math.pi * 2) + i)))
              .clamp(0.1, 0.85);
      dotPaint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset((rx + drift) % size.width, ry),
        (i % 3 == 0) ? 1.8 : 1.1,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerNoisePainter oldDelegate) =>
      oldDelegate.phase != phase;
}
