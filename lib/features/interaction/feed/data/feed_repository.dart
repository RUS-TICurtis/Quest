import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:flutter/foundation.dart';

final feedRepositoryProvider = Provider(
  (ref) => FeedRepository(
    Supabase.instance.client,
    ref.read(localDatabaseProvider),
    ref.read(localStorageServiceProvider),
  ),
);

class FeedRepository {
  final SupabaseClient _supabase;
  final LocalDatabaseService _localDb;
  final LocalStorageService _localStorage;

  FeedRepository(this._supabase, this._localDb, this._localStorage);

  Future<({List<CreatorVideo> videos, Map<String, dynamic>? nextCursor})>
  getFeed({
    String seed = 'default',
    Map<String, dynamic>? cursor,
    int limit = 15,
  }) async {
    // 1. Load active liked IDs for this device/user
    final likedSet = _localStorage.getLikedVideoIds();
    final currentUserId = _supabase.auth.currentUser?.id;

    if (currentUserId != null && currentUserId.isNotEmpty) {
      try {
        final reactions = await _supabase
            .from('video_reactions')
            .select('video_id')
            .eq('user_id', currentUserId);
        final remoteLiked = <String>{};
        for (final r in (reactions as List<dynamic>)) {
          final vid = r['video_id']?.toString();
          if (vid != null) remoteLiked.add(vid);
        }
        // Authoritative server replace so unlikes on other devices sync cleanly
        likedSet
          ..clear()
          ..addAll(remoteLiked);
        await _localStorage.setLikedVideoIds(likedSet);
      } catch (_) {}
    }

    try {
      // Load seen IDs from Hive Box for deduplication (capped at 200)
      final seenIds = _localDb.getSeenVideoIds();

      final response = await _supabase.functions.invoke(
        'get-feed',
        body: {
          'seed': seed,
          'cursor': cursor,
          'limit': limit,
          'seen_ids': seenIds,
          'recent_genres': [],
        },
      );

      final data = response.data;
      if (data == null || data['videos'] == null) {
        return (videos: <CreatorVideo>[], nextCursor: null);
      }

      final videosList = (data['videos'] as List).map((v) {
        // The edge function maps creator fields inside profiles:{username, avatar_url}
        // Flatten them for the model
        final profile = v['profiles'] as Map<String, dynamic>?;
        if (profile != null) {
          v['creator_username'] = profile['username'];
          v['creator_avatar_url'] = profile['avatar_url'];
        }
        final vidId = v['id']?.toString() ?? '';
        v['is_liked'] = likedSet.contains(vidId);
        return CreatorVideo.fromJson(v);
      }).toList();

      // If edge feed returned very few videos on page 1 (e.g. seen_ids filtered
      // most of a small catalog or feed_rankings hasn't refreshed yet), supplement
      // directly from the unified 'videos' table.
      if (videosList.length < 2 && cursor == null) {
        try {
          final existingIds = videosList.map((v) => v.id).toSet();
          final dbVideos = await _supabase
              .from('videos')
              .select('*, profiles(username, name, avatar_url)')
              .eq('video_type', 'feed')
              .order('created_at', ascending: false)
              .limit(limit);

          for (final raw in (dbVideos as List)) {
            final v = Map<String, dynamic>.from(raw as Map);
            final vidId = v['id']?.toString() ?? '';
            if (existingIds.contains(vidId)) continue;
            final profile = v['profiles'] as Map<String, dynamic>?;
            if (profile != null) {
              v['creator_username'] = profile['username'] ?? profile['name'];
              v['creator_avatar_url'] = profile['avatar_url'];
            }
            v['is_liked'] = likedSet.contains(vidId);
            videosList.add(CreatorVideo.fromJson(v));
            existingIds.add(vidId);
          }
        } catch (supErr) {
          debugPrint('[FeedRepository] Supplement query notice: $supErr');
        }
      }

      // Cache fetched videos to Isar (enables offline feed on next open)
      final toCache = (data['videos'] as List)
          .map((v) => CachedFeedVideo.fromJson(v as Map<String, dynamic>))
          .toList();
      unawaited(_localDb.cacheFeedVideos(toCache));

      return (
        videos: videosList,
        nextCursor: data['next_cursor'] as Map<String, dynamic>?,
      );
    } catch (e) {
      debugPrint('[FeedRepository] get-feed edge function notice: $e');

      // Fallback 1: Try direct DB query on unified 'videos' table with profile join
      try {
        final dbVideos = await _supabase
            .from('videos')
            .select('*, profiles(username, name, avatar_url)')
            .eq('video_type', 'feed')
            .order('created_at', ascending: false)
            .limit(limit);

        if (dbVideos.isNotEmpty) {
          final list = (dbVideos as List).map((raw) {
            final v = Map<String, dynamic>.from(raw as Map);
            final profile = v['profiles'] as Map<String, dynamic>?;
            if (profile != null) {
              v['creator_username'] = profile['username'] ?? profile['name'];
              v['creator_avatar_url'] = profile['avatar_url'];
            }
            final vidId = v['id']?.toString() ?? '';
            v['is_liked'] = likedSet.contains(vidId);
            return CreatorVideo.fromJson(v);
          }).toList();

          // Cache to local database for offline resilience
          final toCache = (dbVideos as List)
              .map((v) => CachedFeedVideo.fromJson(v as Map<String, dynamic>))
              .toList();
          unawaited(_localDb.cacheFeedVideos(toCache));

          return (videos: list, nextCursor: null);
        }
      } catch (dbErr) {
        debugPrint('[FeedRepository] Videos table fallback notice: $dbErr');
      }

      // Fallback 2: Return Hive-cached videos from previous sessions
      try {
        final cached = _localDb.getCachedFeedVideos(limit: limit);
        if (cached.isNotEmpty) {
          debugPrint('[FeedRepository] Serving ${cached.length} Hive-cached videos');
          final list = cached.map((c) {
            return CreatorVideo(
              id: c.videoId,
              creatorId: c.creatorId ?? '',
              videoUrl: c.videoUrl,
              muxPlaybackId: c.muxPlaybackId,
              thumbnailUrl: c.thumbnailUrl ?? '',
              title: c.title ?? '',
              description: c.description ?? '',
              viewCount: c.viewCount,
              likeCount: c.likeCount,
              commentCount: c.commentCount,
              shareCount: c.shareCount,
              createdAt: c.cachedAt,
              engagementScore: c.engagementScore,
              durationSeconds: c.durationSeconds,
              creatorUsername: c.creatorUsername,
              creatorAvatarUrl: c.creatorAvatarUrl,
              isLiked: likedSet.contains(c.videoId),
              overlayItems: MediaOverlayItem.listFromJson(c.overlayItemsJson),
            );
          }).toList();
          return (videos: list, nextCursor: null);
        }
      } catch (cacheErr) {
        debugPrint('[FeedRepository] Cache fallback notice: $cacheErr');
      }

      // No mock/sample fallback: Return truthful empty list when no videos exist
      return (videos: <CreatorVideo>[], nextCursor: null);
    }
  }

  /// Marks a video as seen locally (used to populate seen_ids on next page load).
  Future<void> markVideoSeen(String videoId) async {
    unawaited(_localDb.markVideoSeen(videoId));
  }

  /// Persists an explicit like/unlike action without double-toggling.
  ///
  /// Uses `like-video` with an explicit `action` (`'like'` or `'unlike'`) as the
  /// primary path (which atomically updates `video_reactions` and counters), and
  /// falls back to direct `video_reactions` + `interact-video` only if the
  /// primary edge function fails.
  Future<void> likeVideo(String videoId, {required bool liked}) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final action = liked ? 'like' : 'unlike';
    await _localStorage.setVideoLiked(videoId, liked);

    if (liked) {
      unawaited(_localDb.incrementLikeCount(videoId));
    } else {
      unawaited(_localDb.decrementLikeCount(videoId));
    }

    // 1. Primary path: idempotent like-video edge function with explicit action
    try {
      final res = await _supabase.functions.invoke(
        'like-video',
        body: {'video_id': videoId, 'action': action},
      );
      if (res.status >= 200 && res.status < 300) {
        return;
      }
    } catch (e) {
      debugPrint('[FeedRepository] like-video primary notice: $e');
    }

    // 2. Fallback path: direct video_reactions write
    var wroteRemote = false;
    var missingRemoteRecord = false;
    if (currentUserId != null && currentUserId.isNotEmpty) {
      try {
        if (liked) {
          await _supabase.from('video_reactions').upsert({
            'video_id': videoId,
            'user_id': currentUserId,
            'reaction_type': 'heart',
          });
        } else {
          await _supabase
              .from('video_reactions')
              .delete()
              .eq('video_id', videoId)
              .eq('user_id', currentUserId);
        }
        wroteRemote = true;
      } catch (dbErr) {
        final msg = dbErr.toString();
        if (msg.contains('23503') || msg.contains('404')) {
          // Video is local/seeded or not in feed_videos; keep local like state.
          missingRemoteRecord = true;
        }
        debugPrint('[FeedRepository] video_reactions fallback notice: $dbErr');
      }
    }

    if (!wroteRemote &&
        !missingRemoteRecord &&
        currentUserId != null &&
        currentUserId.isNotEmpty) {
      // Revert local preference & cached counter so UI & caller can roll back cleanly
      await _localStorage.setVideoLiked(videoId, !liked);
      if (liked) {
        unawaited(_localDb.decrementLikeCount(videoId));
      } else {
        unawaited(_localDb.incrementLikeCount(videoId));
      }
      throw Exception('Unable to update like right now');
    }
  }

  /// Optimistically increments share count and fires interact-video.
  Future<void> shareVideo(String videoId) async {
    try {
      await _supabase.functions.invoke(
        'interact-video',
        body: {'video_id': videoId, 'action': 'share'},
      );
    } catch (e) {
      debugPrint('[FeedRepository] shareVideo notice: $e');
    }
  }

  /// Deletes a feed video owned by the current user.
  Future<void> deleteVideo(String videoId) async {
    try {
      await _supabase.functions.invoke(
        'delete-experience',
        body: {'id': videoId},
      );
    } catch (_) {
      await _supabase.from('videos').delete().eq('id', videoId);
    }
  }
}

/// Fire-and-forget helper that suppresses the unawaited warning.
void unawaited(Future<void> f) {}
