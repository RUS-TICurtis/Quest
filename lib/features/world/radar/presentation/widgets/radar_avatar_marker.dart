import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

/// Custom Snap Map-style avatar marker with freshness ring, optional status
/// emoji bubble, and moving indicator.
class RadarAvatarMarker extends StatelessWidget {
  final RadarMapUser user;
  final VoidCallback onTap;

  const RadarAvatarMarker({
    super.key,
    required this.user,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ringColor = user.isLiveNow
        ? colors.emerald
        : colors.textMuted.withValues(alpha: 0.55);

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (user.statusEmoji != null && user.statusEmoji!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              margin: const EdgeInsets.only(bottom: 2),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
                boxShadow: const [
                  BoxShadow(blurRadius: 6, color: Colors.black45),
                ],
              ),
              child: Text(
                user.statusEmoji!,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.background,
              border: Border.all(color: ringColor, width: 2.5),
              boxShadow: const [
                BoxShadow(blurRadius: 8, color: Colors.black54),
              ],
            ),
            child: AppAvatar(
              name: user.name,
              avatarUrl: user.avatarUrl,
              radius: 17,
            ),
          ),
        ],
      ),
    );
  }
}
