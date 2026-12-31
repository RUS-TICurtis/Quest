import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';

/// Compact audience listener tile with raised-hand indicator and optional
/// host/moderator tap-to-invite action.
class StageAudienceTile extends StatelessWidget {
  final StageParticipant participant;
  final VoidCallback? onTap;

  const StageAudienceTile({
    super.key,
    required this.participant,
    this.onTap,
  });

  static const IconData _handIcon = LucideIcons.hand;

  @override
  Widget build(BuildContext context) {
    final hasAvatar = participant.avatar.trim().isNotEmpty;
    final initial = participant.name.trim().isNotEmpty
        ? participant.name.trim()[0].toUpperCase()
        : 'Q';

    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  backgroundImage:
                      hasAvatar ? NetworkImage(participant.avatar) : null,
                  child: !hasAvatar
                      ? Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : null,
                ),
                if (participant.hasHandRaised)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.amber,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF0B1220),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        _handIcon,
                        size: 11,
                        color: Color(0xFF0B1220),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              participant.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
