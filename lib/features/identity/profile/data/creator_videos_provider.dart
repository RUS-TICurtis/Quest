import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/storage/local_database_service.dart';

class CreatorVideosNotifier extends AsyncNotifier<List<CreatorVideo>> {
  @override
  Future<List<CreatorVideo>> build() async {
    return _fetchCreatorVideos();
  }

  Future<List<CreatorVideo>> _fetchCreatorVideos() async {
    final client = Supabase.instance.client;
    final currentUserId = client.auth.currentUser?.id;

    List<CreatorVideo> videos = [];

    // 1. Fetch from Supabase if online and user is authenticated
    if (currentUserId != null && currentUserId.isNotEmpty) {
      try {
        final res = await client
            .from('videos')
            .select('*, profiles(username, avatar_url)')
            .eq('user_id', currentUserId)
            .order('created_at', ascending: false)
            .limit(50);

        if (res.isNotEmpty) {
          videos = (res as List).map((row) {
            final profile = row['profiles'] as Map<String, dynamic>?;
            if (profile != null) {
              row['creator_username'] = profile['username'];
              row['creator_avatar_url'] = profile['avatar_url'];
            }
            return CreatorVideo.fromJson(row as Map<String, dynamic>);
          }).toList();
        }
      } catch (e) {
        debugPrint('[CreatorVideosProvider] videos query notice: $e');
      }
    }

    // 2. Check local database for any cached / offline videos by this creator
    try {
      final localDb = ref.read(localDatabaseProvider);
      final cached = localDb.getCachedFeedVideos(limit: 50);
      final myCached = cached.where((c) =>
          c.creatorId == currentUserId ||
          (currentUserId == null && c.creatorId == 'u_me'));

      for (final c in myCached) {
        if (!videos.any((v) => v.id == c.videoId)) {
          videos.add(
            CreatorVideo(
              id: c.videoId,
              creatorId: c.creatorId ?? 'u_me',
              videoUrl: c.videoUrl,
              thumbnailUrl: c.thumbnailUrl ?? '',
              title: c.title ?? 'Experience',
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
            ),
          );
        }
      }
    } catch (_) {}

    return videos;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchCreatorVideos());
  }

  void addVideoLocally(CreatorVideo video) {
    final current = state.value ?? [];
    state = AsyncData([
      video,
      ...current.where((v) => v.id != video.id),
    ]);
  }

  Future<bool> updateVideoMetadata({
    required String videoId,
    required String title,
    required String description,
  }) async {
    final current = state.value ?? [];
    state = AsyncData(
      current.map((v) {
        if (v.id == videoId) {
          return v.copyWith(title: title, description: description);
        }
        return v;
      }).toList(),
    );

    final client = Supabase.instance.client;
    try {
      await client.from('videos').update({
        'title': title,
        'description': description,
      }).eq('id', videoId);
      return true;
    } catch (e) {
      debugPrint('[CreatorVideosProvider] Error updating video metadata: $e');
      state = AsyncData(current);
      return false;
    }
  }

  Future<bool> updateVideoVisibility({
    required String videoId,
    required String visibility,
  }) async {
    final current = state.value ?? [];
    state = AsyncData(
      current.map((v) {
        if (v.id == videoId) {
          return v.copyWith(visibility: visibility);
        }
        return v;
      }).toList(),
    );

    final client = Supabase.instance.client;
    try {
      await client.from('videos').update({
        'visibility': visibility,
      }).eq('id', videoId);
      return true;
    } catch (e) {
      debugPrint('[CreatorVideosProvider] Error updating video visibility: $e');
      state = AsyncData(current);
      return false;
    }
  }

  Future<bool> deleteVideo(String videoId) async {
    final client = Supabase.instance.client;
    final previousState = state.value ?? [];

    // Optimistic removal
    state = AsyncData(previousState.where((v) => v.id != videoId).toList());

    try {
      // 1. Try deleting via delete-experience edge function
      try {
        await client.functions.invoke(
          'delete-experience',
          body: {'id': videoId},
        );
      } catch (_) {
        // Direct DB deletion fallback
        await client.from('videos').delete().eq('id', videoId);
      }
      return true;
    } catch (e) {
      debugPrint('[CreatorVideosProvider] Error deleting video: $e');
      // Rollback on hard error
      state = AsyncData(previousState);
      return false;
    }
  }
}

final creatorVideosProvider =
    AsyncNotifierProvider<CreatorVideosNotifier, List<CreatorVideo>>(() {
  return CreatorVideosNotifier();
});
