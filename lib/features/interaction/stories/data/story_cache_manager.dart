import 'dart:io';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/media/media_compressor.dart';

/// Bounded story cache & temp-export sweeper to prevent runtime storage bloat.
class StoryStorageManager {
  const StoryStorageManager._();

  /// Bounded cache for remote stories: auto-purges files older than 36h
  /// and caps total cached story items at 120 to prevent disk bloat.
  static final CacheManager boundedStoryCache = CacheManager(
    Config(
      'ephemeral_story_cache',
      stalePeriod: const Duration(hours: 36),
      maxNrOfCacheObjects: 120,
      repo: JsonCacheInfoRepository(databaseName: 'ephemeral_story_cache'),
      fileService: HttpFileService(),
    ),
  );

  /// Immediately deletes a single temporary export file (safe to call in `finally`).
  static Future<void> purgeTempExport(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore file-lock errors on active uploads
    }
  }

  /// Sweeps orphaned temporary story exports & camera captures older than 24h.
  static Future<int> sweepExpiredTempExports({
    Directory? overrideTempDir,
    Duration maxAge = const Duration(hours: 24),
  }) async {
    int deletedCount = 0;
    try {
      final tempDir = overrideTempDir ?? await getTemporaryDirectory();
      if (!await tempDir.exists()) return 0;
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in tempDir.list(followLinks: false)) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          if (name.startsWith('story_export_') || name.startsWith('CAP_')) {
            final stat = await entity.stat();
            if (stat.modified.isBefore(cutoff)) {
              await entity.delete();
              deletedCount++;
            }
          }
        }
      }
      await MediaCompressor.cleanupVideoCache();
    } catch (_) {
      // Ignore file-lock errors on active uploads
    }
    return deletedCount;
  }
}
