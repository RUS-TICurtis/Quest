import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Foreground-only location & ~500m coordinate fuzzing helper for Radar.
///
/// Background location is intentionally omitted until Play Store / App Store
/// prominent disclosure compliance is completed.
class RadarLocationService {
  /// ~0.0045 degrees latitude ≈ 500 meters.
  static const double _gridStepDeg = 0.0045;

  /// Snaps [lat]/[lng] to a deterministic ~500m grid cell when [isFuzzy] is
  /// enabled so exact home/street coordinates are never exposed.
  static LatLng fuzzCoordinates(
    double lat,
    double lng, {
    required bool isFuzzy,
  }) {
    if (!isFuzzy) return LatLng(lat, lng);
    final fuzzedLat = (lat / _gridStepDeg).round() * _gridStepDeg;
    final cosLat = math.cos(lat * math.pi / 180.0).abs().clamp(0.2, 1.0);
    final lngStep = _gridStepDeg / cosLat;
    final fuzzedLng = (lng / lngStep).round() * lngStep;
    return LatLng(
      double.parse(fuzzedLat.toStringAsFixed(5)),
      double.parse(fuzzedLng.toStringAsFixed(5)),
    );
  }

  /// Requests `WhenInUse` location permission and returns the current
  /// position, or `null` if denied/unavailable.
  Future<Position?> getCurrentForegroundPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 50,
        ),
      );
    } catch (e) {
      debugPrint('[RadarLocationService] getCurrentForegroundPosition: $e');
      return null;
    }
  }
}

final radarLocationServiceProvider = Provider<RadarLocationService>((ref) {
  return RadarLocationService();
});
