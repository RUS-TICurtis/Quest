import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Ordered zero-API-key tile providers for Quest Radar:
/// 1. [osmDark] — Standard OpenStreetMap raster tiles transformed through a
///    dark-navy [ColorFilter] matrix matching Quest's dark palette.
/// 2. [esriDarkGray] — Esri World Dark Gray Canvas (native dark raster tiles
///    with reference street/city labels overlay).
/// 3. [osmDeDark] — OpenStreetMap DE mirror with dark-navy [ColorFilter]
///    fallback in case both primary and secondary endpoints are unreachable.
enum RadarTileSource {
  osmDark(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    attribution: '© OpenStreetMap contributors',
    applyDarkMatrix: true,
  ),
  esriDarkGray(
    urlTemplate:
        'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
    labelOverlayUrl:
        'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
    attribution: '© Esri, HERE, Garmin, © OpenStreetMap',
    applyDarkMatrix: false,
  ),
  osmDeDark(
    urlTemplate: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
    attribution: '© OpenStreetMap DE',
    applyDarkMatrix: true,
  );

  final String urlTemplate;
  final String? labelOverlayUrl;
  final String attribution;
  final bool applyDarkMatrix;

  const RadarTileSource({
    required this.urlTemplate,
    required this.attribution,
    required this.applyDarkMatrix,
    this.labelOverlayUrl,
  });

  RadarTileSource? get nextFallback {
    final nextIdx = index + 1;
    if (nextIdx >= RadarTileSource.values.length) return null;
    return RadarTileSource.values[nextIdx];
  }
}

/// Inverted + cool navy-tinted color matrix that converts standard light OSM
/// tiles into a Quest-matched dark slate/navy aesthetic with crisp road contrast.
const ColorFilter kQuestRadarDarkTileFilter = ColorFilter.matrix(<double>[
  -0.78, 0.0,   0.0,   0.0, 215.0,
   0.0, -0.76,  0.0,   0.0, 222.0,
   0.0,  0.0,  -0.70,  0.0, 238.0,
   0.0,  0.0,   0.0,   1.0,   0.0,
]);

/// Wraps a [TileLayer] tile widget with Quest's dark-navy matrix when needed.
Widget questRadarDarkTileBuilder(
  BuildContext context,
  Widget tileWidget,
  TileImage tile,
) {
  return ColorFiltered(
    colorFilter: kQuestRadarDarkTileFilter,
    child: tileWidget,
  );
}

/// Pure helper managing automatic runtime failover across [RadarTileSource]s
/// when consecutive tile requests fail.
class RadarTileFallbackController extends ChangeNotifier {
  static const int errorThreshold = 4;

  RadarTileSource _activeSource;
  int _consecutiveErrors = 0;

  RadarTileFallbackController({
    RadarTileSource initialSource = RadarTileSource.osmDark,
  }) : _activeSource = initialSource;

  RadarTileSource get activeSource => _activeSource;
  int get consecutiveErrors => _consecutiveErrors;

  void recordTileSuccess() {
    _consecutiveErrors = 0;
  }

  /// Records a tile load failure. After [errorThreshold] consecutive errors,
  /// automatically advances to the next fallback provider if available.
  bool recordTileError() {
    _consecutiveErrors++;
    if (_consecutiveErrors >= errorThreshold) {
      final next = _activeSource.nextFallback;
      if (next != null) {
        _activeSource = next;
        _consecutiveErrors = 0;
        notifyListeners();
        return true;
      }
    }
    return false;
  }
}
