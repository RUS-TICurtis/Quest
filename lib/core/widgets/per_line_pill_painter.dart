import 'package:flutter/material.dart';

/// Renders multi-line text with WhatsApp-style tight per-line rounded pills
/// computed via [TextPainter.computeLineMetrics], rather than a single giant
/// rectangular bounding box.
class PerLinePillText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final Color pillColor;
  final double maxWidth;
  final double horizontalPadding;
  final double verticalPadding;
  final double borderRadius;

  const PerLinePillText({
    super.key,
    required this.text,
    required this.style,
    required this.pillColor,
    this.textAlign = TextAlign.center,
    this.maxWidth = 300,
    this.horizontalPadding = 12,
    this.verticalPadding = 4,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final innerMaxWidth = (maxWidth - horizontalPadding * 2).clamp(40.0, maxWidth);

    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: innerMaxWidth);

    final totalWidth = painter.width + horizontalPadding * 2;
    final totalHeight = painter.height + verticalPadding * 2;

    return SizedBox(
      width: totalWidth,
      height: totalHeight,
      child: CustomPaint(
        painter: _PerLinePillPainter(
          textPainter: painter,
          pillColor: pillColor,
          horizontalPadding: horizontalPadding,
          verticalPadding: verticalPadding,
          borderRadius: borderRadius,
        ),
      ),
    );
  }
}

class _PerLinePillPainter extends CustomPainter {
  final TextPainter textPainter;
  final Color pillColor;
  final double horizontalPadding;
  final double verticalPadding;
  final double borderRadius;

  _PerLinePillPainter({
    required this.textPainter,
    required this.pillColor,
    required this.horizontalPadding,
    required this.verticalPadding,
    required this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final metrics = textPainter.computeLineMetrics();
    if (metrics.isEmpty) return;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final fillPaint = Paint()
      ..color = pillColor
      ..style = PaintingStyle.fill;

    final radius = Radius.circular(borderRadius);
    final combinedPath = Path();

    for (final line in metrics) {
      if (line.width <= 0.5) continue;
      final left = horizontalPadding + line.left - horizontalPadding;
      final right = horizontalPadding + line.left + line.width + horizontalPadding;
      final top = verticalPadding + (line.baseline - line.ascent) - verticalPadding;
      final bottom = verticalPadding + (line.baseline + line.descent) + verticalPadding;

      final rect = Rect.fromLTRB(left, top, right, bottom);
      combinedPath.addRRect(RRect.fromRectAndRadius(rect, radius));
    }

    canvas.drawPath(combinedPath.shift(const Offset(0, 2)), shadowPaint);
    canvas.drawPath(combinedPath, fillPaint);

    textPainter.paint(canvas, Offset(horizontalPadding, verticalPadding));
  }

  @override
  bool shouldRepaint(covariant _PerLinePillPainter oldDelegate) {
    return oldDelegate.pillColor != pillColor ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.horizontalPadding != horizontalPadding ||
        oldDelegate.verticalPadding != verticalPadding ||
        oldDelegate.textPainter.text != textPainter.text ||
        oldDelegate.textPainter.textAlign != textPainter.textAlign;
  }
}
