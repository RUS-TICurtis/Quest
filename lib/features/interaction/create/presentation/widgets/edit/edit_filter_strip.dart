import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lightweight `ColorFilter.matrix` presets for Snapchat-style media filtering.
class MediaColorFilterPreset {
  final String id;
  final String label;
  final List<double>? matrix;

  const MediaColorFilterPreset({
    required this.id,
    required this.label,
    required this.matrix,
  });

  static const List<MediaColorFilterPreset> presets = [
    MediaColorFilterPreset(id: 'normal', label: 'Normal', matrix: null),
    MediaColorFilterPreset(
      id: 'vivid',
      label: 'Vivid',
      matrix: [
        1.25, -0.1, -0.1, 0, 8,
        -0.1, 1.25, -0.1, 0, 8,
        -0.1, -0.1, 1.25, 0, 8,
        0, 0, 0, 1, 0,
      ],
    ),
    MediaColorFilterPreset(
      id: 'warm',
      label: 'Warm',
      matrix: [
        1.12, 0.05, 0, 0, 10,
        0, 1.04, 0, 0, 4,
        0, 0, 0.88, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    MediaColorFilterPreset(
      id: 'cool',
      label: 'Cool',
      matrix: [
        0.9, 0, 0, 0, -4,
        0, 1.02, 0.04, 0, 2,
        0, 0.06, 1.15, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
    MediaColorFilterPreset(
      id: 'noir',
      label: 'Noir',
      matrix: [
        0.33, 0.59, 0.11, 0, -10,
        0.33, 0.59, 0.11, 0, -10,
        0.33, 0.59, 0.11, 0, -10,
        0, 0, 0, 1, 0,
      ],
    ),
    MediaColorFilterPreset(
      id: 'cinema',
      label: 'Cinema',
      matrix: [
        1.08, 0.02, -0.04, 0, 4,
        -0.02, 1.04, 0.02, 0, 2,
        -0.05, 0.04, 1.1, 0, -4,
        0, 0, 0, 1, 0,
      ],
    ),
    MediaColorFilterPreset(
      id: 'fade',
      label: 'Fade',
      matrix: [
        0.92, 0.05, 0.05, 0, 18,
        0.04, 0.92, 0.05, 0, 18,
        0.04, 0.04, 0.9, 0, 22,
        0, 0, 0, 1, 0,
      ],
    ),
  ];

  Widget apply(Widget child) {
    if (matrix == null) return child;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(matrix!),
      child: child,
    );
  }
}

/// Compact floating satin-glass horizontal filter selector pill strip.
class EditFilterStrip extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const EditFilterStrip({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: MediaColorFilterPreset.presets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final preset = MediaColorFilterPreset.presets[index];
          final selected = index == selectedIndex;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onSelected(index);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF2563EB)
                    : Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.7)
                      : Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Center(
                child: Text(
                  preset.label,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
