import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// WhatsApp-style continuous vertical hue color picker slider along the right
/// edge of [EditCaptionOverlay]:
/// - Top zone (0%–8%): Pure White (`Colors.white`)
/// - Middle zone (8%–92%): Full HSV rainbow spectrum (0°–360°)
/// - Bottom zone (92%–100%): Deep Black (`Colors.black87`)
class VerticalHueSlider extends StatefulWidget {
  final Color selectedColor;
  final ValueChanged<Color> onColorChanged;
  final double height;

  const VerticalHueSlider({
    super.key,
    required this.selectedColor,
    required this.onColorChanged,
    this.height = 240,
  });

  @override
  State<VerticalHueSlider> createState() => _VerticalHueSliderState();
}

class _VerticalHueSliderState extends State<VerticalHueSlider> {
  double _fraction = 0.96;
  bool _isDragging = false;
  int _lastZone = -1; // 0 = white, 1 = spectrum, 2 = black

  @override
  void initState() {
    super.initState();
    _fraction = _fractionForColor(widget.selectedColor);
  }

  @override
  void didUpdateWidget(covariant VerticalHueSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.selectedColor != widget.selectedColor) {
      _fraction = _fractionForColor(widget.selectedColor);
    }
  }

  double _fractionForColor(Color color) {
    if (color.computeLuminance() > 0.95) return 0.04;
    if (color.computeLuminance() < 0.03) return 0.96;
    final hsv = HSVColor.fromColor(color);
    return (0.08 + (hsv.hue / 360.0) * 0.84).clamp(0.08, 0.92);
  }

  Color _colorForFraction(double t) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0.08) return Colors.white;
    if (clamped >= 0.92) return Colors.black87;
    final hue = ((clamped - 0.08) / 0.84) * 360.0;
    return HSVColor.fromAHSV(1.0, hue.clamp(0.0, 359.9), 0.92, 0.96).toColor();
  }

  void _updateFromDy(double localDy) {
    final nextFraction = (localDy / widget.height).clamp(0.0, 1.0);
    final zone = nextFraction <= 0.08
        ? 0
        : (nextFraction >= 0.92 ? 2 : 1);
    if (zone != _lastZone && (zone == 0 || zone == 2)) {
      HapticFeedback.selectionClick();
    }
    _lastZone = zone;

    setState(() => _fraction = nextFraction);
    widget.onColorChanged(_colorForFraction(nextFraction));
  }

  @override
  Widget build(BuildContext context) {
    final thumbY = (_fraction * widget.height).clamp(8.0, widget.height - 8.0);
    final activeColor = widget.selectedColor;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) => _updateFromDy(d.localPosition.dy),
      onVerticalDragStart: (d) {
        setState(() => _isDragging = true);
        _updateFromDy(d.localPosition.dy);
      },
      onVerticalDragUpdate: (d) => _updateFromDy(d.localPosition.dy),
      onVerticalDragEnd: (_) => setState(() => _isDragging = false),
      onVerticalDragCancel: () => setState(() => _isDragging = false),
      child: SizedBox(
        width: 44,
        height: widget.height,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Gradient track
            Container(
              width: 10,
              height: widget.height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white70, width: 1.4),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.08, 0.22, 0.36, 0.50, 0.64, 0.78, 0.92, 1.0],
                  colors: [
                    Colors.white,
                    Color(0xFFFF3B30),
                    Color(0xFFFFCC00),
                    Color(0xFF34C759),
                    Color(0xFF00C7BE),
                    Color(0xFF007AFF),
                    Color(0xFFAF52DE),
                    Color(0xFFFF2D55),
                    Colors.black,
                  ],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),

            // Thumb indicator
            Positioned(
              top: thumbY - (_isDragging ? 13 : 10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                width: _isDragging ? 26 : 20,
                height: _isDragging ? 26 : 20,
                decoration: BoxDecoration(
                  color: activeColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
