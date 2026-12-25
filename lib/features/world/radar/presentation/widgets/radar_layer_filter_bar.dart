import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

enum RadarMapLayerFilter {
  all('All'),
  people('People'),
  events('Events'),
  sites('Sites'),
  beacons('Beacons');

  final String label;
  const RadarMapLayerFilter(this.label);
}

/// Compact horizontal pill strip for filtering Radar map pin layers.
class RadarLayerFilterBar extends StatelessWidget {
  final RadarMapLayerFilter selected;
  final int peopleCount;
  final int eventsCount;
  final int sitesCount;
  final int beaconsCount;
  final ValueChanged<RadarMapLayerFilter> onSelected;

  const RadarLayerFilterBar({
    super.key,
    required this.selected,
    required this.peopleCount,
    required this.eventsCount,
    required this.sitesCount,
    required this.beaconsCount,
    required this.onSelected,
  });

  int? _countFor(RadarMapLayerFilter f) {
    switch (f) {
      case RadarMapLayerFilter.all:
        return null;
      case RadarMapLayerFilter.people:
        return peopleCount;
      case RadarMapLayerFilter.events:
        return eventsCount;
      case RadarMapLayerFilter.sites:
        return sitesCount;
      case RadarMapLayerFilter.beacons:
        return beaconsCount;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: RadarMapLayerFilter.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, idx) {
          final filter = RadarMapLayerFilter.values[idx];
          final isSelected = filter == selected;
          final count = _countFor(filter);
          final label = count != null ? '${filter.label} ($count)' : filter.label;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onSelected(filter);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected
                    ? colors.questBlue
                    : colors.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? colors.questBlue : colors.border,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : colors.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
