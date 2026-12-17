import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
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
/// - **Wi-Fi**: Prefetches upcoming story images & direct (non-HLS) videos into
///   `Quest/Media/.Stories/` (which carries `.nomedia`).
/// - **Cellular**: Restricts background prefetching to lightweight images only
///   (adaptive Mux `.m3u8` videos stream on demand at 720p).
/// - **Atomic `.tmp` staging**: Downloads chunks into `Quest/.Shared/*.tmp`
///   before moving atomically into `Quest/Media/.Stories/<storyId><ext>`.
/// - **Zero false view receipts**: Prefetching NEVER calls `markAsSeen()`.
class StoryPrefetchService {
  static const int _maxConcurrent = 2;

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
  Future<void> prefetchFeedStories(List<StoryItem> stories) async {
    if (kIsWeb || stories.isEmpty) return;
    final isWifi = await _isOnWifi();
    if (prefs.wifiOnly && !isWifi) {
      // On cellular with Wi-Fi-only enabled, skip background video prefetch;
      // only prefetch lightweight image stories (up to 4).
      final imageOnly = stories
          .where((s) => !_isVideoStory(s) && _hasRemoteUrl(s))
          .take(4)
          .toList();
      await _prefetchBatch(imageOnly, allowVideos: false);
      return;
    }

    await _prefetchBatch(stories.take(8).toList(), allowVideos: isWifi);
  }

  /// Sequential lookahead triggered the moment a user opens a story:
  /// prefetches the next 2 slides of the current author and the first slide
  /// of the next author in the queue.
  Future<void> prefetchLookahead({
    required List<StoryItem> currentAuthorStories,
    required int currentIndex,
    List<StoryItem> nextAuthorStories = const [],
  }) async {
    if (kIsWeb) return;
    final isWifi = await _isOnWifi();
    final targets = <StoryItem>[];

    for (int i = currentIndex + 1;
        i <= currentIndex + 2 && i < currentAuthorStories.length;
        i++) {
      targets.add(currentAuthorStories[i]);
    }
    if (nextAuthorStories.isNotEmpty) {
      targets.add(nextAuthorStories.first);
    }

    await _prefetchBatch(targets, allowVideos: isWifi || !prefs.wifiOnly);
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

  Future<bool> _isOnWifi() async {
    try {
      final res = await Connectivity().checkConnectivity();
      return res.contains(ConnectivityResult.wifi) ||
          res.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return true;
    }
  }

  bool _isVideoStory(StoryItem s) =>
      (s.muxPlaybackId != null && s.muxPlaybackId!.isNotEmpty) ||
      (s.videoUrl != null && s.videoUrl!.isNotEmpty);

  bool _hasRemoteUrl(StoryItem s) {
    final u = s.content ?? s.videoUrl ?? '';
    return u.startsWith('http://') || u.startsWith('https://');
  }

  String _inferExtension(String url, {required bool isVideo}) {
    final uri = Uri.tryParse(url);
    final ext = uri != null ? p.extension(uri.path).toLowerCase() : '';
    if (ext.isNotEmpty && ext.length <= 5) return ext;
    return isVideo ? '.mp4' : '.jpg';
  }
}
