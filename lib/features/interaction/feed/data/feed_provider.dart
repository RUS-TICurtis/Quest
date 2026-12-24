import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/features/interaction/feed/data/feed_repository.dart';
import 'package:quest/features/interaction/feed/presentation/controller/feed_controller.dart';
import 'package:quest/core/models/creator_video.dart';

final feedControllerProvider = Provider.autoDispose<FeedController>((ref) {
  ref.keepAlive();
  final repository = ref.watch(feedRepositoryProvider);

  Map<String, dynamic>? nextCursor;
  bool isFetching = false;
  bool hasMore = true;
  bool disposed = false;

  late final FeedController controller;

  // Shared fetch logic — used by both callbacks.
  Future<void> doFetch({bool silent = false}) async {
    if (disposed || isFetching || !hasMore) return;
    isFetching = true;
    try {
      final result = await repository.getFeed(cursor: nextCursor);
      if (disposed) return;
      if (result.videos.isEmpty) {
        hasMore = false;
        controller.onFetchComplete();
      } else {
        nextCursor = result.nextCursor;
        if (nextCursor == null) {
          hasMore = false;
        }
        controller.appendVideos(result.videos);
        // appendVideos already calls onFetchComplete internally via
        // setting _isFetchingMore = false and isLoadingMore = false.
      }
    } catch (_) {
      if (!disposed) controller.onFetchComplete();
    } finally {
      isFetching = false;
    }
  }

  controller = FeedController(
    // Urgent: user within 2 items of end — spinner already shown via isLoadingMore.
    onFetchMore: () => doFetch(silent: false),
    // Silent: user within 5 items of end — no spinner, prefetch in background.
    onSilentPrefetch: () => doFetch(silent: true),
  );

  // Subscribe to live counter updates (likes, comments, shares) on loaded feed videos.
  final realtimeChannel = Supabase.instance.client
      .channel('feed_video_counters')
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'videos',
        callback: (payload) {
          if (disposed) return;
          final rec = payload.newRecord;
          final videoId = rec['id']?.toString();
          if (videoId == null || videoId.isEmpty) return;
          controller.applyRealtimeCounts(
            videoId,
            likeCount: (rec['like_count'] as num?)?.toInt(),
            commentCount: (rec['comment_count'] as num?)?.toInt(),
            shareCount: (rec['share_count'] as num?)?.toInt(),
          );
        },
      )
      .subscribe();

  // Register dispose callback so ValueNotifiers & Realtime channel are released
  // when feedControllerProvider is invalidated or disposed (e.g., on sign-out).
  ref.onDispose(() {
    disposed = true;
    unawaited(Supabase.instance.client.removeChannel(realtimeChannel));
    controller.dispose();
  });

  // Initial fetch
  Future.microtask(() async {
    if (disposed) return;
    isFetching = true;
    try {
      final result = await repository.getFeed();
      if (disposed) return;
      if (result.videos.isEmpty) {
        hasMore = false;
        controller.setInitialLoadComplete();
      } else {
        nextCursor = result.nextCursor;
        controller.setVideos(result.videos);
      }
    } catch (_) {
      if (!disposed) controller.setInitialLoadComplete();
    } finally {
      isFetching = false;
      if (!disposed) controller.onFetchComplete();
    }
  });

  return controller;
});

final feedStateProvider = FutureProvider.autoDispose<List<CreatorVideo>>((
  ref,
) async {
  final repository = ref.watch(feedRepositoryProvider);
  final result = await repository.getFeed();
  return result.videos;
});
