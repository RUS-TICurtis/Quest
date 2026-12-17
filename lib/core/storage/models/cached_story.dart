import 'package:quest/core/media/overlays/media_overlay_item.dart';

/// Story 24-hour TTL cache model (persisted in Drift `stories`).
/// Local sender/viewed media lives under `Quest/Media/.Stories/`.
class CachedStory {
  String storyId;
  String authorName;
  String? communityName;
  String? caption;
  String? authorAvatar;
  String? mediaUrl;
  String? muxPlaybackId;
  String? userId;
  bool isSeen;
  DateTime createdAt;
  DateTime expiresAt;
  DateTime cachedAt;
  String? localMediaPath;
  String overlayItemsJson;

  CachedStory({
    required this.storyId,
    required this.authorName,
    this.communityName,
    this.caption,
    this.authorAvatar,
    this.mediaUrl,
    this.muxPlaybackId,
    this.userId,
    this.isSeen = false,
    required this.createdAt,
    required this.expiresAt,
    required this.cachedAt,
    this.localMediaPath,
    this.overlayItemsJson = '[]',
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  factory CachedStory.fromSupabaseJson(Map<String, dynamic> json) {
    final created = json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
        : json['created_at'] != null
            ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
            : DateTime.now();

    return CachedStory(
      storyId: (json['id'] as String? ?? ''),
      authorName: (json['authorName'] as String? ?? 'Unknown'),
      communityName: json['communityName'] as String?,
      caption: json['caption'] as String?,
      authorAvatar: json['authorAvatar'] as String?,
      mediaUrl: json['media_url'] as String?,
      muxPlaybackId: json['mux_playback_id'] as String?,
      userId: json['user_id'] as String?,
      isSeen: (json['isSeen'] as bool?) ?? false,
      createdAt: created,
      expiresAt: created.add(const Duration(hours: 24)),
      cachedAt: DateTime.now(),
      overlayItemsJson: MediaOverlayItem.listToJsonString(
        MediaOverlayItem.listFromJson(
          json['overlay_items'] ?? json['overlayItems'],
        ),
      ),
    );
  }
}
