import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_map/flutter_map.dart';

/// Disk-cached [TileProvider] powered by `flutter_cache_manager` (already in
/// Quest's stack). Persists visited map tiles for 14 days (up to 600 tiles)
/// so previously viewed areas load instantly offline and cut bandwidth usage.
class RadarCachedTileProvider extends TileProvider {
  RadarCachedTileProvider({
    super.headers,
  });

  static final CacheManager _tileCacheManager = CacheManager(
    Config(
      'quest_radar_map_tiles_v1',
      stalePeriod: const Duration(days: 14),
      maxNrOfCacheObjects: 600,
    ),
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    return CachedNetworkImageProvider(
      url,
      headers: headers,
      cacheManager: _tileCacheManager,
    );
  }
}
