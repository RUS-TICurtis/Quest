import 'package:quest/core/media/overlays/media_overlay_item.dart';

/// Lightweight Mux & feed video metadata model (persisted in Drift `feed_videos`).
/// Never stores raw video binaries — streaming uses Mux HLS via `FeedVideoPool`.
class CachedFeedVideo {
  String videoId;
  String videoUrl;
  String? muxPlaybackId;
  String? thumbnailUrl;
  String? localThumbnailPath;
  String? title;
  String? description;
  int viewCount;
  int likeCount;
  int commentCount;
  int shareCount;
  String? creatorUsername;
  String? creatorAvatarUrl;
  String? creatorId;
  double engagementScore;
  int durationSeconds;
  double? aspectRatio;
  int watchProgressMs;
  DateTime cachedAt;
  bool hasSeen;
  String overlayItemsJson;

  CachedFeedVideo({
    required this.videoId,
    required this.videoUrl,
    this.muxPlaybackId,
    this.thumbnailUrl,
    this.localThumbnailPath,
    this.title,
    this.description,
    this.viewCount = 0,
    this.likeCount = 0,
    this.commentCount = 0,
    this.shareCount = 0,
    this.creatorUsername,
    this.creatorAvatarUrl,
    this.creatorId,
    this.engagementScore = 0.0,
    this.durationSeconds = 0,
    this.aspectRatio,
    this.watchProgressMs = 0,
    required this.cachedAt,
    this.hasSeen = false,
    this.overlayItemsJson = '[]',
  });

  factory CachedFeedVideo.fromJson(Map<String, dynamic> v) {
    final profile = v['profiles'] as Map<String, dynamic>? ?? {};
    return CachedFeedVideo(
      videoId: (v['id'] as String? ?? ''),
      videoUrl: (v['video_url'] as String? ?? ''),
      muxPlaybackId: v['mux_playback_id'] as String?,
      thumbnailUrl: v['thumbnail_url'] as String?,
      title: v['title'] as String?,
      description: v['description'] as String?,
      viewCount: (v['view_count'] as int?) ?? 0,
      likeCount: (v['like_count'] as int?) ?? 0,
      commentCount: (v['comment_count'] as int?) ?? 0,
      shareCount: (v['share_count'] as int?) ?? 0,
      creatorId: (v['creator_id'] as String?) ?? (v['user_id'] as String?),
      creatorUsername: (v['creator_username'] as String?) ??
          (profile['username'] as String?),
      creatorAvatarUrl: (v['creator_avatar_url'] as String?) ??
          (profile['avatar_url'] as String?),
      engagementScore: ((v['engagement_score'] ?? 0) as num).toDouble(),
      durationSeconds: (v['duration_seconds'] as int?) ?? 0,
      aspectRatio: (v['aspect_ratio'] as num?)?.toDouble(),
      cachedAt: DateTime.now(),
      overlayItemsJson: MediaOverlayItem.listToJsonString(
        MediaOverlayItem.listFromJson(v['overlay_items']),
      ),
    );
  }
}
