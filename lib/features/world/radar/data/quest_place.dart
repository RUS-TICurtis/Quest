import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

/// Categories of geo-pinned locations supported across Quest.
enum QuestPlaceType {
  event('Event', 'event'),
  gathering('Gathering', 'gathering'),
  meetingSite('Meeting Site', 'meeting_site'),
  beacon('Beacon', 'beacon'),
  customPin('Location', 'custom_pin');

  final String label;
  final String wireValue;
  const QuestPlaceType(this.label, this.wireValue);
}

/// Unified app-wide location / site model for Radar map pins, previews,
/// external directions, and cross-screen map focus.
@immutable
class QuestPlace {
  final String id;
  final String title;
  final String subtitle;
  final String? address;
  final double lat;
  final double lng;
  final QuestPlaceType type;
  final String? entityId;
  final String? scheduleLabel;
  final int attendeeCount;
  final bool isVerified;

  const QuestPlace({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.address,
    required this.lat,
    required this.lng,
    required this.type,
    this.entityId,
    this.scheduleLabel,
    this.attendeeCount = 0,
    this.isVerified = false,
  });

  LatLng get point => LatLng(lat, lng);
}

/// Result returned by [MapLocationPickerSheet].
@immutable
class PickedMapLocation {
  final double lat;
  final double lng;
  final String label;
  final String? hubId;

  const PickedMapLocation({
    required this.lat,
    required this.lng,
    required this.label,
    this.hubId,
  });

  LatLng get point => LatLng(lat, lng);
}

/// Cross-app focus target that tells [RadarScreen] to fly directly to a
/// specific [QuestPlace] and open its preview card.
class RadarFocusNotifier extends Notifier<QuestPlace?> {
  @override
  QuestPlace? build() => null;

  void focusPlace(QuestPlace place) => state = place;

  void clear() => state = null;
}

final radarFocusProvider =
    NotifierProvider<RadarFocusNotifier, QuestPlace?>(() {
  return RadarFocusNotifier();
});
