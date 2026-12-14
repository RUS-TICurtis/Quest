import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Displays real XP, streak, and unlocked badge count for a member profile.
class MemberStatsCard extends StatelessWidget {
  final int currentXp;
  final int streak;
  final int badgeCount;

  const MemberStatsCard({
    super.key,
    required this.currentXp,
    required this.streak,
    required this.badgeCount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            colors,
            'Total XP',
            '$currentXp',
            LucideIcons.zap,
            colors.gold,
          ),
          Container(height: 24, width: 1, color: colors.border),
          _buildStatItem(
            colors,
            'Streak',
            '$streak Days',
            LucideIcons.flame,
            colors.crimson,
          ),
          Container(height: 24, width: 1, color: colors.border),
          _buildStatItem(
            colors,
            'Badges',
            '$badgeCount',
            LucideIcons.award,
            colors.emerald,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    AppColorsExtension colors,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: colors.textMuted, fontSize: 10),
        ),
      ],
    );
  }
}
