import 'dart:async';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'stories_repository.dart';
import 'story_prefetch_service.dart';

enum StoryMediaType { image, video, text, audio }

class StoryItem {
  final String id;
  final String? authorId;
  final String authorName;
  final String communityName;
  final String caption;
  final Color ringColor;
  final IconData icon;
  final bool isSeen;
  final DateTime? createdAt;
  final String? authorAvatar;
  final String? title;
  final String? content;
  final List<Color>? gradient;
  final bool isSpoiler;
  final String? muxPlaybackId;
  final String? videoUrl;
  final String? localMediaPath;
  final bool isMe;
  final int viewsCount;
  final List<MediaOverlayItem> overlayItems;
  final StoryMediaType mediaType;
  final Duration? explicitDuration;

  static final RegExp _videoExtRe = RegExp(
    r'\.(mp4|mov|m3u8|webm|mkv|avi|m4v|3gp)$',
    caseSensitive: false,
  );
  static final RegExp _imageExtRe = RegExp(
    r'\.(jpg|jpeg|png|webp|gif|heic|heif|avif|bmp)$',
    caseSensitive: false,
  );

  static bool isVideoPathOrUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    final clean = raw.trim().split('?').first.split('#').first.toLowerCase();
    if (_videoExtRe.hasMatch(clean)) return true;
    if (clean.contains('/video/upload/') || clean.contains('stream.mux.com')) {
      return true;
    }
    return false;
  }

  static bool isImagePathOrUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    final clean = raw.trim().split('?').first.split('#').first.toLowerCase();
    if (_imageExtRe.hasMatch(clean)) return true;
    if (clean.contains('/image/upload/')) return true;
    return false;
  }

  /// Infers the concrete [StoryMediaType] so image URLs stored in
  /// `public.videos.video_url` are never misrouted to a video player.
  static StoryMediaType inferMediaType({
    String? muxPlaybackId,
    String? videoUrl,
    String? content,
    String? localMediaPath,
  }) {
    if (muxPlaybackId != null && muxPlaybackId.trim().isNotEmpty) {
      return StoryMediaType.video;
    }
    final candidates = [localMediaPath, videoUrl, content];
    for (final c in candidates) {
      if (isVideoPathOrUrl(c)) return StoryMediaType.video;
    }
    for (final c in candidates) {
      if (isImagePathOrUrl(c)) return StoryMediaType.image;
    }
    for (final c in candidates) {
      if (c != null && c.trim().isNotEmpty) {
        final trimmed = c.trim();
        if (trimmed.startsWith('http://') ||
            trimmed.startsWith('https://') ||
            trimmed.startsWith('/') ||
            trimmed.contains(':\\')) {
          return StoryMediaType.image;
        }
      }
    }
    return StoryMediaType.text;
  }

  StoryItem({
    required this.id,
    this.authorId,
    required this.authorName,
    this.communityName = 'Community',
    this.caption = '',
    this.ringColor = AppColors.questBlue,
    this.icon = LucideIcons.zap,
    this.isSeen = false,
    this.createdAt,
    this.authorAvatar,
    this.title,
    this.content,
    this.gradient,
    this.isSpoiler = false,
    this.muxPlaybackId,
    this.videoUrl,
    this.localMediaPath,
    this.isMe = false,
    this.viewsCount = 0,
    this.overlayItems = const [],
    StoryMediaType? mediaType,
    this.explicitDuration,
  }) : mediaType = mediaType ??
            inferMediaType(
              muxPlaybackId: muxPlaybackId,
              videoUrl: videoUrl,
              content: content,
              localMediaPath: localMediaPath,
            );

  /// Smart WhatsApp/Instagram-style playback duration:
  /// - Images: >= 7.0s (extends up to 10.0s for captions > 120 chars)
  /// - Text: 4.0s + 50ms/char clamped to [5.0s, 12.0s]
  /// - Video/Audio: explicitDuration or 60s fallback (overridden by live media clock)
  Duration get resolvedDuration {
    if (explicitDuration != null && explicitDuration! > Duration.zero) {
      return explicitDuration!;
    }
    switch (mediaType) {
      case StoryMediaType.image:
        final len = caption.trim().length;
        if (len > 120) {
          final ms = (7000 + ((len - 120) * 25)).clamp(7000, 10000);
          return Duration(milliseconds: ms);
        }
        return const Duration(seconds: 7);
      case StoryMediaType.text:
        final len = caption.trim().length;
        final ms = (4000 + (len * 50)).clamp(5000, 12000);
        return Duration(milliseconds: ms);
      case StoryMediaType.video:
      case StoryMediaType.audio:
        return const Duration(seconds: 60);
    }
  }

  StoryItem copyWith({
    String? id,
    String? authorId,
    String? authorName,
    String? communityName,
    String? caption,
    Color? ringColor,
    IconData? icon,
    bool? isSeen,
    DateTime? createdAt,
    String? authorAvatar,
    String? title,
    String? content,
    List<Color>? gradient,
    bool? isSpoiler,
    String? muxPlaybackId,
    String? videoUrl,
    String? localMediaPath,
    bool? isMe,
    int? viewsCount,
    List<MediaOverlayItem>? overlayItems,
    StoryMediaType? mediaType,
    Duration? explicitDuration,
  }) {
    return StoryItem(
      id: id ?? this.id,
      authorId: authorId ?? this.authorId,
      authorName: authorName ?? this.authorName,
      communityName: communityName ?? this.communityName,
      caption: caption ?? this.caption,
      ringColor: ringColor ?? this.ringColor,
      icon: icon ?? this.icon,
      isSeen: isSeen ?? this.isSeen,
      createdAt: createdAt ?? this.createdAt,
      authorAvatar: authorAvatar ?? this.authorAvatar,
      title: title ?? this.title,
      content: content ?? this.content,
      gradient: gradient ?? this.gradient,
      isSpoiler: isSpoiler ?? this.isSpoiler,
      muxPlaybackId: muxPlaybackId ?? this.muxPlaybackId,
      videoUrl: videoUrl ?? this.videoUrl,
      localMediaPath: localMediaPath ?? this.localMediaPath,
      isMe: isMe ?? this.isMe,
      viewsCount: viewsCount ?? this.viewsCount,
      overlayItems: overlayItems ?? this.overlayItems,
      mediaType: mediaType ?? this.mediaType,
      explicitDuration: explicitDuration ?? this.explicitDuration,
    );
  }

  factory StoryItem.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    final rawCreatedAt = json['createdAt'] ?? json['created_at'];
    final rawPlaybackId = json['muxPlaybackId'] ?? json['mux_playback_id'];
    final rawAuthorName = json['authorName'] ??
        json['author_name'] ??
        profile?['name'] ??
        profile?['username'] ??
        'Explorer';
    final rawCommunity =
        json['communityName'] ?? json['community_name'] ?? 'Community';
    final rawAuthorAvatar = json['authorAvatar'] ??
        json['author_avatar'] ??
        json['avatar_url'] ??
        profile?['avatar_url'];
    final rawContent = json['content'] ?? json['media_url'];
    final rawVideoUrl = json['videoUrl'] ?? json['video_url'];
    final rawCaption = json['caption'] ?? json['description'] ?? json['title'] ?? '';

    String? currentUserId;
    try {
      currentUserId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {}
    final storyUserId = (json['user_id'] ??
            json['userId'] ??
            json['authorId'] ??
            json['author_id'])
        ?.toString();
    final bool isUserOwner =
        json['isMe'] as bool? ??
        json['is_me'] as bool? ??
        (storyUserId != null &&
            storyUserId.isNotEmpty &&
            currentUserId != null &&
            storyUserId == currentUserId);

    return StoryItem(
      id: (json['id'] ?? 's_${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      authorId: storyUserId,
      authorName: rawAuthorName.toString(),
      communityName: rawCommunity.toString(),
      caption: rawCaption.toString(),
      ringColor: Color(
        json['ringColor'] as int? ?? AppColors.questBlue.toARGB32(),
      ),
      icon: _getStoryIcon(json['icon'] as int?),
      isSeen: json['isSeen'] as bool? ?? json['is_seen'] as bool? ?? false,
      createdAt: rawCreatedAt != null
          ? DateTime.tryParse(rawCreatedAt.toString())
          : null,
      authorAvatar: rawAuthorAvatar?.toString(),
      title: json['title'] as String?,
      content: rawContent?.toString(),
      gradient: (json['gradient'] as List<dynamic>?)
          ?.map((e) => Color(e as int))
          .toList(),
      isSpoiler: json['isSpoiler'] as bool? ?? false,
      muxPlaybackId: rawPlaybackId?.toString(),
      videoUrl: rawVideoUrl?.toString(),
      isMe: isUserOwner,
      viewsCount: (json['viewsCount'] ?? json['views_count'] as int?) ?? 0,
      overlayItems: MediaOverlayItem.listFromJson(
        json['overlay_items'] ?? json['overlayItems'],
      ),
    );
  }

  static IconData _getStoryIcon(int? codePoint) {
    if (codePoint == LucideIcons.code.codePoint) return LucideIcons.code;
    if (codePoint == LucideIcons.rocket.codePoint) return LucideIcons.rocket;
    if (codePoint == LucideIcons.compass.codePoint) return LucideIcons.compass;
    if (codePoint == LucideIcons.brush.codePoint) return LucideIcons.brush;
    return LucideIcons.history;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'authorId': authorId,
      'authorName': authorName,
      'communityName': communityName,
      'caption': caption,
      'ringColor': ringColor.toARGB32(),
      'icon': icon.codePoint,
      'isSeen': isSeen,
      'createdAt': createdAt?.toIso8601String(),
      'authorAvatar': authorAvatar,
      'title': title,
      'content': content,
      'gradient': gradient?.map((e) => e.toARGB32()).toList(),
      'isSpoiler': isSpoiler,
      'muxPlaybackId': muxPlaybackId,
      'videoUrl': videoUrl,
      'isMe': isMe,
      'viewsCount': viewsCount,
      'overlay_items': overlayItems.map((e) => e.toJson()).toList(),
    };
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (authorId != null && authorId!.isNotEmpty) 'user_id': authorId,
      if (content != null || videoUrl != null) 'media_url': content ?? videoUrl,
      if (muxPlaybackId != null && muxPlaybackId!.isNotEmpty)
        'mux_playback_id': muxPlaybackId,
      'caption': caption,
      'authorName': authorName,
      'timeAgo': formattedTimeAgo,
      'isSeen': isSeen,
      if (authorAvatar != null && authorAvatar!.isNotEmpty)
        'authorAvatar': authorAvatar,
      if (communityName.isNotEmpty) 'communityName': communityName,
      'createdAt': createdAt?.toIso8601String() ?? DateTime.now().toIso8601String(),
    };
  }

  String get formattedTimeAgo => TimeUtils.formatStoryTime(createdAt);
}

class StoriesNotifier extends AsyncNotifier<List<StoryItem>> {
  late final StoriesRepository _repository;

  @override
  Future<List<StoryItem>> build() async {
    _repository = ref.watch(storiesRepositoryProvider);
    final prefetcher = ref.read(storyPrefetchServiceProvider);
    final cached = _repository.getCachedStories();
    if (cached.isNotEmpty) {
      unawaited(prefetcher.prefetchFeedStories(cached));
      // Instant display + background refresh
      Future.microtask(() async {
        try {
          final fresh = await _repository.getStories();
          state = AsyncData(fresh);
          if (fresh.isNotEmpty) {
            unawaited(prefetcher.prefetchFeedStories(fresh));
          }
        } catch (_) {}
      });
      return cached;
    }
    final fresh = await _repository.getStories();
    if (fresh.isNotEmpty) {
      unawaited(prefetcher.prefetchFeedStories(fresh));
    }
    return fresh;
  }

  Future<void> addStory(StoryItem newStory) async {
    addStoryLocally(newStory);

    try {
      await _repository.addStory(newStory);
    } catch (err) {
      debugPrint('[StoriesNotifier] addStory persistence notice: $err');
    }
  }

  void addStoryLocally(StoryItem newStory) {
    final currentList = state.value ?? [];
    // Optimistically update Riverpod state immediately
    state = AsyncData([
      newStory,
      ...currentList.where((s) => s.id != newStory.id),
    ]);
  }

  /// Persists the sender's uploaded story media locally for 24h so they
  /// never need to re-download their own story.
  Future<void> cacheSenderStoryLocally(
    StoryItem story,
    String sourcePath,
  ) async {
    final saved = await _repository.cacheSenderStoryLocally(story, sourcePath);
    addStoryLocally(saved);
  }

  Future<void> deleteStory(String storyId) async {
    final currentList = state.value ?? [];
    state = AsyncData(currentList.where((s) => s.id != storyId).toList());

    try {
      await _repository.deleteStory(storyId);
    } catch (err) {
      debugPrint('[StoriesNotifier] deleteStory notice: $err');
    }
  }

  Future<void> markAsSeen(String storyId) async {
    if (state.value == null) return;

    state = AsyncData(
      state.value!.map((s) {
        if (s.id == storyId) {
          return s.copyWith(isSeen: true);
        }
        return s;
      }).toList(),
    );

    try {
      await _repository.markAsSeen(storyId);
    } catch (_) {}
  }
}

final storiesProvider = AsyncNotifierProvider<StoriesNotifier, List<StoryItem>>(
  () {
    return StoriesNotifier();
  },
);
