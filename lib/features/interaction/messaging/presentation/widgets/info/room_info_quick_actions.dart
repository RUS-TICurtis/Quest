import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Horizontal row of 4 equal-width tonal quick-action pills directly beneath
/// the collapsible hero header (`RoomInfoScreen`).
class RoomInfoQuickActions extends StatelessWidget {
  final bool isChannel;
  final bool isMuted;
  final bool isAdmin;
  final VoidCallback onToggleMute;
  final VoidCallback onSearch;
  final VoidCallback onShare;
  final VoidCallback onPrimaryAction;

  const RoomInfoQuickActions({
    super.key,
    required this.isChannel,
    required this.isMuted,
    required this.isAdmin,
    required this.onToggleMute,
    required this.onSearch,
    required this.onShare,
    required this.onPrimaryAction,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      color: colors.background,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        children: [
          _ActionPill(
            icon: isMuted ? LucideIcons.bellOff : LucideIcons.bell,
            label: isMuted ? 'Unmute' : 'Mute',
            onTap: onToggleMute,
          ),
          const SizedBox(width: 8),
          _ActionPill(
            icon: LucideIcons.search,
            label: 'Search',
            onTap: onSearch,
          ),
          const SizedBox(width: 8),
          _ActionPill(
            icon: LucideIcons.share2,
            label: 'Share',
            onTap: onShare,
          ),
          const SizedBox(width: 8),
          _ActionPill(
            icon: isAdmin
                ? LucideIcons.shield
                : (isChannel ? LucideIcons.logOut : LucideIcons.userPlus),
            label: isAdmin
                ? 'Manage'
                : (isChannel ? 'Leave' : 'Invite'),
            onTap: onPrimaryAction,
          ),
        ],
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            height: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 19, color: colors.questBlue),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
