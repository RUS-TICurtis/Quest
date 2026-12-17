import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Zero-dependency shimmer loading placeholder using Flutter's built-in
/// [AnimatedBuilder] and [LinearGradient].
class QuestShimmer extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const QuestShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1400),
  });

  @override
  State<QuestShimmer> createState() => _QuestShimmerState();
}

class _QuestShimmerState extends State<QuestShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.surface;
    final highlight = colors.border.withValues(alpha: 0.6);

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = (_controller.value * 2) - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-1.0 + slide, -0.3),
              end: Alignment(1.0 + slide, 0.3),
              colors: [base, highlight, base],
              stops: const [0.1, 0.5, 0.9],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}
