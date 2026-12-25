import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Compact circular floating action pill used in the Radar map HUD.
class RadarFloatingPillButton extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const RadarFloatingPillButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isActive
              ? colors.questBlue.withValues(alpha: 0.92)
              : colors.surface.withValues(alpha: 0.92),
          shape: BoxShape.circle,
          border: Border.all(
            color: isActive ? colors.questBlue : colors.border,
          ),
        ),
        child: Icon(
          icon,
          color: isActive ? Colors.white : colors.textPrimary,
          size: 19,
        ),
      ),
    );
  }
}
