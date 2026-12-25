import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';

class RadarCheckInBar extends StatelessWidget {
  final HubLocation hub;
  final bool isCheckedIn;
  final VoidCallback onToggleCheckIn;

  const RadarCheckInBar({
    super.key,
    required this.hub,
    required this.isCheckedIn,
    required this.onToggleCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hub.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.zap,
                          color: AppColors.gold,
                          size: 12,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '+${hub.xpBonus} XP check-in bonus',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                child: Text(
                  '${hub.activeMembersCount} here',
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                elevation: 0,
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: isCheckedIn
                    ? colors.crimson.withValues(alpha: 0.16)
                    : AppColors.emerald,
                foregroundColor:
                    isCheckedIn ? colors.crimson : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                  side: isCheckedIn
                      ? BorderSide(color: colors.crimson)
                      : BorderSide.none,
                ),
              ),
              icon: Icon(
                isCheckedIn ? LucideIcons.logOut : LucideIcons.badgeCheck,
                size: 16,
              ),
              label: Text(
                isCheckedIn ? 'Check Out' : 'Check In',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  height: 1.25,
                ),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleCheckIn();
              },
            ),
          ),
        ],
      ),
    );
  }
}
