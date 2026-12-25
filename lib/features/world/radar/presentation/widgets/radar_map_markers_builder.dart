import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/society/events/data/events_provider.dart';
import 'package:quest/features/world/radar/data/beacon_model.dart';
import 'package:quest/features/world/radar/data/quest_place.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';
import 'package:quest/features/world/radar/data/radar_provider.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_avatar_marker.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_layer_filter_bar.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_place_preview_sheet.dart';

/// Builds the filtered Radar [Marker] list for Self, Explorers, Event Sites,
/// Meeting Sites (Hubs), and Active Beacons.
List<Marker> buildRadarMapMarkers({
  required BuildContext context,
  required MapController mapController,
  required RadarMapLayerFilter layerFilter,
  required bool hasGpsFix,
  required LatLng myPosition,
  required RadarMapUser selfUser,
  required RadarVisibilityMode visibilityMode,
  required VoidCallback onTapSelf,
  required List<RadarMapUser> filteredUsers,
  required List<Event> eventsWithCoords,
  required List<HubLocation> hubsWithCoords,
  required List<BeaconModel> beacons,
  required RadarNotifier radarNotifier,
}) {
  final colors = context.colors;
  final myPos = hasGpsFix ? myPosition : null;

  return <Marker>[
    if (hasGpsFix)
      Marker(
        point: myPosition,
        width: 92,
        height: 82,
        child: RadarAvatarMarker(
          user: selfUser,
          isGhostMode: visibilityMode == RadarVisibilityMode.ghost,
          onTap: onTapSelf,
        ),
      ),
    if (layerFilter == RadarMapLayerFilter.all ||
        layerFilter == RadarMapLayerFilter.people)
      for (final u in filteredUsers)
        Marker(
          point: u.position,
          width: 92,
          height: 82,
          child: RadarAvatarMarker(
            user: u,
            onTap: () {
              HapticFeedback.lightImpact();
              if (u.userId.isNotEmpty) {
                context.push('/profile/${u.userId}');
              }
            },
          ),
        ),
    if (layerFilter == RadarMapLayerFilter.all ||
        layerFilter == RadarMapLayerFilter.events)
      for (final ev in eventsWithCoords)
        Marker(
          point: LatLng(ev.latitude!, ev.longitude!),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () {
              final place = QuestPlace(
                id: 'event_${ev.id}',
                title: ev.title,
                subtitle: ev.description,
                address: ev.location,
                lat: ev.latitude!,
                lng: ev.longitude!,
                type: QuestPlaceType.event,
                entityId: ev.id,
                scheduleLabel: '${ev.date} • ${ev.time}',
                attendeeCount: ev.attendeesCount,
              );
              mapController.move(place.point, 15.5);
              RadarPlacePreviewSheet.show(
                context,
                place: place,
                myPosition: myPos,
                primaryActionLabel: 'Open Event',
                onPrimaryAction: () => context.push('/events/${ev.id}'),
              );
            },
            child: _RadarPinBadge(
              color: colors.questBlue,
              icon: LucideIcons.calendar,
            ),
          ),
        ),
    if (layerFilter == RadarMapLayerFilter.all ||
        layerFilter == RadarMapLayerFilter.sites)
      for (final hub in hubsWithCoords)
        Marker(
          point: LatLng(hub.lat!, hub.lng!),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () {
              final place = QuestPlace(
                id: 'hub_${hub.id}',
                title: hub.name,
                subtitle: hub.category,
                address: hub.address,
                lat: hub.lat!,
                lng: hub.lng!,
                type: QuestPlaceType.meetingSite,
                entityId: hub.id,
                attendeeCount: hub.activeMembersCount,
                isVerified: hub.isVerified,
              );
              mapController.move(place.point, 15.5);
              RadarPlacePreviewSheet.show(
                context,
                place: place,
                myPosition: myPos,
                primaryActionLabel: 'Check In',
                onPrimaryAction: () {
                  radarNotifier.selectHub(hub.id);
                  radarNotifier.checkInToHub(hub.id);
                },
              );
            },
            child: _RadarPinBadge(
              color: colors.emerald,
              icon: LucideIcons.building2,
            ),
          ),
        ),
    if (layerFilter == RadarMapLayerFilter.all ||
        layerFilter == RadarMapLayerFilter.beacons)
      for (final b in beacons)
        if (b.hasCoordinates)
          Marker(
            point: LatLng(b.lat!, b.lng!),
            width: 44,
            height: 44,
            child: GestureDetector(
              onTap: () {
                final place = QuestPlace(
                  id: 'beacon_${b.id}',
                  title: b.title,
                  subtitle: b.description,
                  address: b.hubName,
                  lat: b.lat!,
                  lng: b.lng!,
                  type: QuestPlaceType.beacon,
                  entityId: b.id,
                  scheduleLabel: b.timeRemainingFormatted,
                  attendeeCount: b.attendeeCount,
                );
                mapController.move(place.point, 15.5);
                RadarPlacePreviewSheet.show(
                  context,
                  place: place,
                  myPosition: myPos,
                  primaryActionLabel: 'Join Beacon',
                  onPrimaryAction: () => radarNotifier.joinBeacon(b.id),
                );
              },
              child: const _RadarPinBadge(
                color: AppColors.coral,
                icon: LucideIcons.radio,
              ),
            ),
          ),
  ];
}

class _RadarPinBadge extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _RadarPinBadge({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black38)],
      ),
      child: Icon(icon, color: Colors.white, size: 19),
    );
  }
}
