import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_beacon_card.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_check_in_bar.dart';

/// Hideable draggable bottom sheet over the Radar map listing nearby explorers,
/// active beacons, and quick check-in controls. Collapses down into a compact
/// FAB pill so the map can be viewed unobstructed.
class RadarBottomSheet extends StatefulWidget {
  final HubLocation? currentHub;
  final bool isCheckedIn;
  final String currentUserId;
  final bool isMember;
  final List<RadarMapUser> nearbyUsers;
  final List<BeaconModel> beacons;
  final LatLng? myPosition;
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
    this.myPosition,
    required this.onCheckInToggle,
    required this.onDropBeacon,
    required this.onFlyToUser,
    required this.onJoinBeacon,
    required this.onPromptSignIn,
  });

  @override
  State<RadarBottomSheet> createState() => _RadarBottomSheetState();
}

class _RadarBottomSheetState extends State<RadarBottomSheet> {
  bool _isHidden = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (_isHidden) {
      return Positioned(
        right: 14,
        bottom: MediaQuery.paddingOf(context).bottom + 16,
        child: FloatingActionButton.extended(
          heroTag: 'radar_sheet_toggle',
          elevation: 3,
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: colors.border),
          ),
          icon: Icon(LucideIcons.radar, size: 17, color: colors.questBlue),
          label: Text(
            'Nearby (${widget.nearbyUsers.length})',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            setState(() => _isHidden = false);
          },
        ),
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.26,
      minChildSize: 0.15,
      maxChildSize: 0.72,
      snap: true,
      snapSizes: const [0.15, 0.26, 0.72],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(top: BorderSide(color: colors.border)),
            boxShadow: const [
              BoxShadow(blurRadius: 12, color: Colors.black38),
            ],
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
            children: [
              Row(
                children: [
                  const SizedBox(width: 32),
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    height: 28,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: 'Hide',
                      icon: Icon(
                        LucideIcons.chevronDown,
                        size: 18,
                        color: colors.textMuted,
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() => _isHidden = true);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Check-In Bar
              if (widget.currentHub != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RadarCheckInBar(
                    hub: widget.currentHub!,
                    isCheckedIn: widget.isCheckedIn,
                    onToggleCheckIn: widget.onCheckInToggle,
                  ),
                ),

              Row(
                children: [
                  Text(
                    'Nearby (${widget.nearbyUsers.length})',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: widget.onDropBeacon,
                    icon: Icon(
                      LucideIcons.radio,
                      size: 14,
                      color: colors.questBlue,
                    ),
                    label: Text(
                      'Drop Beacon',
                      style: TextStyle(
                        color: colors.questBlue,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),

              if (widget.nearbyUsers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No visible explorers in this area yet.',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                )
              else
                SizedBox(
                  height: widget.myPosition != null ? 88 : 74,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.nearbyUsers.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final u = widget.nearbyUsers[index];
                      final distLabel = widget.myPosition != null
                          ? RadarLocationService.formatDistance(
                              RadarLocationService.distanceMeters(
                                widget.myPosition!,
                                u.position,
                              ),
                            )
                          : null;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onFlyToUser(u);
                        },
                        child: SizedBox(
                          width: 64,
                          child: Column(
                            children: [
                              AppAvatar(
                                name: u.name,
                                avatarUrl: u.avatarUrl,
                                radius: 20,
                                border: Border.all(
                                  color: u.isLiveNow
                                      ? colors.emerald
                                      : colors.border,
                                  width: 1.8,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                u.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (distLabel != null)
                                Text(
                                  distLabel,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 10,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 10),
              Text(
                'Active Beacons (${widget.beacons.length})',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              if (widget.beacons.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No active beacons yet. Drop one to meet up.',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                )
              else
                ...widget.beacons.map(
                  (beacon) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RadarBeaconCard(
                      beacon: beacon,
                      currentUserId: widget.currentUserId,
                      isMember: widget.isMember,
                      onClose: () {},
                      onJoin: () => widget.onJoinBeacon(beacon),
                      onPromptSignIn: widget.onPromptSignIn,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
