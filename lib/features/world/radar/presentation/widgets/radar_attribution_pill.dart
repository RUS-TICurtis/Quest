import 'package:flutter/material.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_tile_config.dart';

/// Compact dynamic map tile attribution pill (OSM / Esri ToS).
class RadarAttributionPill extends StatelessWidget {
  final RadarTileFallbackController controller;

  const RadarAttributionPill({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            controller.activeSource.attribution,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 9.5,
            ),
          ),
        ),
      ),
    );
  }
}
