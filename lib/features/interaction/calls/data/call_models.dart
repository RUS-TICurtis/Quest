enum CallType { audio, video }

enum CallStatus { ringing, accepted, declined, ended, missed }

enum CallDiscardReason {
  busy,
  missed,
  hangup,
  disconnect;

  String get value => name;

  static CallDiscardReason? fromString(String? raw) {
    switch (raw) {
      case 'busy':
        return CallDiscardReason.busy;
      case 'missed':
        return CallDiscardReason.missed;
      case 'hangup':
        return CallDiscardReason.hangup;
      case 'disconnect':
        return CallDiscardReason.disconnect;
      default:
        return null;
    }
  }
}

abstract final class CallRatingProblemTag {
  static const String echo = 'echo';
  static const String noise = 'noise';
  static const String interruptions = 'interruptions';
  static const String distortedSpeech = 'distorted_speech';
  static const String silentLocal = 'silent_local';
  static const String silentRemote = 'silent_remote';
  static const String dropped = 'dropped';
  static const String distortedVideo = 'distorted_video';
  static const String pixelatedVideo = 'pixelated_video';

  static const List<String> allTags = [
    echo,
    noise,
    interruptions,
    distortedSpeech,
    silentLocal,
    silentRemote,
    dropped,
    distortedVideo,
    pixelatedVideo,
  ];

  static const Map<String, String> labels = {
    echo: 'Echo',
    noise: 'Noise',
    interruptions: 'Interruptions',
    distortedSpeech: 'Distorted speech',
    silentLocal: 'Silent local',
    silentRemote: 'Silent remote',
    dropped: 'Dropped call',
    distortedVideo: 'Distorted video',
    pixelatedVideo: 'Pixelated video',
  };

  static String labelFor(String tag) => labels[tag] ?? tag;

  static String hashtagFor(String tag) => '#$tag';
}

class CallProtocol {
  final int minLayer;
  final int maxLayer;
  final List<String> libraryVersions;
  final bool udpP2p;
  final bool udpReflector;

  const CallProtocol({
    this.minLayer = 65,
    this.maxLayer = 92,
    this.libraryVersions = const ['4.0.0'],
    this.udpP2p = true,
    this.udpReflector = true,
  });

  factory CallProtocol.defaultProtocol() => const CallProtocol();

  factory CallProtocol.defaultQuest() => const CallProtocol();

  factory CallProtocol.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['library_versions'] ?? json['libraryVersions'];
    final versions = rawVersions is List
        ? rawVersions.whereType<String>().toList()
        : const <String>['4.0.0'];
    return CallProtocol(
      minLayer: (json['min_layer'] as num?)?.toInt() ??
          (json['minLayer'] as num?)?.toInt() ??
          65,
      maxLayer: (json['max_layer'] as num?)?.toInt() ??
          (json['maxLayer'] as num?)?.toInt() ??
          92,
      libraryVersions: versions.isEmpty ? const ['4.0.0'] : versions,
      udpP2p: (json['udp_p2p'] as bool?) ?? (json['udpP2p'] as bool?) ?? true,
      udpReflector: (json['udp_reflector'] as bool?) ??
          (json['udpReflector'] as bool?) ??
          true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'min_layer': minLayer,
      'max_layer': maxLayer,
      'library_versions': libraryVersions,
      'udp_p2p': udpP2p,
      'udp_reflector': udpReflector,
    };
  }
}

class CallSignal {
  final String id;
  final String callId;
  final String senderId;
  final String payload;
  final DateTime createdAt;

  const CallSignal({
    required this.id,
    required this.callId,
    required this.senderId,
    required this.payload,
    required this.createdAt,
  });

  factory CallSignal.fromJson(Map<String, dynamic> json) {
    return CallSignal(
      id: json['id'] as String,
      callId: json['call_id'] as String,
      senderId: json['sender_id'] as String,
      payload: json['payload'] as String,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'call_id': callId,
      'sender_id': senderId,
      'payload': payload,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}

class CallRating {
  final String? id;
  final String callId;
  final String raterId;
  final int rating;
  final List<String> problemTags;
  final String? comment;
  final bool userInitiative;
  final DateTime? createdAt;

  const CallRating({
    this.id,
    required this.callId,
    required this.raterId,
    required this.rating,
    this.problemTags = const [],
    this.comment,
    this.userInitiative = false,
    this.createdAt,
  });

  factory CallRating.fromJson(Map<String, dynamic> json) {
    final rawTags = json['problem_tags'];
    final tags = rawTags is List
        ? rawTags.whereType<String>().toList()
        : const <String>[];
    return CallRating(
      id: json['id'] as String?,
      callId: json['call_id'] as String,
      raterId: json['rater_id'] as String,
      rating: (json['rating'] as num).toInt(),
      problemTags: tags,
      comment: json['comment'] as String?,
      userInitiative: (json['user_initiative'] as bool?) ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': ?id,
      'call_id': callId,
      'rater_id': raterId,
      'rating': rating,
      'problem_tags': problemTags,
      'comment': ?comment,
      'user_initiative': userInitiative,
      if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    };
  }
}

class CallSession {
  final String id;
  final String channelId;
  final String? roomId;
  final String callerId;
  final String calleeId;
  final CallType callType;
  final CallStatus status;
  final DateTime createdAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final DateTime? receivedAt;
  final CallDiscardReason? discardReason;
  final int durationSeconds;
  final bool needRating;
  final bool needDebug;
  final String? gAHash;
  final String? gA;
  final String? gB;
  final String? keyFingerprint;
  final CallProtocol? protocol;

  const CallSession({
    required this.id,
    required this.channelId,
    this.roomId,
    required this.callerId,
    required this.calleeId,
    required this.callType,
    required this.status,
    required this.createdAt,
    this.answeredAt,
    this.endedAt,
    this.receivedAt,
    this.discardReason,
    this.durationSeconds = 0,
    this.needRating = false,
    this.needDebug = false,
    this.gAHash,
    this.gA,
    this.gB,
    this.keyFingerprint,
    this.protocol,
  });

  factory CallSession.fromJson(Map<String, dynamic> json) {
    final rawProtocol = json['protocol'];
    CallProtocol? parsedProtocol;
    if (rawProtocol is Map<String, dynamic>) {
      parsedProtocol = CallProtocol.fromJson(rawProtocol);
    } else if (rawProtocol is Map) {
      parsedProtocol = CallProtocol.fromJson(
        Map<String, dynamic>.from(rawProtocol),
      );
    }

    return CallSession(
      id: json['id'] as String,
      channelId: json['channel_id'] as String,
      roomId: json['room_id'] as String?,
      callerId: json['caller_id'] as String,
      calleeId: json['callee_id'] as String,
      callType: (json['call_type'] as String?) == 'video'
          ? CallType.video
          : CallType.audio,
      status: _parseStatus(json['status'] as String?),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      answeredAt: json['answered_at'] != null
          ? DateTime.tryParse(json['answered_at'] as String)
          : null,
      endedAt: json['ended_at'] != null
          ? DateTime.tryParse(json['ended_at'] as String)
          : null,
      receivedAt: json['received_at'] != null
          ? DateTime.tryParse(json['received_at'] as String)
          : null,
      discardReason:
          CallDiscardReason.fromString(json['discard_reason'] as String?),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      needRating: (json['need_rating'] as bool?) ?? false,
      needDebug: (json['need_debug'] as bool?) ?? false,
      gAHash: json['g_a_hash'] as String?,
      gA: json['g_a'] as String?,
      gB: json['g_b'] as String?,
      keyFingerprint: json['key_fingerprint'] as String?,
      protocol: parsedProtocol,
    );
  }

  static CallStatus _parseStatus(String? raw) {
    switch (raw) {
      case 'accepted':
        return CallStatus.accepted;
      case 'declined':
        return CallStatus.declined;
      case 'ended':
        return CallStatus.ended;
      case 'missed':
        return CallStatus.missed;
      case 'ringing':
      default:
        return CallStatus.ringing;
    }
  }

  bool get isRingingAcknowledged => receivedAt != null;

  bool get isTerminal =>
      status == CallStatus.declined ||
      status == CallStatus.ended ||
      status == CallStatus.missed;

  CallSession copyWith({
    String? id,
    String? channelId,
    String? roomId,
    String? callerId,
    String? calleeId,
    CallType? callType,
    CallStatus? status,
    DateTime? createdAt,
    DateTime? answeredAt,
    DateTime? endedAt,
    DateTime? receivedAt,
    CallDiscardReason? discardReason,
    int? durationSeconds,
    bool? needRating,
    bool? needDebug,
    String? gAHash,
    String? gA,
    String? gB,
    String? keyFingerprint,
    CallProtocol? protocol,
  }) {
    return CallSession(
      id: id ?? this.id,
      channelId: channelId ?? this.channelId,
      roomId: roomId ?? this.roomId,
      callerId: callerId ?? this.callerId,
      calleeId: calleeId ?? this.calleeId,
      callType: callType ?? this.callType,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      answeredAt: answeredAt ?? this.answeredAt,
      endedAt: endedAt ?? this.endedAt,
      receivedAt: receivedAt ?? this.receivedAt,
      discardReason: discardReason ?? this.discardReason,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      needRating: needRating ?? this.needRating,
      needDebug: needDebug ?? this.needDebug,
      gAHash: gAHash ?? this.gAHash,
      gA: gA ?? this.gA,
      gB: gB ?? this.gB,
      keyFingerprint: keyFingerprint ?? this.keyFingerprint,
      protocol: protocol ?? this.protocol,
    );
  }
}

class RtcCallCredentials {
  final String token;
  final String channelId;
  final String url;
  final String fallbackUrl;

  const RtcCallCredentials({
    required this.token,
    required this.channelId,
    required this.url,
    this.fallbackUrl = '',
  });
}

class CallPeerInfo {
  final String id;
  final String displayName;
  final String? avatarUrl;

  const CallPeerInfo({
    required this.id,
    required this.displayName,
    this.avatarUrl,
  });
}
