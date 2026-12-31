import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_avatar_pulse.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';

/// Modular speaker tile reusing [CallAvatarPulse] for the voice-reactive halo,
/// paired with Host / Co-Host role badges and a mute state pill.
class StageSpeakerTile extends StatelessWidget {
  final StageSpeaker speaker;
  final bool canModerate;
  final VoidCallback? onTap;

  const StageSpeakerTile({
    super.key,
    required this.speaker,
    required this.canModerate,
    this.onTap,
  });

  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _shieldIcon = LucideIcons.shieldCheck;

  @override
  Widget build(BuildContext context) {
    final isHost = speaker.stageRole == StageRole.host;
    final isCoHost = speaker.stageRole == StageRole.coHost;
    final badgeColor = isHost
        ? AppColors.amber
        : isCoHost
            ? AppColors.skyBlue
            : Colors.white70;

    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                CallAvatarPulse(
                  displayName: speaker.name,
                  avatarUrl: speaker.avatar,
                  isPulsing: speaker.isSpeaking && !speaker.isMuted,
                  haloColor: AppColors.emerald,
                  radius: 30,
                ),
                if (speaker.isMuted)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24, width: 1),
                      ),
                      child: const Icon(
                        _micOffIcon,
                        size: 12,
                        color: AppColors.coral,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              speaker.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isHost || isCoHost) ...[
                  Icon(_shieldIcon, size: 11, color: badgeColor),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(
                    isHost
                        ? 'Host'
                        : isCoHost
                            ? 'Co-Host'
                            : 'Speaker',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: badgeColor.withValues(alpha: 0.9),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
