/// Supported room kinds stored in `public.stage_rooms.kind`.
enum StageRoomKind {
  stage('stage'),
  groupCall('group_call'),
  communityVoice('community_voice');

  final String dbValue;
  const StageRoomKind(this.dbValue);

  static StageRoomKind fromDb(String? raw) {
    return switch (raw) {
      'group_call' => StageRoomKind.groupCall,
      'community_voice' => StageRoomKind.communityVoice,
      _ => StageRoomKind.stage,
    };
  }
}

/// Authoritative participant role stored in `public.stage_participants.role`.
enum StageRole {
  host('host'),
  coHost('co_host'),
  speaker('speaker'),
  listener('listener');

  final String dbValue;
  const StageRole(this.dbValue);

  bool get canSpeak =>
      this == StageRole.host ||
      this == StageRole.coHost ||
      this == StageRole.speaker;

  bool get canModerate => this == StageRole.host || this == StageRole.coHost;

  static StageRole fromDb(String? raw) {
    return switch (raw) {
      'host' => StageRole.host,
      'co_host' => StageRole.coHost,
      'speaker' => StageRole.speaker,
      _ => StageRole.listener,
    };
  }
}

class StageSpeaker {
  final String id;
  final String name;
  final String role;
  final StageRole stageRole;
  final String avatar;
  final bool isMuted;
  final bool isMutedByMod;
  final bool isSpeaking;
  final String archetype;

  const StageSpeaker({
    required this.id,
    required this.name,
    required this.role,
    this.stageRole = StageRole.speaker,
    required this.avatar,
    this.isMuted = false,
    this.isMutedByMod = false,
    this.isSpeaking = false,
    this.archetype = 'Builder',
  });

  StageSpeaker copyWith({
    String? id,
    String? name,
    String? role,
    StageRole? stageRole,
    String? avatar,
    bool? isMuted,
    bool? isMutedByMod,
    bool? isSpeaking,
    String? archetype,
  }) {
    return StageSpeaker(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      stageRole: stageRole ?? this.stageRole,
      avatar: avatar ?? this.avatar,
      isMuted: isMuted ?? this.isMuted,
      isMutedByMod: isMutedByMod ?? this.isMutedByMod,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      archetype: archetype ?? this.archetype,
    );
  }

  factory StageSpeaker.fromJson(Map<String, dynamic> json) {
    final roleStr = json['role'] as String? ?? 'Speaker';
    return StageSpeaker(
      id: json['id'] as String,
      name: json['name'] as String,
      role: roleStr,
      stageRole: StageRole.fromDb(json['stageRole'] as String?),
      avatar: json['avatar'] as String? ?? '',
      isMuted: json['isMuted'] as bool? ?? false,
      isMutedByMod: json['isMutedByMod'] as bool? ?? false,
      isSpeaking: json['isSpeaking'] as bool? ?? false,
      archetype: json['archetype'] as String? ?? 'Builder',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'stageRole': stageRole.dbValue,
        'avatar': avatar,
        'isMuted': isMuted,
        'isMutedByMod': isMutedByMod,
        'isSpeaking': isSpeaking,
        'archetype': archetype,
      };
}

class StageParticipant {
  final String id;
  final String name;
  final String avatar;
  final bool hasHandRaised;

  const StageParticipant({
    required this.id,
    required this.name,
    required this.avatar,
    this.hasHandRaised = false,
  });

  StageParticipant copyWith({
    String? id,
    String? name,
    String? avatar,
    bool? hasHandRaised,
  }) {
    return StageParticipant(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      hasHandRaised: hasHandRaised ?? this.hasHandRaised,
    );
  }

  factory StageParticipant.fromJson(Map<String, dynamic> json) {
    return StageParticipant(
      id: json['id'] as String,
      name: json['name'] as String,
      avatar: json['avatar'] as String? ?? '',
      hasHandRaised: json['hasHandRaised'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatar': avatar,
        'hasHandRaised': hasHandRaised,
      };
}

class StageReaction {
  final String id;
  final String emoji;
  final double xOffset;

  const StageReaction({
    required this.id,
    required this.emoji,
    required this.xOffset,
  });

  factory StageReaction.fromJson(Map<String, dynamic> json) {
    return StageReaction(
      id: json['id'] as String,
      emoji: json['emoji'] as String,
      xOffset: (json['xOffset'] as num?)?.toDouble() ?? 0.5,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'xOffset': xOffset,
      };
}

class StageState {
  final String stageId;
  final String title;
  final String topic;
  final String communityName;
  final String? communityId;
  final String? chatRoomId;
  final String hostId;
  final StageRoomKind kind;
  final bool isActive;
  final bool isMicMuted;
  final bool isMutedByMod;
  final bool isHandRaised;
  final bool isMinimized;
  final bool isHostReconnecting;
  final bool isKicked;
  final StageRole localRole;
  final int maxSpeakers;
  final List<StageSpeaker> speakers;
  final List<StageParticipant> audience;
  final List<StageReaction> activeReactions;
  final String? errorMessage;

  const StageState({
    required this.stageId,
    required this.title,
    required this.topic,
    required this.communityName,
    this.communityId,
    this.chatRoomId,
    this.hostId = '',
    this.kind = StageRoomKind.stage,
    this.isActive = true,
    this.isMicMuted = true,
    this.isMutedByMod = false,
    this.isHandRaised = false,
    this.isMinimized = false,
    this.isHostReconnecting = false,
    this.isKicked = false,
    this.localRole = StageRole.listener,
    this.maxSpeakers = 12,
    required this.speakers,
    required this.audience,
    this.activeReactions = const [],
    this.errorMessage,
  });

  int get participantCount => speakers.length + audience.length;

  List<StageParticipant> get raisedHands =>
      audience.where((p) => p.hasHandRaised).toList(growable: false);

  bool get canLocalSpeak =>
      localRole.canSpeak ||
      kind == StageRoomKind.groupCall ||
      kind == StageRoomKind.communityVoice;

  bool get canLocalModerate => localRole.canModerate;

  bool get hasActiveSpeaker => speakers.any((s) => s.isSpeaking);

  StageState copyWith({
    String? stageId,
    String? title,
    String? topic,
    String? communityName,
    String? communityId,
    String? chatRoomId,
    String? hostId,
    StageRoomKind? kind,
    bool? isActive,
    bool? isMicMuted,
    bool? isMutedByMod,
    bool? isHandRaised,
    bool? isMinimized,
    bool? isHostReconnecting,
    bool? isKicked,
    StageRole? localRole,
    int? maxSpeakers,
    List<StageSpeaker>? speakers,
    List<StageParticipant>? audience,
    List<StageReaction>? activeReactions,
    String? errorMessage,
    bool clearError = false,
  }) {
    return StageState(
      stageId: stageId ?? this.stageId,
      title: title ?? this.title,
      topic: topic ?? this.topic,
      communityName: communityName ?? this.communityName,
      communityId: communityId ?? this.communityId,
      chatRoomId: chatRoomId ?? this.chatRoomId,
      hostId: hostId ?? this.hostId,
      kind: kind ?? this.kind,
      isActive: isActive ?? this.isActive,
      isMicMuted: isMicMuted ?? this.isMicMuted,
      isMutedByMod: isMutedByMod ?? this.isMutedByMod,
      isHandRaised: isHandRaised ?? this.isHandRaised,
      isMinimized: isMinimized ?? this.isMinimized,
      isHostReconnecting: isHostReconnecting ?? this.isHostReconnecting,
      isKicked: isKicked ?? this.isKicked,
      localRole: localRole ?? this.localRole,
      maxSpeakers: maxSpeakers ?? this.maxSpeakers,
      speakers: speakers ?? this.speakers,
      audience: audience ?? this.audience,
      activeReactions: activeReactions ?? this.activeReactions,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Summary descriptor for the persistent [ActiveRoomMiniBar].
class ActiveRoomSummary {
  final String roomId;
  final String title;
  final StageRoomKind kind;
  final int participantCount;
  final bool hasActiveSpeaker;
  final bool canSpeak;
  final bool isMuted;
  final String route;

  const ActiveRoomSummary({
    required this.roomId,
    required this.title,
    required this.kind,
    required this.participantCount,
    required this.hasActiveSpeaker,
    required this.canSpeak,
    required this.isMuted,
    required this.route,
  });
}
