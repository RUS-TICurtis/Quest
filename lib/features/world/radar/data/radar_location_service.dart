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
  /// enabled, applying a small deterministic per-user offset when [jitterSeed]
  /// is provided so nearby users don't stack on identical coordinates.
  static LatLng fuzzCoordinates(
    double lat,
    double lng, {
    required bool isFuzzy,
    String? jitterSeed,
  }) {
    if (!isFuzzy) return LatLng(lat, lng);
    final fuzzedLat = (lat / _gridStepDeg).round() * _gridStepDeg;
    final cosLat = math.cos(lat * math.pi / 180.0).abs().clamp(0.2, 1.0);
    final lngStep = _gridStepDeg / cosLat;
    final fuzzedLng = (lng / lngStep).round() * lngStep;
    double latJitter = 0.0;
    double lngJitter = 0.0;
    if (jitterSeed != null && jitterSeed.isNotEmpty) {
      final h = jitterSeed.hashCode.abs();
      final angle = (h % 360) * math.pi / 180.0;
      final radiusFrac = 0.15 + ((h ~/ 360) % 25) / 100.0;
      latJitter = math.sin(angle) * _gridStepDeg * radiusFrac;
      lngJitter = math.cos(angle) * lngStep * radiusFrac;
    }
    return LatLng(
      double.parse((fuzzedLat + latJitter).toStringAsFixed(5)),
      double.parse((fuzzedLng + lngJitter).toStringAsFixed(5)),
    );
  }

  /// Geodesic distance in meters between two map points.
  static double distanceMeters(LatLng a, LatLng b) {
    return Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
  }

  /// Compact human-readable distance label (`350 m`, `1.4 km`, `18 km`).
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${(meters / 10).round() * 10} m';
    }
    final km = meters / 1000.0;
    if (km < 10) {
      return '${km.toStringAsFixed(1)} km';
    }
    return '${km.round()} km';
  }

  /// Foreground location stream for live Radar movement updates.
  Stream<Position> watchForegroundPosition({int distanceFilterMeters = 35}) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: distanceFilterMeters,
      ),
    );
  }

  /// Returns `true` when the OS has permanently denied location access.
  Future<bool> isLocationPermanentlyDenied() async {
    try {
      return await Geolocator.checkPermission() ==
          LocationPermission.deniedForever;
    } catch (_) {
      return false;
    }
  }

  /// Opens the platform app/location settings screen for permission recovery.
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// Requests `WhenInUse` location permission and returns the current
  /// position (with a 10s timeout + last-known fallback), or `null` if unavailable.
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

      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            distanceFilter: 50,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        return await Geolocator.getLastKnownPosition();
      }
    } catch (e) {
      debugPrint('[RadarLocationService] getCurrentForegroundPosition: $e');
      return null;
    }
  }
}

final radarLocationServiceProvider = Provider<RadarLocationService>((ref) {
  return RadarLocationService();
});
