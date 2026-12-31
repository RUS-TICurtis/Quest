import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Strongly-typed wrapper around `chat_messages.metadata` JSONB / Drift
/// `LocalChatMessage.metadataJson` for WhatsApp × Telegram hybrid modifiers.
@immutable
class ChatMessageMetadata {
  final bool isHd;
  final bool isSpoiler;
  final bool isViewOnce;
  final bool isViewedOnce;
  final bool isRoundVideo;
  final bool isSilent;
  final bool isVoicePlayed;
  final bool isEdited;
  final String? microThumbnail;
  final List<double>? waveform;
  final double? latitude;
  final double? longitude;
  final String? locationLabel;
  final String? sharedProfileId;
  final String? sharedProfileName;
  final String? sharedProfileAvatar;
  final String? gameInviteId;
  final String? gameSessionId;
  // Self-contained quoted reference (status reply or feed share)
  final String? quotedType; // 'status' | 'feed'
  final String? quotedItemId;
  final String? quotedAuthorName;
  final String? quotedMediaType; // 'image' | 'video' | 'text' | 'voice'
  final int? quotedDurationSeconds;
  final String? quotedText;
  final String? quotedBgColorHex;
  final String? quotedExpiresAt;
  // Inline call event bubble metadata
  final String? callId;
  final String? callType;
  final String? callStatus;
  final int? callDurationSeconds;

  const ChatMessageMetadata({
    this.isHd = false,
    this.isSpoiler = false,
    this.isViewOnce = false,
    this.isViewedOnce = false,
    this.isRoundVideo = false,
    this.isSilent = false,
    this.isVoicePlayed = false,
    this.isEdited = false,
    this.microThumbnail,
    this.waveform,
    this.latitude,
    this.longitude,
    this.locationLabel,
    this.sharedProfileId,
    this.sharedProfileName,
    this.sharedProfileAvatar,
    this.gameInviteId,
    this.gameSessionId,
    this.quotedType,
    this.quotedItemId,
    this.quotedAuthorName,
    this.quotedMediaType,
    this.quotedDurationSeconds,
    this.quotedText,
    this.quotedBgColorHex,
    this.quotedExpiresAt,
    this.callId,
    this.callType,
    this.callStatus,
    this.callDurationSeconds,
  });

  static const ChatMessageMetadata empty = ChatMessageMetadata();

  bool get isEmpty =>
      !isHd &&
      !isSpoiler &&
      !isViewOnce &&
      !isViewedOnce &&
      !isRoundVideo &&
      !isSilent &&
      !isVoicePlayed &&
      !isEdited &&
      (microThumbnail == null || microThumbnail!.isEmpty) &&
      (waveform == null || waveform!.isEmpty) &&
      latitude == null &&
      longitude == null &&
      (sharedProfileId == null || sharedProfileId!.isEmpty) &&
      (gameInviteId == null || gameInviteId!.isEmpty) &&
      (gameSessionId == null || gameSessionId!.isEmpty) &&
      (quotedType == null || quotedType!.isEmpty) &&
      (callId == null || callId!.isEmpty);

  bool get isStatusReply => quotedType == 'status';
  bool get isFeedShare => quotedType == 'feed';
  bool get hasQuotedReference => isStatusReply || isFeedShare;

  bool get isQuotedStatusExpired {
    if (!isStatusReply || quotedExpiresAt == null || quotedExpiresAt!.isEmpty) {
      return false;
    }
    final expires = DateTime.tryParse(quotedExpiresAt!);
    if (expires == null) return false;
    return DateTime.now().isAfter(expires);
  }

  ChatMessageMetadata copyWith({
    bool? isHd,
    bool? isSpoiler,
    bool? isViewOnce,
    bool? isViewedOnce,
    bool? isRoundVideo,
    bool? isSilent,
    bool? isVoicePlayed,
    bool? isEdited,
    String? microThumbnail,
    List<double>? waveform,
    double? latitude,
    double? longitude,
    String? locationLabel,
    String? sharedProfileId,
    String? sharedProfileName,
    String? sharedProfileAvatar,
    String? gameInviteId,
    String? gameSessionId,
    String? quotedType,
    String? quotedItemId,
    String? quotedAuthorName,
    String? quotedMediaType,
    int? quotedDurationSeconds,
    String? quotedText,
    String? quotedBgColorHex,
    String? quotedExpiresAt,
  }) {
    return ChatMessageMetadata(
      isHd: isHd ?? this.isHd,
      isSpoiler: isSpoiler ?? this.isSpoiler,
      isViewOnce: isViewOnce ?? this.isViewOnce,
      isViewedOnce: isViewedOnce ?? this.isViewedOnce,
      isRoundVideo: isRoundVideo ?? this.isRoundVideo,
      isSilent: isSilent ?? this.isSilent,
      isVoicePlayed: isVoicePlayed ?? this.isVoicePlayed,
      isEdited: isEdited ?? this.isEdited,
      microThumbnail: microThumbnail ?? this.microThumbnail,
      waveform: waveform ?? this.waveform,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      locationLabel: locationLabel ?? this.locationLabel,
      sharedProfileId: sharedProfileId ?? this.sharedProfileId,
      sharedProfileName: sharedProfileName ?? this.sharedProfileName,
      sharedProfileAvatar: sharedProfileAvatar ?? this.sharedProfileAvatar,
      gameInviteId: gameInviteId ?? this.gameInviteId,
      gameSessionId: gameSessionId ?? this.gameSessionId,
      quotedType: quotedType ?? this.quotedType,
      quotedItemId: quotedItemId ?? this.quotedItemId,
      quotedAuthorName: quotedAuthorName ?? this.quotedAuthorName,
      quotedMediaType: quotedMediaType ?? this.quotedMediaType,
      quotedDurationSeconds:
          quotedDurationSeconds ?? this.quotedDurationSeconds,
      quotedText: quotedText ?? this.quotedText,
      quotedBgColorHex: quotedBgColorHex ?? this.quotedBgColorHex,
      quotedExpiresAt: quotedExpiresAt ?? this.quotedExpiresAt,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (isHd) map['is_hd'] = true;
    if (isSpoiler) map['is_spoiler'] = true;
    if (isViewOnce) map['is_view_once'] = true;
    if (isViewedOnce) map['is_viewed_once'] = true;
    if (isRoundVideo) map['is_round_video'] = true;
    if (isSilent) map['is_silent'] = true;
    if (isVoicePlayed) map['voice_played'] = true;
    if (isEdited) map['is_edited'] = true;
    if (microThumbnail != null && microThumbnail!.isNotEmpty) {
      map['micro_thumb'] = microThumbnail;
    }
    if (waveform != null && waveform!.isNotEmpty) {
      map['waveform'] =
          waveform!.map((v) => (v.clamp(0.0, 1.0) * 100).round()).toList();
    }
    if (latitude != null) map['lat'] = latitude;
    if (longitude != null) map['lng'] = longitude;
    if (locationLabel != null && locationLabel!.isNotEmpty) {
      map['location_label'] = locationLabel;
    }
    if (sharedProfileId != null && sharedProfileId!.isNotEmpty) {
      map['shared_profile_id'] = sharedProfileId;
    }
    if (sharedProfileName != null && sharedProfileName!.isNotEmpty) {
      map['shared_profile_name'] = sharedProfileName;
    }
    if (sharedProfileAvatar != null && sharedProfileAvatar!.isNotEmpty) {
      map['shared_profile_avatar'] = sharedProfileAvatar;
    }
    if (gameInviteId != null && gameInviteId!.isNotEmpty) {
      map['game_invite_id'] = gameInviteId;
    }
    if (gameSessionId != null && gameSessionId!.isNotEmpty) {
      map['game_session_id'] = gameSessionId;
    }
    if (quotedType != null && quotedType!.isNotEmpty) {
      map['quoted_type'] = quotedType;
    }
    if (quotedItemId != null && quotedItemId!.isNotEmpty) {
      map['quoted_item_id'] = quotedItemId;
    }
    if (quotedAuthorName != null && quotedAuthorName!.isNotEmpty) {
      map['quoted_author_name'] = quotedAuthorName;
    }
    if (quotedMediaType != null && quotedMediaType!.isNotEmpty) {
      map['quoted_media_type'] = quotedMediaType;
    }
    if (quotedDurationSeconds != null) {
      map['quoted_duration_seconds'] = quotedDurationSeconds;
    }
    if (quotedText != null && quotedText!.isNotEmpty) {
      map['quoted_text'] = quotedText;
    }
    if (quotedBgColorHex != null && quotedBgColorHex!.isNotEmpty) {
      map['quoted_bg_color'] = quotedBgColorHex;
    }
    if (quotedExpiresAt != null && quotedExpiresAt!.isNotEmpty) {
      map['quoted_expires_at'] = quotedExpiresAt;
    }
    if (callId != null && callId!.isNotEmpty) {
      map['call_id'] = callId;
    }
    if (callType != null && callType!.isNotEmpty) {
      map['call_type'] = callType;
    }
    if (callStatus != null && callStatus!.isNotEmpty) {
      map['status'] = callStatus;
    }
    if (callDurationSeconds != null) {
      map['duration_seconds'] = callDurationSeconds;
    }
    return map;
  }

  String? toJsonString() {
    final map = toJson();
    if (map.isEmpty) return null;
    return jsonEncode(map);
  }

  factory ChatMessageMetadata.fromMap(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return empty;
    List<double>? parsedWave;
    final rawWave = map['waveform'];
    if (rawWave is List) {
      parsedWave = rawWave
          .whereType<num>()
          .map((n) => n > 1.0 ? (n.toDouble() / 100.0).clamp(0.05, 1.0) : n.toDouble().clamp(0.05, 1.0))
          .toList();
    }

    return ChatMessageMetadata(
      isHd: map['is_hd'] == true,
      isSpoiler: map['is_spoiler'] == true,
      isViewOnce: map['is_view_once'] == true,
      isViewedOnce: map['is_viewed_once'] == true,
      isRoundVideo: map['is_round_video'] == true,
      isSilent: map['is_silent'] == true,
      isVoicePlayed: map['voice_played'] == true,
      isEdited: map['is_edited'] == true,
      microThumbnail: map['micro_thumb'] as String?,
      waveform: parsedWave,
      latitude: (map['lat'] as num?)?.toDouble(),
      longitude: (map['lng'] as num?)?.toDouble(),
      locationLabel: map['location_label'] as String?,
      sharedProfileId: map['shared_profile_id'] as String?,
      sharedProfileName: map['shared_profile_name'] as String?,
      sharedProfileAvatar: map['shared_profile_avatar'] as String?,
      gameInviteId: map['game_invite_id'] as String?,
      gameSessionId: map['game_session_id'] as String?,
      quotedType: map['quoted_type'] as String?,
      quotedItemId: map['quoted_item_id'] as String?,
      quotedAuthorName: map['quoted_author_name'] as String?,
      quotedMediaType: map['quoted_media_type'] as String?,
      quotedDurationSeconds: (map['quoted_duration_seconds'] as num?)?.toInt(),
      quotedText: map['quoted_text'] as String?,
      quotedBgColorHex: map['quoted_bg_color'] as String?,
      quotedExpiresAt: map['quoted_expires_at'] as String?,
      callId: map['call_id'] as String?,
      callType: map['call_type'] as String?,
      callStatus: (map['status'] ?? map['call_status']) as String?,
      callDurationSeconds:
          ((map['duration_seconds'] ?? map['call_duration_seconds']) as num?)
              ?.toInt(),
    );
  }

  static ChatMessageMetadata fromDynamic(dynamic raw) {
    if (raw == null) return empty;
    if (raw is ChatMessageMetadata) return raw;
    if (raw is Map) {
      return ChatMessageMetadata.fromMap(Map<String, dynamic>.from(raw));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return ChatMessageMetadata.fromMap(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {}
    }
    return empty;
  }
}
