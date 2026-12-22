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
  final String? microThumbnail;
  final List<double>? waveform;
  final double? latitude;
  final double? longitude;
  final String? locationLabel;
  final String? sharedProfileId;
  final String? sharedProfileName;
  final String? sharedProfileAvatar;
  final String? gameInviteId;

  const ChatMessageMetadata({
    this.isHd = false,
    this.isSpoiler = false,
    this.isViewOnce = false,
    this.isViewedOnce = false,
    this.isRoundVideo = false,
    this.isSilent = false,
    this.isVoicePlayed = false,
    this.microThumbnail,
    this.waveform,
    this.latitude,
    this.longitude,
    this.locationLabel,
    this.sharedProfileId,
    this.sharedProfileName,
    this.sharedProfileAvatar,
    this.gameInviteId,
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
      (microThumbnail == null || microThumbnail!.isEmpty) &&
      (waveform == null || waveform!.isEmpty) &&
      latitude == null &&
      longitude == null &&
      (sharedProfileId == null || sharedProfileId!.isEmpty) &&
      (gameInviteId == null || gameInviteId!.isEmpty);

  ChatMessageMetadata copyWith({
    bool? isHd,
    bool? isSpoiler,
    bool? isViewOnce,
    bool? isViewedOnce,
    bool? isRoundVideo,
    bool? isSilent,
    bool? isVoicePlayed,
    String? microThumbnail,
    List<double>? waveform,
    double? latitude,
    double? longitude,
    String? locationLabel,
    String? sharedProfileId,
    String? sharedProfileName,
    String? sharedProfileAvatar,
    String? gameInviteId,
  }) {
    return ChatMessageMetadata(
      isHd: isHd ?? this.isHd,
      isSpoiler: isSpoiler ?? this.isSpoiler,
      isViewOnce: isViewOnce ?? this.isViewOnce,
      isViewedOnce: isViewedOnce ?? this.isViewedOnce,
      isRoundVideo: isRoundVideo ?? this.isRoundVideo,
      isSilent: isSilent ?? this.isSilent,
      isVoicePlayed: isVoicePlayed ?? this.isVoicePlayed,
      microThumbnail: microThumbnail ?? this.microThumbnail,
      waveform: waveform ?? this.waveform,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      locationLabel: locationLabel ?? this.locationLabel,
      sharedProfileId: sharedProfileId ?? this.sharedProfileId,
      sharedProfileName: sharedProfileName ?? this.sharedProfileName,
      sharedProfileAvatar: sharedProfileAvatar ?? this.sharedProfileAvatar,
      gameInviteId: gameInviteId ?? this.gameInviteId,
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
      microThumbnail: map['micro_thumb'] as String?,
      waveform: parsedWave,
      latitude: (map['lat'] as num?)?.toDouble(),
      longitude: (map['lng'] as num?)?.toDouble(),
      locationLabel: map['location_label'] as String?,
      sharedProfileId: map['shared_profile_id'] as String?,
      sharedProfileName: map['shared_profile_name'] as String?,
      sharedProfileAvatar: map['shared_profile_avatar'] as String?,
      gameInviteId: map['game_invite_id'] as String?,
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
