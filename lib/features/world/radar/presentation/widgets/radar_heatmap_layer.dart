import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// A Snap Map-style hotspot point with intensity in `[0.0, 1.0]`.
class RadarHeatPoint {
  final LatLng point;
  final double intensity;
  final String? label;

  const RadarHeatPoint({
    required this.point,
    this.intensity = 0.7,
    this.label,
  });
}

/// Lightweight concentric thermal glow layer (`blue -> green -> amber -> red`)
/// rendered underneath avatar markers using pure-Dart `flutter_map` [CircleLayer].
class RadarHeatmapLayer extends StatelessWidget {
  final List<RadarHeatPoint> points;
  final ValueChanged<RadarHeatPoint>? onTapHotspot;

  const RadarHeatmapLayer({
    super.key,
    required this.points,
    this.onTapHotspot,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();

    final circles = <CircleMarker>[];
    for (final p in points) {
      final t = p.intensity.clamp(0.25, 1.0);
      // Outer cool halo (blue)
      circles.add(
        CircleMarker(
          point: p.point,
          radius: 42 * t,
          color: const Color(0xFF3B82F6).withValues(alpha: 0.16),
          borderStrokeWidth: 0,
        ),
      );
      // Mid thermal ring (emerald/cyan)
      circles.add(
        CircleMarker(
          point: p.point,
          radius: 28 * t,
          color: const Color(0xFF10B981).withValues(alpha: 0.22),
          borderStrokeWidth: 0,
        ),
      );
      // Warm inner ring (amber)
      circles.add(
        CircleMarker(
          point: p.point,
          radius: 17 * t,
          color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
          borderStrokeWidth: 0,
        ),
      );
      // Hot core (red-orange)
      circles.add(
        CircleMarker(
          point: p.point,
          radius: 9 * t,
          color: const Color(0xFFEF4444).withValues(alpha: 0.36),
          borderStrokeWidth: 0,
        ),
      );
    }

    return Stack(
      children: [
        CircleLayer(circles: circles),
        if (onTapHotspot != null)
          MarkerLayer(
            markers: points.map((p) {
              return Marker(
                point: p.point,
                width: 44,
                height: 44,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => onTapHotspot!(p),
                  child: const SizedBox.expand(),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}
