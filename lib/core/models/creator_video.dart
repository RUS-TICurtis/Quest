import 'package:quest/core/media/overlays/media_overlay_item.dart';

class CreatorVideo {
  final String id;
  final String creatorId;
  final String videoUrl;
  final String thumbnailUrl;
  final String title;
  final String description;
  final int viewCount;
  final int likeCount;
  final int commentCount;
  final int shareCount;
  final DateTime createdAt;
  final double engagementScore;
  final bool isLiked;

  // Video metadata
  final int durationSeconds;
  final String? muxPlaybackId;
  final String? muxStatus;

  // Creator Info
  final String? creatorUsername;
  final String? creatorAvatarUrl;
  final String visibility;
  final List<MediaOverlayItem> overlayItems;

  CreatorVideo({
    required this.id,
    required this.creatorId,
    required this.videoUrl,
    required this.thumbnailUrl,
    required this.title,
    required this.description,
    required this.viewCount,
    required this.likeCount,
    required this.commentCount,
    required this.shareCount,
    required this.createdAt,
    required this.engagementScore,
    this.isLiked = false,
    required this.durationSeconds,
    this.muxPlaybackId,
    this.muxStatus,
    this.creatorUsername,
    this.creatorAvatarUrl,
    this.visibility = 'public',
    this.overlayItems = const [],
  });

  String get effectiveThumbnailUrl {
    if (thumbnailUrl.isNotEmpty &&
        !thumbnailUrl.toLowerCase().endsWith('.mp4') &&
        !thumbnailUrl.toLowerCase().endsWith('.mov') &&
        !thumbnailUrl.toLowerCase().endsWith('.webm')) {
      return thumbnailUrl;
    }
    if (muxPlaybackId != null && muxPlaybackId!.isNotEmpty) {
      return 'https://image.mux.com/$muxPlaybackId/thumbnail.jpg';
    }
    return thumbnailUrl;
  }

  factory CreatorVideo.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return CreatorVideo(
      id: json['id'] as String? ?? '',
      creatorId: (json['creator_id'] ?? json['user_id']) as String? ?? '',
      videoUrl: json['video_url'] as String? ?? '',
      thumbnailUrl: json['thumbnail_url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      viewCount: (json['view_count'] as num?)?.toInt() ?? 0,
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      shareCount: (json['share_count'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      engagementScore: (json['engagement_score'] as num?)?.toDouble() ?? 0.0,
      isLiked: json['is_liked'] as bool? ?? false,
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      muxPlaybackId: json['mux_playback_id'] as String?,
      muxStatus: json['mux_status'] as String?,
      creatorUsername: json['creator_username'] as String? ??
          profile?['username'] as String?,
      creatorAvatarUrl: json['creator_avatar_url'] as String? ??
          profile?['avatar_url'] as String?,
      visibility: json['visibility'] as String? ?? 'public',
      overlayItems: MediaOverlayItem.listFromJson(json['overlay_items']),
    );
  }

  CreatorVideo copyWith({
    String? id,
    String? creatorId,
    String? videoUrl,
    String? thumbnailUrl,
    String? title,
    String? description,
    int? viewCount,
    int? likeCount,
    int? commentCount,
    int? shareCount,
    DateTime? createdAt,
    double? engagementScore,
    bool? isLiked,
    int? durationSeconds,
    String? muxPlaybackId,
    String? muxStatus,
    String? creatorUsername,
    String? creatorAvatarUrl,
    String? visibility,
    List<MediaOverlayItem>? overlayItems,
  }) {
    return CreatorVideo(
      id: id ?? this.id,
      creatorId: creatorId ?? this.creatorId,
      videoUrl: videoUrl ?? this.videoUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      title: title ?? this.title,
      description: description ?? this.description,
      viewCount: viewCount ?? this.viewCount,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      shareCount: shareCount ?? this.shareCount,
      createdAt: createdAt ?? this.createdAt,
      engagementScore: engagementScore ?? this.engagementScore,
      isLiked: isLiked ?? this.isLiked,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      muxPlaybackId: muxPlaybackId ?? this.muxPlaybackId,
      muxStatus: muxStatus ?? this.muxStatus,
      creatorUsername: creatorUsername ?? this.creatorUsername,
      creatorAvatarUrl: creatorAvatarUrl ?? this.creatorAvatarUrl,
      visibility: visibility ?? this.visibility,
      overlayItems: overlayItems ?? this.overlayItems,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CreatorVideo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
