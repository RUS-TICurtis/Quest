import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class PublishDestinationsSelector extends StatelessWidget {
  final bool shareToStory;
  final bool shareToFeed;
  final bool shareToCommunities;
  final String? communityName;
  final VoidCallback onToggleStory;
  final VoidCallback onToggleFeed;
  final VoidCallback onToggleCommunities;

  const PublishDestinationsSelector({
    super.key,
    required this.shareToStory,
    required this.shareToFeed,
    required this.shareToCommunities,
    required this.communityName,
    required this.onToggleStory,
    required this.onToggleFeed,
    required this.onToggleCommunities,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _buildPill(
          context: context,
          icon: LucideIcons.history,
          label: 'Story',
          subtitle: '24 hours',
          isSelected: shareToStory,
          onTap: onToggleStory,
        ),
        const SizedBox(width: 8),
        _buildPill(
          context: context,
          icon: LucideIcons.layers,
          label: 'Feed',
          subtitle: 'Permanent',
          isSelected: shareToFeed,
          onTap: onToggleFeed,
        ),
        const SizedBox(width: 8),
        _buildPill(
          context: context,
          icon: LucideIcons.users,
          label: 'Guild',
          subtitle: communityName ?? 'Select',
          isSelected: shareToCommunities,
          onTap: onToggleCommunities,
        ),
      ],
    );
  }

  Widget _buildPill({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? context.colors.questBlue.withValues(alpha: 0.15)
                : context.colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? context.colors.questBlue
                  : context.colors.border,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: isSelected
                        ? context.colors.questBlue
                        : context.colors.textMuted,
                  ),
                  if (isSelected)
                    Icon(
                      LucideIcons.circleCheck,
                      size: 16,
                      color: context.colors.questBlue,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.colors.textMuted,
                  fontSize: 10,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
