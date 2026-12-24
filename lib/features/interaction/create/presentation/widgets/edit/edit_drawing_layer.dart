import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// A single freehand stroke drawn on the media edit canvas.
class MediaDrawingStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const MediaDrawingStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });
}

/// Renders all committed strokes plus the active stroke inside the canvas.
class EditDrawingLayer extends StatelessWidget {
  final List<MediaDrawingStroke> strokes;
  final MediaDrawingStroke? activeStroke;
  final bool isDrawingMode;
  final ValueChanged<Offset> onPanStart;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onPanEnd;

  const EditDrawingLayer({
    super.key,
    required this.strokes,
    required this.activeStroke,
    required this.isDrawingMode,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
  });

  @override
  Widget build(BuildContext context) {
    final painter = CustomPaint(
      size: Size.infinite,
      painter: _DrawingPainter(
        strokes: strokes,
        activeStroke: activeStroke,
      ),
    );

    if (!isDrawingMode) {
      return IgnorePointer(child: painter);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => onPanStart(details.localPosition),
      onPanUpdate: (details) => onPanUpdate(details.localPosition),
      onPanEnd: (_) => onPanEnd(),
      child: painter,
    );
  }
}

class _DrawingPainter extends CustomPainter {
  final List<MediaDrawingStroke> strokes;
  final MediaDrawingStroke? activeStroke;

  _DrawingPainter({
    required this.strokes,
    required this.activeStroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _paintStroke(canvas, stroke);
    }
    if (activeStroke != null) {
      _paintStroke(canvas, activeStroke!);
    }
  }

  void _paintStroke(Canvas canvas, MediaDrawingStroke stroke) {
    if (stroke.points.isEmpty) return;
    final paint = Paint()
      ..color = stroke.color
      ..strokeWidth = stroke.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (stroke.points.length == 1) {
      canvas.drawCircle(
        stroke.points.first,
        stroke.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }

    final path = Path()..moveTo(stroke.points.first.dx, stroke.points.first.dy);
    for (var i = 1; i < stroke.points.length; i++) {
      path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DrawingPainter oldDelegate) => true;
}

/// Compact Spatial Layered Depth floating toolbar shown while drawing.
class EditDrawingControls extends StatelessWidget {
  final Color activeColor;
  final double strokeWidth;
  final bool canUndo;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<double> onStrokeWidthChanged;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onDone;

  const EditDrawingControls({
    super.key,
    required this.activeColor,
    required this.strokeWidth,
    required this.canUndo,
    required this.onColorChanged,
    required this.onStrokeWidthChanged,
    required this.onUndo,
    required this.onClear,
    required this.onDone,
  });

  static const List<Color> palette = [
    Colors.white,
    Colors.black,
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF10B981),
    Color(0xFF2563EB),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top row: Undo | Clear | Done
            Row(
              children: [
                _GlassPillButton(
                  icon: LucideIcons.undo2,
                  label: 'Undo',
                  enabled: canUndo,
                  onTap: onUndo,
                ),
                const SizedBox(width: 8),
                if (canUndo)
                  _GlassPillButton(
                    icon: LucideIcons.trash2,
                    label: 'Clear',
                    enabled: true,
                    onTap: onClear,
                  ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onDone();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Bottom floating satin-glass brush + color bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: palette.map((c) {
                      final selected = c == activeColor;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onColorChanged(c);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: selected ? 30 : 24,
                          height: selected ? 30 : 24,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? Colors.white : Colors.white38,
                              width: selected ? 2.5 : 1.2,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.pencil,
                        color: Colors.white70,
                        size: 15,
                      ),
                      Expanded(
                        child: Slider(
                          value: strokeWidth,
                          min: 2.5,
                          max: 18.0,
                          activeColor: activeColor == Colors.black
                              ? Colors.white
                              : activeColor,
                          inactiveColor: Colors.white24,
                          onChanged: onStrokeWidthChanged,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              onTap();
            }
          : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
