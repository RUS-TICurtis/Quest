import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';
import 'package:quest/features/interaction/stage/data/stage_repository.dart';

class GroupCallParticipantTileData {
  final String id;
  final String name;
  final String avatar;
  final bool isSpeaking;
  final bool isMuted;
  final bool isLocal;
  final VideoTrack? videoTrack;

  const GroupCallParticipantTileData({
    required this.id,
    required this.name,
    required this.avatar,
    this.isSpeaking = false,
    this.isMuted = false,
    this.isLocal = false,
    this.videoTrack,
  });
}

class GroupCallState {
  final String chatRoomId;
  final String? stageId;
  final String title;
  final bool isConnected;
  final bool isMicMuted;
  final bool isCameraOn;
  final bool isScreenSharing;
  final bool isMinimized;
  final List<GroupCallParticipantTileData> participants;
  final String? errorMessage;

  const GroupCallState({
    required this.chatRoomId,
    this.stageId,
    this.title = 'Group Call',
    this.isConnected = false,
    this.isMicMuted = true,
    this.isCameraOn = false,
    this.isScreenSharing = false,
    this.isMinimized = false,
    this.participants = const [],
    this.errorMessage,
  });

  bool get hasActiveSpeaker => participants.any((p) => p.isSpeaking);

  GroupCallState copyWith({
    String? stageId,
    String? title,
    bool? isConnected,
    bool? isMicMuted,
    bool? isCameraOn,
    bool? isScreenSharing,
    bool? isMinimized,
    List<GroupCallParticipantTileData>? participants,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GroupCallState(
      chatRoomId: chatRoomId,
      stageId: stageId ?? this.stageId,
      title: title ?? this.title,
      isConnected: isConnected ?? this.isConnected,
      isMicMuted: isMicMuted ?? this.isMicMuted,
      isCameraOn: isCameraOn ?? this.isCameraOn,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
      isMinimized: isMinimized ?? this.isMinimized,
      participants: participants ?? this.participants,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Family controller managing a Telegram-style drop-in Group Voice/Video Call
/// backed by `stage_rooms(kind = 'group_call', chat_room_id = roomId)`.
class GroupCallNotifier extends AsyncNotifier<GroupCallState> {
  final String chatRoomId;
  GroupCallNotifier(this.chatRoomId);

  late StageRepository _repository;
  late StageAudioService _audioService;
  StreamSubscription<List<String>>? _speakerSub;
  Timer? _heartbeatTimer;
  String? _stageId;
  bool _hasLeft = false;

  @override
  Future<GroupCallState> build() async {
    _repository = ref.watch(stageRepositoryProvider);
    _audioService = ref.watch(stageAudioServiceProvider);
    _hasLeft = false;

    final user = ref.read(authProvider).user;
    final profile = ref.read(userProvider).value;
    final uid = user?.id ?? '';

    // 1:1 Call Arbitration: leave group call if a 1:1 call becomes active.
    ref.listen<ActiveCallState>(callControllerProvider, (prev, next) {
      final entering =
          next.phase == CallPhase.connecting || next.phase == CallPhase.connected;
      final wasIn =
          prev?.phase == CallPhase.connecting || prev?.phase == CallPhase.connected;
      if (entering && !wasIn && !_hasLeft) {
        unawaited(leaveCall());
      }
    });

    StageState? room = await _repository.getActiveGroupCall(chatRoomId);
    if (room == null) {
      room = await _repository.createStage(
        title: 'Group Call',
        topic: '',
        communityName: 'Group',
        chatRoomId: chatRoomId,
        kind: StageRoomKind.groupCall,
        host: StageSpeaker(
          id: uid,
          name: profile?.name ?? 'Member',
          role: 'Host',
          stageRole: StageRole.host,
          avatar: profile?.avatarUrl ?? '',
          isMuted: true,
        ),
      );
    } else {
      await _repository.joinStageParticipant(room.stageId);
    }

    _stageId = room.stageId;
    final channel = _repository.subscribeToStage(
      room.stageId,
      currentUserId: uid,
      currentUserName: profile?.name ?? 'Member',
      currentUserAvatar: profile?.avatarUrl ?? '',
      onReaction: (_, _) {},
      onParticipantsChanged: () => unawaited(_refreshParticipants()),
      onRoomChanged: (row) {
        if (row['isActive'] == false) {
          unawaited(leaveCall());
        }
      },
      onPresenceSync: (_) {},
    );

    await _audioService.joinStage(
      stageId: room.stageId,
      userId: uid,
      isSpeaker: true,
      roomTitle: room.title,
      enableVideoSimulcast: true,
    );

    _speakerSub = _audioService.activeSpeakerIdsStream.listen((ids) {
      final current = state.value;
      if (current == null) return;
      final activeSet = ids.toSet();
      final updated = current.participants
          .map(
            (p) => GroupCallParticipantTileData(
              id: p.id,
              name: p.name,
              avatar: p.avatar,
              isSpeaking: activeSet.contains(p.id),
              isMuted: p.isMuted,
              isLocal: p.isLocal,
              videoTrack: _videoTrackFor(p.id, isLocal: p.isLocal),
            ),
          )
          .toList()
        ..sort((a, b) {
          if (a.isSpeaking != b.isSpeaking) return a.isSpeaking ? -1 : 1;
          if (a.isLocal != b.isLocal) return a.isLocal ? -1 : 1;
          return 0;
        });
      state = AsyncData(current.copyWith(participants: updated));
    });

    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final sid = _stageId;
      if (sid != null) unawaited(_repository.touchStageHeartbeat(sid));
    });

    final activeGroupNotifier =
        ref.read(activeGroupCallRoomIdProvider.notifier);
    if (uid.isNotEmpty) {
      Future.microtask(() => activeGroupNotifier.setActive(chatRoomId));
    }

    ref.onDispose(() {
      _heartbeatTimer?.cancel();
      _speakerSub?.cancel();
      final sid = _stageId;
      if (sid != null) _repository.unsubscribeFromStage(sid, channel);
      if (!_hasLeft) unawaited(_audioService.leaveStage());
      try {
        if (ref.read(activeGroupCallRoomIdProvider) == chatRoomId) {
          Future.microtask(() {
            try {
              activeGroupNotifier.setActive(null);
            } catch (_) {}
          });
        }
      } catch (_) {}
    });

    final initialParticipants = _mapParticipants(room.speakers, uid);
    return GroupCallState(
      chatRoomId: chatRoomId,
      stageId: room.stageId,
      title: room.title,
      isConnected: true,
      isMicMuted: _audioService.isMicrophoneMuted,
      participants: initialParticipants,
    );
  }

  VideoTrack? _videoTrackFor(String userId, {required bool isLocal}) {
    final lkRoom = _audioService.room;
    if (lkRoom == null) return null;
    if (isLocal) {
      for (final pub in lkRoom.localParticipant?.videoTrackPublications ?? const []) {
        if (!pub.muted && pub.track is VideoTrack) {
          return pub.track as VideoTrack;
        }
      }
      return null;
    }
    final remote = lkRoom.remoteParticipants.values
        .where((p) => p.identity == userId)
        .firstOrNull;
    if (remote == null) return null;
    for (final pub in remote.videoTrackPublications) {
      if (pub.subscribed && !pub.muted && pub.track is VideoTrack) {
        return pub.track as VideoTrack;
      }
    }
    return null;
  }

  List<GroupCallParticipantTileData> _mapParticipants(
    List<StageSpeaker> speakers,
    String uid,
  ) {
    return speakers
        .map(
          (s) => GroupCallParticipantTileData(
            id: s.id,
            name: s.name,
            avatar: s.avatar,
            isSpeaking: s.isSpeaking,
            isMuted: s.isMuted,
            isLocal: s.id == uid,
            videoTrack: _videoTrackFor(s.id, isLocal: s.id == uid),
          ),
        )
        .toList(growable: false);
  }

  Future<void> _refreshParticipants() async {
    final sid = _stageId;
    final current = state.value;
    if (sid == null || current == null || _hasLeft) return;
    try {
      final latest = await _repository.getStageDetails(sid);
      final uid = ref.read(authProvider).user?.id ?? '';
      state = AsyncData(
        current.copyWith(participants: _mapParticipants(latest.speakers, uid)),
      );
    } catch (_) {}
  }

  Future<void> toggleMic() async {
    final current = state.value;
    if (current == null) return;
    final nextMuted = !current.isMicMuted;
    await _audioService.setMicrophoneMuted(nextMuted);
    state = AsyncData(current.copyWith(isMicMuted: nextMuted));
  }

  Future<void> toggleCamera() async {
    final current = state.value;
    if (current == null) return;
    final next = !current.isCameraOn;
    await _audioService.room?.localParticipant?.setCameraEnabled(next);
    state = AsyncData(current.copyWith(isCameraOn: next));
  }

  Future<void> toggleScreenShare() async {
    final current = state.value;
    if (current == null) return;
    final next = !current.isScreenSharing;
    await _audioService.room?.localParticipant?.setScreenShareEnabled(next);
    state = AsyncData(current.copyWith(isScreenSharing: next));
  }

  Future<void> setAudioRoute(CallAudioRoute route) async {
    await _audioService.setAudioRoute(route);
  }

  void setMinimized(bool minimized) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(isMinimized: minimized));
  }

  Future<void> leaveCall() async {
    if (_hasLeft) return;
    _hasLeft = true;
    _heartbeatTimer?.cancel();
    await _audioService.leaveStage();
    final sid = _stageId;
    if (sid != null) {
      await _repository.leaveOrHandoverStage(sid);
    }
    try {
      if (ref.read(activeGroupCallRoomIdProvider) == chatRoomId) {
        ref.read(activeGroupCallRoomIdProvider.notifier).setActive(null);
      }
    } catch (_) {}
    ref.invalidate(activeGroupCallForChatProvider(chatRoomId));
  }
}

class ActiveGroupCallRoomIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setActive(String? chatRoomId) => state = chatRoomId;
}

final activeGroupCallRoomIdProvider =
    NotifierProvider<ActiveGroupCallRoomIdNotifier, String?>(
  ActiveGroupCallRoomIdNotifier.new,
);

final groupCallProvider =
    AsyncNotifierProvider.family<GroupCallNotifier, GroupCallState, String>(
  (chatRoomId) => GroupCallNotifier(chatRoomId),
);

/// Watches the active minimized group call summary for [ActiveRoomMiniBar].
final activeGroupCallMiniBarProvider = Provider<ActiveRoomSummary?>((ref) {
  final chatRoomId = ref.watch(activeGroupCallRoomIdProvider);
  if (chatRoomId == null) return null;
  final call = ref.watch(groupCallProvider(chatRoomId)).value;
  if (call == null || !call.isConnected || !call.isMinimized) return null;
  return ActiveRoomSummary(
    roomId: chatRoomId,
    title: call.title,
    kind: StageRoomKind.groupCall,
    participantCount: call.participants.length,
    hasActiveSpeaker: call.hasActiveSpeaker,
    canSpeak: true,
    isMuted: call.isMicMuted,
    route: '/group-call/$chatRoomId',
  );
});
