import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

/// Custom Snap Map-style contextual avatar pin with:
/// - Optional status emoji bubble
/// - Live freshness pulse halo when [user.isLiveNow]
/// - Optional Ghost Mode badge on the current user's own pin
/// - Compact floating `"Name • 4m"` pill underneath
class RadarAvatarMarker extends StatelessWidget {
  final RadarMapUser user;
  final VoidCallback onTap;
  final bool isGhostMode;

  const RadarAvatarMarker({
    super.key,
    required this.user,
    required this.onTap,
    this.isGhostMode = false,
  });

  String _freshnessLabel() {
    if (isGhostMode) return 'Ghost';
    if (user.isLiveNow) return 'Live';
    final diff = DateTime.now().difference(user.updatedAt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${diff.inDays}d';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ringColor = isGhostMode
        ? colors.textMuted
        : (user.isLiveNow
            ? colors.emerald
            : colors.textMuted.withValues(alpha: 0.55));
    final firstName = user.name.trim().split(' ').first;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (user.statusEmoji != null && user.statusEmoji!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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
                style: const TextStyle(fontSize: 11),
              ),
            ),
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (user.isLiveNow && !isGhostMode)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.emerald.withValues(alpha: 0.22),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.background,
                  border: Border.all(color: ringColor, width: 2.2),
                  boxShadow: const [
                    BoxShadow(blurRadius: 8, color: Colors.black54),
                  ],
                ),
                child: AppAvatar(
                  name: user.name,
                  avatarUrl: user.avatarUrl,
                  radius: 15,
                ),
              ),
              if (isGhostMode)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      LucideIcons.ghost,
                      size: 10,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
            ],
          ),
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border.withValues(alpha: 0.7)),
              boxShadow: const [
                BoxShadow(blurRadius: 4, color: Colors.black38),
              ],
            ),
            child: Text(
              '$firstName • ${_freshnessLabel()}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
