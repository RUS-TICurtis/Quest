import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_beacon_card.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_check_in_bar.dart';

/// Draggable bottom sheet over the Radar map listing nearby explorers,
/// active beacons, and quick check-in controls.
class RadarBottomSheet extends StatelessWidget {
  final HubLocation? currentHub;
  final bool isCheckedIn;
  final String currentUserId;
  final bool isMember;
  final List<RadarMapUser> nearbyUsers;
  final List<BeaconModel> beacons;
  final VoidCallback onCheckInToggle;
  final VoidCallback onDropBeacon;
  final ValueChanged<RadarMapUser> onFlyToUser;
  final Future<void> Function(BeaconModel) onJoinBeacon;
  final VoidCallback onPromptSignIn;

  const RadarBottomSheet({
    super.key,
    required this.currentHub,
    required this.isCheckedIn,
    required this.currentUserId,
    required this.isMember,
    required this.nearbyUsers,
    required this.beacons,
    required this.onCheckInToggle,
    required this.onDropBeacon,
    required this.onFlyToUser,
    required this.onJoinBeacon,
    required this.onPromptSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DraggableScrollableSheet(
      initialChildSize: 0.28,
      minChildSize: 0.16,
      maxChildSize: 0.72,
      snap: true,
      snapSizes: const [0.16, 0.28, 0.72],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: colors.border)),
            boxShadow: const [
              BoxShadow(blurRadius: 16, color: Colors.black54),
            ],
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Check-In Bar + Drop Beacon
              if (currentHub != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: RadarCheckInBar(
                    hub: currentHub!,
                    isCheckedIn: isCheckedIn,
                    onToggleCheckIn: onCheckInToggle,
                  ),
                ),

              Row(
                children: [
                  Text(
                    'Nearby on Map (${nearbyUsers.length})',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onDropBeacon,
                    icon: Icon(
                      LucideIcons.radio,
                      size: 15,
                      color: colors.questBlue,
                    ),
                    label: Text(
                      'Drop Beacon',
                      style: TextStyle(
                        color: colors.questBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),

              if (nearbyUsers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No visible explorers in this map area yet.',
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                )
              else
                SizedBox(
                  height: 82,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: nearbyUsers.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final u = nearbyUsers[index];
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onFlyToUser(u);
                        },
                        child: SizedBox(
                          width: 68,
                          child: Column(
                            children: [
                              AppAvatar(
                                name: u.name,
                                avatarUrl: u.avatarUrl,
                                radius: 22,
                                border: Border.all(
                                  color: u.isLiveNow
                                      ? colors.emerald
                                      : colors.border,
                                  width: 2,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                u.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 12),
              Text(
                'Active Beacons (${beacons.length})',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (beacons.isEmpty)
                Text(
                  'No active beacons right now. Drop one to gather nearby explorers!',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                )
              else
                for (final b in beacons)
                  RadarBeaconCard(
                    beacon: b,
                    currentUserId: currentUserId,
                    isMember: isMember,
                    onClose: () {},
                    onJoin: () => onJoinBeacon(b),
                    onPromptSignIn: onPromptSignIn,
                  ),
            ],
          ),
        );
      },
    );
  }
}
