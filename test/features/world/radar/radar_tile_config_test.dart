import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/world/radar/presentation/widgets/radar_tile_config.dart';

void main() {
  group('RadarTileFallbackController', () {
    test('starts on OSM dark mode with zero API keys', () {
      final controller = RadarTileFallbackController();
      addTearDown(controller.dispose);

      expect(controller.activeSource, RadarTileSource.osmDark);
      expect(controller.activeSource.urlTemplate, contains('tile.openstreetmap.org'));
      expect(controller.activeSource.applyDarkMatrix, isTrue);
      expect(controller.activeSource.urlTemplate, isNot(contains('cartocdn')));
    });

    test('automatically fails over OSM -> Esri Dark Gray -> OSM DE after threshold errors', () {
      final controller = RadarTileFallbackController();
      addTearDown(controller.dispose);

      for (int i = 0; i < RadarTileFallbackController.errorThreshold - 1; i++) {
        expect(controller.recordTileError(), isFalse);
      }
      // 4th consecutive error triggers failover to Esri Dark Gray
      expect(controller.recordTileError(), isTrue);
      expect(controller.activeSource, RadarTileSource.esriDarkGray);
      expect(controller.activeSource.applyDarkMatrix, isFalse);
      expect(controller.activeSource.labelOverlayUrl, isNotNull);

      // Next 4 consecutive errors trigger failover to OSM DE Dark
      for (int i = 0; i < RadarTileFallbackController.errorThreshold - 1; i++) {
        expect(controller.recordTileError(), isFalse);
      }
      expect(controller.recordTileError(), isTrue);
      expect(controller.activeSource, RadarTileSource.osmDeDark);

      // No further fallback after tertiary source
      for (int i = 0; i < RadarTileFallbackController.errorThreshold; i++) {
        expect(controller.recordTileError(), isFalse);
      }
      expect(controller.activeSource, RadarTileSource.osmDeDark);
    });

    test('resets consecutive error counter on tile success', () {
      final controller = RadarTileFallbackController();
      addTearDown(controller.dispose);

      controller.recordTileError();
      controller.recordTileError();
      controller.recordTileSuccess();
      expect(controller.consecutiveErrors, 0);
      expect(controller.activeSource, RadarTileSource.osmDark);
    });
  });
}
