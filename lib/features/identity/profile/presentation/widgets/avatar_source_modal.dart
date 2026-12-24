import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// User choice from the centered profile picture source modal.
enum AvatarSourceAction { camera, gallery, remove }

/// Centered modal asking the user to pick a profile picture from Camera or Gallery
/// (with an optional remove action when an avatar is already set).
class AvatarSourceModal extends StatelessWidget {
  final bool hasExistingAvatar;

  const AvatarSourceModal({
    super.key,
    this.hasExistingAvatar = false,
  });

  static Future<AvatarSourceAction?> show(
    BuildContext context, {
    bool hasExistingAvatar = false,
  }) {
    HapticFeedback.selectionClick();
    return showDialog<AvatarSourceAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) => AvatarSourceModal(hasExistingAvatar: hasExistingAvatar),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Dialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(LucideIcons.x, color: colors.textPrimary, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      'Profile picture',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasExistingAvatar)
                    IconButton(
                      tooltip: 'Remove photo',
                      icon: Icon(
                        LucideIcons.trash2,
                        color: colors.crimson,
                        size: 20,
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).pop(AvatarSourceAction.remove);
                      },
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 6),
              _SourceOptionTile(
                icon: LucideIcons.camera,
                label: 'Camera',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop(AvatarSourceAction.camera);
                },
              ),
              _SourceOptionTile(
                icon: LucideIcons.image,
                label: 'Gallery',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop(AvatarSourceAction.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceOptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SourceOptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: colors.textSecondary, size: 22),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
