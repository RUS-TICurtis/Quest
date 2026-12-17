import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

final questGarbageCollectorProvider = Provider<QuestGarbageCollector>((ref) {
  throw UnimplementedError(
    'questGarbageCollectorProvider must be overridden in ProviderScope',
  );
});

class GcReport {
  final int deletedStoriesCount;
  final int purgedTrashCount;
  final int evictedCacheFilesCount;
  final int reclaimedBytes;

  const GcReport({
    required this.deletedStoriesCount,
    required this.purgedTrashCount,
    required this.evictedCacheFilesCount,
    required this.reclaimedBytes,
  });
}

/// Runs TTL-based and LRU garbage collection across Quest's local storage tree:
/// - `.Stories/`: purge files older than 24 hours
/// - `.trash/`: permanently delete files older than 30 days
/// - `.Shared/`: purge stale upload/download staging files older than 48 hours
/// - `.Thumbs/` + `Media/.Links/`: enforce 100 MB LRU cap
class QuestGarbageCollector {
  static const Duration storyTtl = Duration(hours: 24);
  static const Duration trashRetention = Duration(days: 30);
  static const Duration sharedStagingTtl = Duration(hours: 48);
  static const int thumbAndLinkCapBytes = 100 * 1024 * 1024; // 100 MB

  final QuestStorageDirectories _dirs;
  final QuestDatabase _db;

  QuestGarbageCollector({
    required QuestStorageDirectories directories,
    required QuestDatabase database,
  })  : _dirs = directories,
        _db = database;

  Future<GcReport> runMaintenance({DateTime? now}) async {
    if (kIsWeb) {
      return const GcReport(
        deletedStoriesCount: 0,
        purgedTrashCount: 0,
        evictedCacheFilesCount: 0,
        reclaimedBytes: 0,
      );
    }

    await _dirs.ensureInitialized();
    final refTime = now ?? DateTime.now();

    final storiesResult = await _purgeOlderThan(_dirs.storiesDir, storyTtl, refTime);
    final trashResult = await _purgeTrashOlderThan(trashRetention, refTime);
    final sharedResult =
        await _purgeOlderThan(_dirs.sharedDir, sharedStagingTtl, refTime);
    final lruResult = await _enforceLruCap(
      [_dirs.thumbsDir, _dirs.linksDir],
      thumbAndLinkCapBytes,
    );

    return GcReport(
      deletedStoriesCount: storiesResult.count,
      purgedTrashCount: trashResult.count,
      evictedCacheFilesCount: sharedResult.count + lruResult.count,
      reclaimedBytes: storiesResult.bytes +
          trashResult.bytes +
          sharedResult.bytes +
          lruResult.bytes,
    );
  }

  /// Permanently deletes all files inside `Quest/.trash/` and removes their DB index rows.
  Future<int> emptyTrash() async {
    if (kIsWeb) return 0;
    await _dirs.ensureInitialized();
    final res = await _deleteAllFiles(_dirs.trashDir);
    await (_db.delete(_db.mediaIndex)
          ..where((t) => t.trashedAtMs.isNotNull()))
        .go();
    return res.bytes;
  }

  /// Clears volatile temporary directories (`.Thumbs/`, `.Links/`, `.Shared/`).
  Future<int> clearTemporaryCaches() async {
    if (kIsWeb) return 0;
    await _dirs.ensureInitialized();
    int total = 0;
    for (final dir in [_dirs.thumbsDir, _dirs.linksDir, _dirs.sharedDir]) {
      total += (await _deleteAllFiles(dir)).bytes;
    }
    return total;
  }

  Future<({int count, int bytes})> _purgeOlderThan(
    Directory dir,
    Duration maxAge,
    DateTime now,
  ) async {
    if (!await dir.exists()) return (count: 0, bytes: 0);
    int count = 0;
    int bytes = 0;
    final cutoff = now.subtract(maxAge);
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && p.basename(entity.path) != '.nomedia') {
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            bytes += stat.size;
            await entity.delete();
            count++;
          }
        } catch (_) {}
      }
    }
    return (count: count, bytes: bytes);
  }

  Future<({int count, int bytes})> _purgeTrashOlderThan(
    Duration retention,
    DateTime now,
  ) async {
    final res = await _purgeOlderThan(_dirs.trashDir, retention, now);
    final cutoffMs = now.subtract(retention).millisecondsSinceEpoch;
    try {
      await (_db.delete(_db.mediaIndex)
            ..where((t) =>
                t.trashedAtMs.isNotNull() &
                t.trashedAtMs.isSmallerThanValue(cutoffMs)))
          .go();
    } catch (_) {}
    return res;
  }

  Future<({int count, int bytes})> _enforceLruCap(
    List<Directory> dirs,
    int maxBytes,
  ) async {
    final files = <({File file, DateTime modified, int size})>[];
    int totalBytes = 0;

    for (final dir in dirs) {
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File && p.basename(entity.path) != '.nomedia') {
          try {
            final stat = await entity.stat();
            totalBytes += stat.size;
            files.add((file: entity, modified: stat.modified, size: stat.size));
          } catch (_) {}
        }
      }
    }

    if (totalBytes <= maxBytes) return (count: 0, bytes: 0);

    // Oldest modified first
    files.sort((a, b) => a.modified.compareTo(b.modified));
    int count = 0;
    int reclaimed = 0;

    for (final entry in files) {
      if (totalBytes - reclaimed <= maxBytes) break;
      try {
        await entry.file.delete();
        reclaimed += entry.size;
        count++;
      } catch (_) {}
    }

    return (count: count, bytes: reclaimed);
  }

  Future<({int count, int bytes})> _deleteAllFiles(Directory dir) async {
    if (!await dir.exists()) return (count: 0, bytes: 0);
    int count = 0;
    int bytes = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && p.basename(entity.path) != '.nomedia') {
        try {
          bytes += await entity.length();
          await entity.delete();
          count++;
        } catch (_) {}
      }
    }
    return (count: count, bytes: bytes);
  }
}
