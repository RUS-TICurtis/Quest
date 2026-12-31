import 'dart:convert';

/// Supported push notification token transports in `public.user_push_devices`.
enum PushTokenType {
  fcm('fcm'),
  apns('apns'),
  webpush('webpush');

  final String wireName;
  const PushTokenType(this.wireName);

  static PushTokenType fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'apns':
        return PushTokenType.apns;
      case 'webpush':
        return PushTokenType.webpush;
      case 'fcm':
      default:
        return PushTokenType.fcm;
    }
  }
}

/// Quest-native push notification event types matching `dispatch-push-notification`.
enum PushNotificationType {
  messageNew('MESSAGE_NEW'),
  messageDeleted('MESSAGE_DELETED'),
  readHistory('READ_HISTORY'),
  messageMuted('MESSAGE_MUTED'),
  sessionRevoke('SESSION_REVOKE'),
  phoneCallRequest('PHONE_CALL_REQUEST'),
  phoneCallCancel('PHONE_CALL_CANCEL'),
  phoneCallAnsweredElsewhere('PHONE_CALL_ANSWERED_ELSEWHERE'),
  gameInvite('GAME_INVITE'),
  messageAnnouncement('MESSAGE_ANNOUNCEMENT'),
  unknown('UNKNOWN');

  final String wireName;
  const PushNotificationType(this.wireName);

  bool get isSilentServiceType {
    switch (this) {
      case PushNotificationType.readHistory:
      case PushNotificationType.messageDeleted:
      case PushNotificationType.messageMuted:
      case PushNotificationType.sessionRevoke:
      case PushNotificationType.phoneCallCancel:
      case PushNotificationType.phoneCallAnsweredElsewhere:
        return true;
      case PushNotificationType.messageNew:
      case PushNotificationType.phoneCallRequest:
      case PushNotificationType.gameInvite:
      case PushNotificationType.messageAnnouncement:
      case PushNotificationType.unknown:
        return false;
    }
  }

  static PushNotificationType fromWire(String? raw) {
    final normalized = raw?.trim().toUpperCase();
    for (final value in PushNotificationType.values) {
      if (value.wireName == normalized) {
        return value;
      }
    }
    return PushNotificationType.unknown;
  }
}

/// Typed representation of a Quest push notification payload.
///
/// Supports Quest-native camelCase keys (`roomId`, `userId`, `senderId`, etc.)
/// with snake_case fallbacks (`room_id`, `user_id`, `sender_id`, etc.).
class PushPayload {
  final PushNotificationType type;
  final String rawType;
  final String? userId;
  final String? roomId;
  final String? senderId;
  final String? senderName;
  final String? senderAvatarUrl;
  final String? messageId;
  final String? messagePreview;
  final String? callId;
  final String? callType;
  final String? announcementId;
  final String? title;
  final String? body;
  final String? route;
  final bool silent;
  final Map<String, String> rawData;

  const PushPayload({
    required this.type,
    required this.rawType,
    this.userId,
    this.roomId,
    this.senderId,
    this.senderName,
    this.senderAvatarUrl,
    this.messageId,
    this.messagePreview,
    this.callId,
    this.callType,
    this.announcementId,
    this.title,
    this.body,
    this.route,
    this.silent = false,
    this.rawData = const {},
  });

  bool get isSilent => silent || type.isSilentServiceType;

  static String? _pickString(
    Map<String, String> data,
    String primaryKey, [
    String? fallbackKey,
  ]) {
    final primary = data[primaryKey];
    if (primary != null && primary.trim().isNotEmpty) {
      return primary.trim();
    }
    if (fallbackKey != null) {
      final fallback = data[fallbackKey];
      if (fallback != null && fallback.trim().isNotEmpty) {
        return fallback.trim();
      }
    }
    return null;
  }

  static String? _pickText(
    Map<String, String> data,
    String primaryKey, [
    String? fallbackKey,
    String? defaultFallback,
  ]) {
    final primary = data[primaryKey];
    if (primary != null && primary.isNotEmpty) {
      return primary;
    }
    if (fallbackKey != null) {
      final fallback = data[fallbackKey];
      if (fallback != null && fallback.isNotEmpty) {
        return fallback;
      }
    }
    if (defaultFallback != null && defaultFallback.isNotEmpty) {
      return defaultFallback;
    }
    return null;
  }

  factory PushPayload.fromMap(
    Map<String, dynamic> data, {
    String? fallbackTitle,
    String? fallbackBody,
  }) {
    final normalized = <String, String>{};
    for (final entry in data.entries) {
      final value = entry.value;
      if (value != null) {
        normalized[entry.key] = value.toString();
      }
    }

    final rawType = (_pickString(normalized, 'type') ?? 'UNKNOWN').toUpperCase();
    final type = PushNotificationType.fromWire(rawType);
    final silentFlag = normalized['silent']?.trim().toLowerCase() == 'true';

    return PushPayload(
      type: type,
      rawType: rawType,
      userId: _pickString(normalized, 'userId', 'user_id'),
      roomId: _pickString(normalized, 'roomId', 'room_id'),
      senderId: _pickString(normalized, 'senderId', 'sender_id'),
      senderName: _pickString(normalized, 'senderName', 'sender_name'),
      senderAvatarUrl: _pickString(
        normalized,
        'senderAvatarUrl',
        'caller_avatar_url',
      ),
      messageId: _pickString(normalized, 'messageId', 'message_id'),
      messagePreview: _pickText(
        normalized,
        'messagePreview',
        'message_preview',
      ),
      callId: _pickString(normalized, 'callId', 'call_id'),
      callType: _pickString(normalized, 'callType', 'call_type'),
      announcementId: _pickString(
        normalized,
        'announcementId',
        'announcement_id',
      ),
      title: _pickText(normalized, 'title', null, fallbackTitle),
      body: _pickText(normalized, 'body', null, fallbackBody),
      route: _pickString(normalized, 'route'),
      silent: silentFlag || type.isSilentServiceType,
      rawData: Map<String, String>.unmodifiable(normalized),
    );
  }

  static PushPayload? tryParseJson(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        return PushPayload.fromMap(decoded);
      }
      if (decoded is Map) {
        return PushPayload.fromMap(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Validates that [candidate] is a safe internal GoRouter app path.
  static bool isSafeAppRoute(String? candidate) {
    if (candidate == null) return false;
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) return false;
    if (!trimmed.startsWith('/') || trimmed.startsWith('//')) return false;
    if (trimmed.contains('://') || trimmed.contains('\\')) return false;
    if (trimmed.contains('\n') || trimmed.contains('\r')) return false;
    return true;
  }

  /// Resolves a validated internal route from explicit `route` or payload type.
  String? resolveRoute() {
    if (isSafeAppRoute(route)) {
      return route!.trim();
    }
    switch (type) {
      case PushNotificationType.messageNew:
        if (roomId != null && roomId!.isNotEmpty) {
          return '/connect/$roomId';
        }
        return null;
      case PushNotificationType.phoneCallRequest:
        if (callId != null && callId!.isNotEmpty) {
          return '/call/$callId?action=incoming';
        }
        return null;
      case PushNotificationType.messageAnnouncement:
        return '/notifications';
      case PushNotificationType.gameInvite:
        return '/notifications';
      case PushNotificationType.messageDeleted:
      case PushNotificationType.readHistory:
      case PushNotificationType.messageMuted:
      case PushNotificationType.sessionRevoke:
      case PushNotificationType.phoneCallCancel:
      case PushNotificationType.phoneCallAnsweredElsewhere:
      case PushNotificationType.unknown:
        return null;
    }
  }

  Map<String, String> toDataMap() {
    return <String, String>{
      'type': type == PushNotificationType.unknown ? rawType : type.wireName,
      'userId': ?userId,
      'roomId': ?roomId,
      'senderId': ?senderId,
      'senderName': ?senderName,
      'senderAvatarUrl': ?senderAvatarUrl,
      'messageId': ?messageId,
      'messagePreview': ?messagePreview,
      'callId': ?callId,
      'callType': ?callType,
      'announcementId': ?announcementId,
      'title': ?title,
      'body': ?body,
      'route': ?route,
      'silent': isSilent.toString(),
    };
  }
}

/// Telegram-inspired display text and deduplication key formatting.
class PushTemplateFormatter {
  const PushTemplateFormatter._();

  static ({String title, String body}) format(PushPayload payload) {
    switch (payload.type) {
      case PushNotificationType.messageNew:
        final title = payload.senderName ?? payload.title ?? 'New Message';
        final body =
            payload.messagePreview ?? payload.body ?? 'Sent you a message';
        return (title: title, body: body);

      case PushNotificationType.phoneCallRequest:
        final title = payload.senderName ?? payload.title ?? 'Incoming Call';
        final isVideo = payload.callType?.toLowerCase() == 'video';
        final body = isVideo ? 'Incoming video call' : 'Incoming voice call';
        return (title: title, body: body);

      case PushNotificationType.gameInvite:
        return (
          title: payload.title ?? 'Game invite',
          body: payload.body ?? 'A friend invited you to play',
        );

      case PushNotificationType.messageAnnouncement:
        final title = payload.title ?? 'Quest Announcement';
        final body = payload.body ??
            payload.messagePreview ??
            'New community announcement';
        return (title: title, body: body);

      case PushNotificationType.messageDeleted:
      case PushNotificationType.readHistory:
      case PushNotificationType.messageMuted:
      case PushNotificationType.sessionRevoke:
      case PushNotificationType.phoneCallCancel:
      case PushNotificationType.phoneCallAnsweredElsewhere:
      case PushNotificationType.unknown:
        final title = payload.title ?? 'Quest';
        final body = payload.body ?? payload.messagePreview ?? '';
        return (title: title, body: body);
    }
  }

  static String announcementDedupKey(PushPayload payload) {
    if (payload.announcementId != null && payload.announcementId!.isNotEmpty) {
      return payload.announcementId!;
    }
    return 'hash:${payload.title ?? ''}|${payload.body ?? payload.messagePreview ?? ''}';
  }
}
