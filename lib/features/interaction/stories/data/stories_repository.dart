import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/models/cached_story.dart';
import 'stories_provider.dart';

abstract class StoriesRepository {
  List<StoryItem> getCachedStories();
  Future<List<StoryItem>> getStories();
  Future<StoryItem> addStory(StoryItem story);
  Future<StoryItem> cacheSenderStoryLocally(StoryItem story, String sourcePath);
  Future<void> deleteStory(String storyId);
  Future<void> markAsSeen(String storyId);
}

class SupabaseStoriesRepository implements StoriesRepository {
  final SupabaseClient _client;
  final LocalDatabaseService _localDb;
  final LocalStorageService? _prefs;

  SupabaseStoriesRepository(this._client, this._localDb, [this._prefs]);

  @override
  List<StoryItem> getCachedStories() {
    final cached = _localDb.getValidStories();
    return cached.map((c) {
      final type = StoryItem.inferMediaType(
        muxPlaybackId: c.muxPlaybackId,
        videoUrl: c.mediaUrl,
        content: c.mediaUrl,
        localMediaPath: c.localMediaPath,
      );
      return StoryItem(
        id: c.storyId,
        authorId: c.userId,
        authorName: c.authorName,
        communityName: c.communityName ?? 'Community',
        caption: c.caption ?? '',
        authorAvatar: c.authorAvatar,
        isSeen: c.isSeen,
        createdAt: c.createdAt,
        content: type == StoryMediaType.image ? c.mediaUrl : null,
        videoUrl: type == StoryMediaType.video ? c.mediaUrl : null,
        muxPlaybackId: c.muxPlaybackId,
        localMediaPath: c.localMediaPath,
        isMe: _client.auth.currentUser?.id == c.userId,
        overlayItems: MediaOverlayItem.listFromJson(c.overlayItemsJson),
        mediaType: type,
      );
    }).toList();
  }

  @override
  Future<List<StoryItem>> getStories() async {
    // Always enforce exact 24h TTL pruning on disk & Drift first
    await _localDb.pruneExpiredStories();
    final localStories = getCachedStories();
    final List<StoryItem> combined = [];
    final currentUserId = _client.auth.currentUser?.id;
    bool fetchedFromServer = false;

    // 1. Fetch from 'videos' table (where video_type = 'story')
    try {
      final videosData = await _client
          .from('videos')
          .select('*, profiles(username, name, avatar_url)')
          .eq('video_type', 'story')
          .order('created_at', ascending: false);

      for (var row in videosData) {
        final profile = row['profiles'] as Map<String, dynamic>?;
        final authorUsername = profile?['username'] ?? profile?['name'] ?? 'Explorer';
        final authorAvatar = profile?['avatar_url'] as String?;
        final videoCreatorId = row['user_id']?.toString();
        final isOwner = currentUserId != null && videoCreatorId == currentUserId;

        final rawVideoUrl = row['video_url'] as String?;
        final rawMuxId = row['mux_playback_id'] as String?;
        final type = StoryItem.inferMediaType(
          muxPlaybackId: rawMuxId,
          videoUrl: rawVideoUrl,
        );

        combined.add(StoryItem(
          id: row['id'].toString(),
          authorId: videoCreatorId,
          authorName: authorUsername.toString(),
          caption: (row['description'] ?? row['title'] ?? '').toString(),
          content: type == StoryMediaType.image ? rawVideoUrl : null,
          videoUrl: type == StoryMediaType.video ? rawVideoUrl : null,
          muxPlaybackId: rawMuxId,
          authorAvatar: authorAvatar,
          isMe: isOwner,
          createdAt: row['created_at'] != null
              ? DateTime.tryParse(row['created_at'].toString())
              : null,
          viewsCount: (row['view_count'] as num?)?.toInt() ?? 0,
          overlayItems: MediaOverlayItem.listFromJson(row['overlay_items']),
          mediaType: type,
        ));
      }
      fetchedFromServer = true;
    } catch (e) {
      debugPrint('[SupabaseStoriesRepository] videos table query note: $e');
    }

    // 2. Fetch from 'stories' table
    try {
      final storiesData = await _client
          .from('stories')
          .select()
          .order('createdAt', ascending: false);

      for (var json in storiesData) {
        final story = StoryItem.fromJson(json);
        if (!combined.any((s) => s.id == story.id)) {
          combined.add(story);
        }
      }
      fetchedFromServer = true;
    } catch (e) {
      debugPrint('[SupabaseStoriesRepository] stories table query note: $e');
    }

    if (fetchedFromServer) {
      final now = DateTime.now();
      final fresh = combined
          .where(
            (s) =>
                s.createdAt == null ||
                s.createdAt!.add(const Duration(hours: 24)).isAfter(now),
          )
          .map((s) {
            final existing = _localDb.getCachedStory(s.id);
            final existingLocal = existing?.localMediaPath;
            return s.copyWith(
              localMediaPath: existingLocal ?? s.localMediaPath,
              isSeen: s.isSeen || (existing?.isSeen ?? false),
            );
          })
          .toList();

      if (fresh.isEmpty) {
        await _localDb.clearStoryCache();
        return const [];
      }

      final cachedStories = fresh.map((s) => CachedStory(
        storyId: s.id,
        authorName: s.authorName,
        communityName: s.communityName,
        caption: s.caption,
        authorAvatar: s.authorAvatar,
        mediaUrl: s.content ?? s.videoUrl,
        muxPlaybackId: s.muxPlaybackId,
        userId: s.isMe ? currentUserId : null,
        isSeen: s.isSeen,
        createdAt: s.createdAt ?? DateTime.now(),
        expiresAt: (s.createdAt ?? DateTime.now()).add(const Duration(hours: 24)),
        cachedAt: DateTime.now(),
        localMediaPath: s.localMediaPath,
        overlayItemsJson: MediaOverlayItem.listToJsonString(s.overlayItems),
      )).toList();

      await _localDb.cacheStories(cachedStories);
      return fresh;
    }

    return localStories;
  }

  @override
  Future<StoryItem> cacheSenderStoryLocally(
    StoryItem story,
    String sourcePath,
  ) async {
    final currentUserId = _client.auth.currentUser?.id;
    final managedPath = await _localDb.persistSenderStoryMedia(
      story.id,
      sourcePath,
    );
    final updated = managedPath != null
        ? story.copyWith(localMediaPath: managedPath)
        : story;
    final created = updated.createdAt ?? DateTime.now();
    await _localDb.cacheStories([
      CachedStory(
        storyId: updated.id,
        authorName: updated.authorName,
        communityName: updated.communityName,
        caption: updated.caption,
        authorAvatar: updated.authorAvatar,
        mediaUrl: updated.content ?? updated.videoUrl,
        muxPlaybackId: updated.muxPlaybackId,
        userId: currentUserId,
        isSeen: updated.isSeen,
        createdAt: created,
        expiresAt: created.add(const Duration(hours: 24)),
        cachedAt: DateTime.now(),
        localMediaPath: managedPath,
        overlayItemsJson:
            MediaOverlayItem.listToJsonString(updated.overlayItems),
      ),
    ]);
    return updated;
  }

  @override
  Future<StoryItem> addStory(StoryItem story) async {
    final currentUserId = _client.auth.currentUser?.id;

    // 1. Persist to central 'videos' table with video_type = 'story'
    try {
      final videoPayload = {
        'video_type': 'story',
        'video_url': story.videoUrl ?? story.content,
        'mux_playback_id': story.muxPlaybackId,
        'description': story.caption,
        'title': story.caption.isNotEmpty ? story.caption : 'Story Update',
        'user_id': currentUserId,
        'created_at': (story.createdAt ?? DateTime.now()).toIso8601String(),
      };
      await _client.from('videos').insert(videoPayload);
      debugPrint('[SupabaseStoriesRepository] Persisted story to videos table');
    } catch (vErr) {
      debugPrint('[SupabaseStoriesRepository] videos insert notice: $vErr');
    }

    // 2. Also insert into 'stories' table for backwards compatibility
    try {
      final payload = story.toSupabase();
      await _client.from('stories').insert(payload);
      debugPrint('[SupabaseStoriesRepository] Persisted story to stories table');
    } catch (sErr) {
      debugPrint('[SupabaseStoriesRepository] stories insert notice: $sErr');
    }

    // 3. Cache locally
    final cStory = CachedStory(
      storyId: story.id,
      authorName: story.authorName,
      communityName: story.communityName,
      caption: story.caption,
      authorAvatar: story.authorAvatar,
      mediaUrl: story.content ?? story.videoUrl,
      muxPlaybackId: story.muxPlaybackId,
      userId: currentUserId,
      isSeen: story.isSeen,
      createdAt: story.createdAt ?? DateTime.now(),
      expiresAt: (story.createdAt ?? DateTime.now()).add(const Duration(hours: 24)),
      cachedAt: DateTime.now(),
    );
    await _localDb.cacheStories([cStory]);

    return story;
  }

  @override
  Future<void> deleteStory(String storyId) async {
    await _localDb.deleteStoryFromCache(storyId);
    if (!storyId.startsWith('s_') && !storyId.startsWith('s')) {
      try {
        await _client.functions.invoke(
          'delete-experience',
          body: {'id': storyId},
        );
      } catch (e) {
        try {
          await _client.from('stories').delete().eq('id', storyId);
        } catch (innerErr) {
          debugPrint(
            '[SupabaseStoriesRepository] deleteStory fallback notice: $innerErr',
          );
        }
      }
    }
  }

  @override
  Future<void> markAsSeen(String storyId) async {
    // Always record view locally so the ring dims for this user,
    // even if Read Receipts are disabled.
    await _localDb.markStorySeen(storyId);

    // Respect the user's Read Receipts privacy setting before notifying remote.
    final sendRemoteReceipt = _prefs?.readReceipts ?? true;
    if (!sendRemoteReceipt) return;

    if (!storyId.startsWith('s_') && !storyId.startsWith('s')) {
      try {
        await _client
            .from('stories')
            .update({'isSeen': true})
            .eq('id', storyId);
      } catch (_) {}
    }
  }
}

final storiesRepositoryProvider = Provider<StoriesRepository>((ref) {
  final localDb = ref.watch(localDatabaseProvider);
  final prefs = ref.watch(localStorageServiceProvider);
  return SupabaseStoriesRepository(Supabase.instance.client, localDb, prefs);
});
