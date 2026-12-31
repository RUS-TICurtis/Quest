import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/group/group_call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_avatar_pulse.dart';

/// Adaptive active-speaker video/avatar grid for Group Calls:
/// - 1–2 participants: full / vertical split
/// - 3–4 participants: 2×2 grid
/// - 5–9 participants: 3×3 grid
/// - 10+ participants: top 6 active speakers + scrollable filmstrip
class GroupCallGrid extends StatelessWidget {
  final List<GroupCallParticipantTileData> participants;

  const GroupCallGrid({
    super.key,
    required this.participants,
  });

  static int computeColumns(int count, double width) {
    if (count <= 1) return 1;
    if (count <= 2) return width >= 680 ? 2 : 1;
    if (count <= 4) return 2;
    if (count <= 9) return 3;
    return width >= 900 ? 4 : 3;
  }

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for others to join…',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isOverflowing = participants.length > 9;
        final featured = isOverflowing
            ? participants.take(6).toList(growable: false)
            : participants;
        final strip = isOverflowing
            ? participants.skip(6).toList(growable: false)
            : const <GroupCallParticipantTileData>[];
        final cols = computeColumns(featured.length, constraints.maxWidth);

        return Column(
          children: [
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: cols == 1 ? 1.05 : 0.88,
                ),
                itemCount: featured.length,
                itemBuilder: (_, i) =>
                    _GroupCallTile(participant: featured[i]),
              ),
            ),
            if (strip.isNotEmpty)
              SizedBox(
                height: 88,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  scrollDirection: Axis.horizontal,
                  itemCount: strip.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => SizedBox(
                    width: 84,
                    child: _GroupCallTile(
                      participant: strip[i],
                      compact: true,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GroupCallTile extends StatelessWidget {
  final GroupCallParticipantTileData participant;
  final bool compact;

  const _GroupCallTile({
    required this.participant,
    this.compact = false,
  });

  static const IconData _micOffIcon = LucideIcons.micOff;

  @override
  Widget build(BuildContext context) {
    final hasVideo = participant.videoTrack != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(compact ? 14 : 20),
        border: Border.all(
          color: participant.isSpeaking
              ? AppColors.emerald
              : Colors.white.withValues(alpha: 0.14),
          width: participant.isSpeaking ? 2 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasVideo)
            VideoTrackRenderer(
              participant.videoTrack!,
              fit: VideoViewFit.cover,
            )
          else
            Center(
              child: CallAvatarPulse(
                displayName: participant.name,
                avatarUrl: participant.avatar,
                isPulsing: participant.isSpeaking && !participant.isMuted,
                haloColor: AppColors.emerald,
                radius: compact ? 18 : 34,
              ),
            ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      participant.isLocal ? 'You' : participant.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 10 : 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (participant.isMuted) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.56),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      _micOffIcon,
                      size: 11,
                      color: AppColors.coral,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
