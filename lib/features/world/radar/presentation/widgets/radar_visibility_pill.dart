import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

/// Floating visibility-mode selector pill shown at the top of Radar.
class RadarVisibilityPill extends StatelessWidget {
  final RadarVisibilityMode mode;
  final VoidCallback onTap;

  const RadarVisibilityPill({
    super.key,
    required this.mode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isGhost = mode == RadarVisibilityMode.ghost;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isGhost ? LucideIcons.ghost : LucideIcons.radio,
              size: 15,
              color: isGhost ? colors.textMuted : colors.emerald,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                mode.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Icon(
              LucideIcons.chevronDown,
              size: 15,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
