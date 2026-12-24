import 'package:quest/core/widgets/app_avatar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';

class RadarBeaconCard extends StatelessWidget {
  final BeaconModel beacon;
  final String currentUserId;
  final bool isMember;
  final VoidCallback onClose;
  final Future<void> Function() onJoin;
  final VoidCallback onPromptSignIn;

  const RadarBeaconCard({
    super.key,
    required this.beacon,
    required this.currentUserId,
    required this.isMember,
    required this.onClose,
    required this.onJoin,
    required this.onPromptSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final isJoined = beacon.isUserJoined(currentUserId);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.coral.withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.coral.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.podcast,
                  color: AppColors.coral,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            beacon.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.coral.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.coral.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.clock,
                                color: AppColors.coral,
                                size: 12,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                beacon.timeRemainingFormatted,
                                style: const TextStyle(
                                  color: AppColors.coral,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hosted by ${beacon.creatorName} • ${beacon.hubName}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(
                  LucideIcons.x,
                  color: AppColors.textPrimary54,
                  size: 20,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onClose();
                },
              ),
            ],
          ),
          if (beacon.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              beacon.description,
              style: const TextStyle(
                color: AppColors.textPrimary80,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (beacon.attendeeAvatars.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  height: 28,
                  width: (beacon.attendeeAvatars.length * 18.0) + 14,
                  child: Stack(
                    children: List.generate(
                      beacon.attendeeAvatars.length,
                      (i) => Positioned(
                        left: i * 18.0,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: AppColors.surface,
                          child: CircleAvatar(
                            radius: 12,
                            backgroundImage:
                                AppAvatar.cachedImageProvider(beacon.attendeeAvatars[i]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Text(
                '${beacon.attendeeCount} ${beacon.attendeeCount == 1 ? 'person' : 'people'} joined',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isJoined ? AppColors.emerald : AppColors.coral,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onPressed: isJoined
                    ? null
                    : () async {
                        if (!isMember) {
                          onPromptSignIn();
                          return;
                        }
                        HapticFeedback.heavyImpact();
                        await onJoin();
                      },
                icon: Icon(
                  isJoined
                      ? LucideIcons.circleCheck
                      : LucideIcons.mapPinPlus,
                  size: 16,
                ),
                label: Text(
                  isJoined ? 'Joined' : 'Join (+25 XP)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
