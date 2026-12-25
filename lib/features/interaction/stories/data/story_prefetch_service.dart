import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';

final storyPrefetchServiceProvider = Provider<StoryPrefetchService>((ref) {
  return StoryPrefetchService(
    directories: ref.read(questStorageDirectoriesProvider),
    localDb: ref.read(localDatabaseProvider),
    prefs: ref.read(localStorageServiceProvider),
  );
});

/// WhatsApp-inspired background Story prefetching & local `.Stories/` cache engine:
/// - **Always-on prefetch**: Downloads upcoming story images & direct (non-HLS)
///   videos on both Wi-Fi and cellular into `Quest/Media/.Stories/` (which carries `.nomedia`).
/// - **Atomic `.tmp` staging**: Downloads chunks into `Quest/.Shared/*.tmp`
///   before moving atomically into `Quest/Media/.Stories/<storyId><ext>`.
/// - **24h hard cleanup**: Sweeps expired Drift rows and orphaned `.Stories/`
///   files older than 24 hours on every feed prefetch cycle.
/// - **Zero false view receipts**: Prefetching NEVER calls `markAsSeen()`.
class StoryPrefetchService {
  static const int _maxConcurrent = 2;
  static const int _maxPrefetchVideoBytes = 15 * 1024 * 1024; // 15 MB mobile guard

  final QuestStorageDirectories directories;
  final LocalDatabaseService localDb;
  final LocalStorageService prefs;

  final Set<String> _inFlight = <String>{};

  StoryPrefetchService({
    required this.directories,
    required this.localDb,
    required this.prefs,
  });

  /// Background predictive prefetch after stories hydrate (capped to top 8).
  /// Downloads both images and direct videos regardless of Wi-Fi / cellular.
  /// Also sweeps expired Drift story rows and orphaned `.Stories/` files (> 24h).
  Future<void> prefetchFeedStories(List<StoryItem> stories) async {
    if (kIsWeb) return;
    await sweepExpiredStories();
    if (stories.isEmpty) return;
    await _prefetchBatch(stories.take(8).toList(), allowVideos: true);
  }

  /// Hard 24-hour garbage collection anchored to sender-side TTL (`createdAt + 24h`):
  /// 1. Prunes expired Drift `stories` rows and their referenced files.
  /// 2. Sweeps any `.Stories/` file whose story is no longer in the active Drift
  ///    cache (sender deleted early or expired) or older than [maxAge], preserving `.nomedia`.
  Future<int> sweepExpiredStories({
    Duration maxAge = const Duration(hours: 24),
  }) async {
    if (kIsWeb) return 0;
    int deletedFiles = 0;
    try {
      await localDb.pruneExpiredStories();
      final storiesDir = directories.storiesDir;
      if (!await storiesDir.exists()) return 0;

      final activeSafeIds = localDb
          .getCachedStories()
          .map((s) => s.storyId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_'))
          .toSet();
      final cutoff = DateTime.now().subtract(maxAge);

      await for (final entity in storiesDir.list(followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path);
          if (name == '.nomedia') continue;
          final baseId = p.basenameWithoutExtension(name);
          final isOrphaned = !activeSafeIds.contains(baseId);
          final stat = await entity.stat();
          if (isOrphaned || stat.modified.isBefore(cutoff)) {
            await entity.delete();
            deletedFiles++;
          }
        }
      }
    } catch (e) {
      debugPrint('[StoryPrefetchService] Sweep notice: $e');
    }
    return deletedFiles;
  }

  /// Sequential lookahead triggered the moment a user opens a story:
  /// prefetches the next 2 slides of the current author and the first slide
  /// of the next author in the queue (regardless of Wi-Fi / cellular).
  Future<void> prefetchLookahead({
    required List<StoryItem> currentAuthorStories,
    required int currentIndex,
    List<StoryItem> nextAuthorStories = const [],
  }) async {
    if (kIsWeb) return;
    final targets = <StoryItem>[];

    for (int i = currentIndex + 1;
        i <= currentIndex + 2 && i < currentAuthorStories.length;
        i++) {
      targets.add(currentAuthorStories[i]);
    }
    if (nextAuthorStories.isNotEmpty) {
      targets.add(nextAuthorStories.first);
    }

    await _prefetchBatch(targets, allowVideos: true);
  }

  /// Downloads a single non-HLS story asset atomically into `Quest/Media/.Stories/`
  /// and records its `localMediaPath` in Drift `stories` (without marking seen).
  Future<String?> prefetchSingle(
    StoryItem story, {
    bool allowVideo = true,
  }) async {
    if (kIsWeb || _inFlight.contains(story.id)) return null;

    // Already cached locally on disk
    final existingPath =
        story.localMediaPath ?? localDb.getCachedStory(story.id)?.localMediaPath;
    if (existingPath != null &&
        existingPath.isNotEmpty &&
        await File(existingPath).exists()) {
      return existingPath;
    }

    final isVideo = _isVideoStory(story);
    if (isVideo && !allowVideo) return null;

    final remoteUrl = isVideo
        ? (story.videoUrl ?? '')
        : (story.content ?? '');
    if (remoteUrl.isEmpty ||
        (!remoteUrl.startsWith('http://') && !remoteUrl.startsWith('https://'))) {
      return null;
    }

    // Never try to download an HLS/DASH manifest as a flat file
    if (MuxStreamUrlOptimizer.isAdaptiveStreamUrl(remoteUrl)) {
      return null;
    }

    _inFlight.add(story.id);
    File? tmpFile;
    try {
      await directories.ensureInitialized();
      final safeId = story.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final ext = _inferExtension(remoteUrl, isVideo: isVideo);
      final destPath = p.join(directories.storiesDir.path, '$safeId$ext');
      if (await File(destPath).exists()) {
        await localDb.updateStoryLocalMediaPath(story.id, destPath);
        return destPath;
      }

      tmpFile = File(
        p.join(
          directories.sharedDir.path,
          'story_${safeId}_${DateTime.now().microsecondsSinceEpoch}.tmp',
        ),
      );

      final client = HttpClient();
      try {
        final req =
            await client.getUrl(Uri.parse(remoteUrl)).timeout(const Duration(seconds: 12));
        final res = await req.close().timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) return null;
        if (isVideo &&
            res.contentLength > 0 &&
            res.contentLength > _maxPrefetchVideoBytes) {
          await res.drain<void>();
          return null;
        }
        final sink = tmpFile.openWrite();
        await res.pipe(sink);
      } finally {
        client.close();
      }

      if (!await tmpFile.exists() || await tmpFile.length() == 0) {
        return null;
      }

      try {
        await tmpFile.rename(destPath);
      } catch (_) {
        await tmpFile.copy(destPath);
        await tmpFile.delete();
      }
      tmpFile = null;

      await localDb.updateStoryLocalMediaPath(story.id, destPath);
      return destPath;
    } catch (e) {
      debugPrint('[StoryPrefetchService] Prefetch notice (${story.id}): $e');
      return null;
    } finally {
      _inFlight.remove(story.id);
      if (tmpFile != null) {
        try {
          if (await tmpFile.exists()) await tmpFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _prefetchBatch(
    List<StoryItem> items, {
    required bool allowVideos,
  }) async {
    for (int i = 0; i < items.length; i += _maxConcurrent) {
      final chunk = items.sublist(
        i,
        (i + _maxConcurrent).clamp(0, items.length),
      );
      await Future.wait(
        chunk.map((s) => prefetchSingle(s, allowVideo: allowVideos)),
      );
    }
  }

  bool _isVideoStory(StoryItem s) =>
      (s.muxPlaybackId != null && s.muxPlaybackId!.isNotEmpty) ||
      (s.videoUrl != null && s.videoUrl!.isNotEmpty);

  String _inferExtension(String url, {required bool isVideo}) {
    final uri = Uri.tryParse(url);
    final ext = uri != null ? p.extension(uri.path).toLowerCase() : '';
    if (ext.isNotEmpty && ext.length <= 5) return ext;
    return isVideo ? '.mp4' : '.jpg';
  }
}
