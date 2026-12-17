import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/world/radar/data/radar_location_service.dart';
import 'package:quest/features/world/radar/data/radar_map_models.dart';

void main() {
  group('RadarLocationService.fuzzCoordinates', () {
    test('returns exact coordinates when isFuzzy is false', () {
      final exact = RadarLocationService.fuzzCoordinates(
        5.603712,
        -0.187045,
        isFuzzy: false,
      );
      expect(exact.latitude, 5.603712);
      expect(exact.longitude, -0.187045);
    });

    test('snaps nearby coordinates to the same ~500m grid cell when isFuzzy is true', () {
      final a = RadarLocationService.fuzzCoordinates(
        5.60371,
        -0.18704,
        isFuzzy: true,
      );
      final b = RadarLocationService.fuzzCoordinates(
        5.60395,
        -0.18720,
        isFuzzy: true,
      );
      expect(a.latitude, equals(b.latitude));
      expect(a.longitude, equals(b.longitude));
    });
  });

  group('RadarMapUser.fromJson', () {
    test('parses PostGIS viewport payload and computes live/moving flags', () {
      final user = RadarMapUser.fromJson({
        'user_id': 'u-1',
        'name': 'Kwame',
        'username': 'kwame_osu',
        'lat': 5.5600,
        'lng': -0.1750,
        'speed_mps': 3.5,
        'status_emoji': '🎧',
        'status_text': 'Heading to Osu',
        'is_fuzzy': true,
        'updated_at': DateTime.now().toIso8601String(),
      });

      expect(user.displayHandle, '@kwame_osu');
      expect(user.isLiveNow, isTrue);
      expect(user.isMoving, isTrue);
      expect(user.position.latitude, 5.5600);
      expect(user.position.longitude, -0.1750);
    });
  });
}
