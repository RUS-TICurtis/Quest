import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Animated typing / thinking indicator with a subtle breathing zoom on the
/// label and three dots that perform a smooth sinusoidal wave motion.
class WaveTypingIndicator extends StatefulWidget {
  final String label;
  final TextStyle? style;
  final Color? dotColor;
  final double dotSize;
  final bool enableBreathZoom;

  const WaveTypingIndicator({
    super.key,
    required this.label,
    this.style,
    this.dotColor,
    this.dotSize = 4.0,
    this.enableBreathZoom = true,
  });

  @override
  State<WaveTypingIndicator> createState() => _WaveTypingIndicatorState();
}

class _WaveTypingIndicatorState extends State<WaveTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final effectiveStyle = widget.style ??
        TextStyle(
          color: colors.textMuted,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        );
    final effectiveDotColor =
        widget.dotColor ?? effectiveStyle.color ?? colors.questBlue;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final phase = _ctrl.value * 2 * math.pi;
        final breathScale = widget.enableBreathZoom
            ? 1.0 + (math.sin(phase) * 0.025)
            : 1.0;

        return Transform.scale(
          scale: breathScale,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(widget.label, style: effectiveStyle),
              const SizedBox(width: 3),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final wave = math.sin(phase - (i * 0.85));
                    final lift = math.max(0.0, wave) * 3.8;
                    final opacity = 0.45 + (math.max(0.0, wave) * 0.55);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.3),
                      child: Transform.translate(
                        offset: Offset(0, -lift),
                        child: Container(
                          width: widget.dotSize,
                          height: widget.dotSize,
                          decoration: BoxDecoration(
                            color: effectiveDotColor.withValues(alpha: opacity),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
