import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/audio/stage_audio_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';
import 'package:quest/features/interaction/stage/data/stage_repository.dart';

export 'package:quest/features/interaction/stage/data/stage_models.dart';

/// Tracks the currently joined Stage / Community Voice Channel ID for the
/// persistent [ActiveRoomMiniBar].
class ActiveStageIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setActive(String? stageId) => state = stageId;
}

final activeStageIdProvider =
    NotifierProvider<ActiveStageIdNotifier, String?>(ActiveStageIdNotifier.new);

/// Family notifier managing a single Stage or persistent Community Voice Channel.
///
/// Features:
/// - Real Supabase `stage_rooms` + `stage_participants` + Presence sync
/// - 30s heartbeat (`touch_stage_heartbeat`)
/// - 60s host-reconnect grace timer → `leave_or_handover_stage`
/// - Server-enforced moderation actions (`promote`, `make_co_host`, `demote`, `mute`, `kick`)
/// - Automatic leave when a 1:1 call enters `connecting` / `connected`
/// - `isMinimized` state driving [ActiveRoomMiniBar]
class StageNotifier extends AsyncNotifier<StageState> {
  final String stageId;
  StageNotifier(this.stageId);

  final List<Timer> _reactionTimers = [];
  Timer? _heartbeatTimer;
  Timer? _hostReconnectTimer;

  late StageRepository _repository;
  late StageAudioService _audioService;
  StreamSubscription<Map<String, double>>? _volumeSubscription;
  bool _hasLeft = false;

  static const Duration _heartbeatInterval = Duration(seconds: 30);
  static const Duration _hostGraceDuration = Duration(seconds: 60);

  @override
  Future<StageState> build() async {
    _repository = ref.watch(stageRepositoryProvider);
    _audioService = ref.watch(stageAudioServiceProvider);
    _hasLeft = false;

    final user = ref.read(authProvider).user;
    final profile = ref.read(userProvider).value;
    final currentUserId = user?.id ?? '';

    // 1:1 Call Arbitration: automatically leave Stage if a 1:1 call becomes active.
    ref.listen<ActiveCallState>(callControllerProvider, (prev, next) {
      final enteringCall =
          next.phase == CallPhase.connecting || next.phase == CallPhase.connected;
      final wasInCall =
          prev?.phase == CallPhase.connecting || prev?.phase == CallPhase.connected;
      if (enteringCall && !wasInCall && !_hasLeft) {
        unawaited(leaveStage());
      }
    });

    StageRole? joinedRole;
    try {
      joinedRole = await _repository.joinStageParticipant(stageId);
    } on StateError catch (e) {
      if (e.message == 'kicked') {
        return StageState(
          stageId: stageId,
          title: 'Stage',
          topic: '',
          communityName: 'Quest',
          isActive: false,
          isKicked: true,
          speakers: const [],
          audience: const [],
          errorMessage: 'You were removed from this stage.',
        );
      }
      rethrow;
    }

    final details = await _repository.getStageDetails(stageId);
    final localRole = joinedRole ?? _inferLocalRole(details, currentUserId);
    final canSpeak = localRole.canSpeak ||
        details.kind == StageRoomKind.groupCall ||
        details.kind == StageRoomKind.communityVoice;

    final initial = details.copyWith(
      localRole: localRole,
      isMicMuted: true,
    );

    final channel = _repository.subscribeToStage(
      stageId,
      currentUserId: currentUserId,
      currentUserName: profile?.name ?? 'Member',
      currentUserAvatar: profile?.avatarUrl ?? '',
      onReaction: _handleIncomingReaction,
      onParticipantsChanged: () => unawaited(_refreshParticipants()),
      onRoomChanged: _handleRoomChanged,
      onPresenceSync: _handlePresenceSync,
    );

    if (currentUserId.isNotEmpty) {
      Future.microtask(() {
        ref.read(activeStageIdProvider.notifier).setActive(stageId);
      });
    }

    unawaited(
      _audioService.joinStage(
        stageId: stageId,
        userId: currentUserId,
        isSpeaker: canSpeak,
        roomTitle: details.title,
      ),
    );

    _volumeSubscription =
        _audioService.speakerVolumeLevelsStream.listen((volumes) {
      final current = state.value;
      if (current == null || volumes.isEmpty) return;
      bool hasChanges = false;
      final updatedSpeakers = current.speakers.map((s) {
        final isSpeakingNow = (volumes[s.id] ?? 0.0) > 0.05;
        if (s.isSpeaking != isSpeakingNow) {
          hasChanges = true;
          return s.copyWith(isSpeaking: isSpeakingNow);
        }
        return s;
      }).toList(growable: false);

      if (hasChanges) {
        state = AsyncData(current.copyWith(speakers: updatedSpeakers));
      }
    });

    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      unawaited(_repository.touchStageHeartbeat(stageId));
    });

    final activeStageNotifier = ref.read(activeStageIdProvider.notifier);

    ref.onDispose(() {
      _heartbeatTimer?.cancel();
      _hostReconnectTimer?.cancel();
      _volumeSubscription?.cancel();
      for (final t in _reactionTimers) {
        t.cancel();
      }
      _reactionTimers.clear();
      _repository.unsubscribeFromStage(stageId, channel);
      if (!_hasLeft) {
        unawaited(_audioService.leaveStage());
      }
      try {
        if (ref.read(activeStageIdProvider) == stageId) {
          Future.microtask(() {
            try {
              activeStageNotifier.setActive(null);
            } catch (_) {}
          });
        }
      } catch (_) {}
    });

    return initial;
  }

  StageRole _inferLocalRole(StageState details, String userId) {
    if (userId.isEmpty) return StageRole.listener;
    if (details.hostId == userId) return StageRole.host;
    final speaker = details.speakers.where((s) => s.id == userId).firstOrNull;
    if (speaker != null) return speaker.stageRole;
    return StageRole.listener;
  }

  Future<void> _refreshParticipants() async {
    final current = state.value;
    if (current == null || _hasLeft) return;
    try {
      final latest = await _repository.getStageDetails(stageId);
      final currentUserId = ref.read(authProvider).user?.id ?? '';
      final prevRole = current.localRole;
      final newRole = _inferLocalRole(latest, currentUserId);
      final meSpeaker =
          latest.speakers.where((s) => s.id == currentUserId).firstOrNull;
      final mutedByMod = meSpeaker?.isMutedByMod ?? false;

      if (newRole.canSpeak && !prevRole.canSpeak) {
        final granted = await _audioService.setSpeakerRole(true);
        if (!granted) {
          state = AsyncData(
            current.copyWith(
              speakers: latest.speakers,
              audience: latest.audience,
              localRole: newRole,
              isMicMuted: true,
              errorMessage: 'Microphone permission is required to speak.',
            ),
          );
          return;
        }
      } else if (!newRole.canSpeak && prevRole.canSpeak) {
        await _audioService.setSpeakerRole(false);
      } else if (mutedByMod && !current.isMicMuted) {
        await _audioService.setMicrophoneMuted(true);
      }

      state = AsyncData(
        current.copyWith(
          hostId: latest.hostId,
          isActive: latest.isActive,
          localRole: newRole,
          isMutedByMod: mutedByMod,
          isMicMuted: mutedByMod ? true : current.isMicMuted,
          speakers: latest.speakers,
          audience: latest.audience,
        ),
      );
    } catch (_) {}
  }

  void _handleRoomChanged(Map<String, dynamic> row) {
    final current = state.value;
    if (current == null) return;
    final isActive = row['isActive'] as bool? ?? current.isActive;
    final newHostId = row['hostId']?.toString() ?? current.hostId;
    final currentUserId = ref.read(authProvider).user?.id ?? '';
    final newRole =
        newHostId == currentUserId ? StageRole.host : current.localRole;

    state = AsyncData(
      current.copyWith(
        isActive: isActive,
        hostId: newHostId,
        localRole: newRole,
        isHostReconnecting: false,
      ),
    );
    if (!isActive) {
      unawaited(leaveStage());
    }
  }

  void _handlePresenceSync(Set<String> presentUserIds) {
    final current = state.value;
    if (current == null || current.kind == StageRoomKind.communityVoice) return;
    final hostId = current.hostId;
    if (hostId.isEmpty) return;

    if (presentUserIds.contains(hostId)) {
      _hostReconnectTimer?.cancel();
      _hostReconnectTimer = null;
      if (current.isHostReconnecting) {
        state = AsyncData(current.copyWith(isHostReconnecting: false));
      }
      return;
    }

    // Host dropped unexpectedly: start 60s grace window before auto-handover.
    if (_hostReconnectTimer == null && !current.isHostReconnecting) {
      state = AsyncData(current.copyWith(isHostReconnecting: true));
      _hostReconnectTimer = Timer(_hostGraceDuration, () async {
        _hostReconnectTimer = null;
        if (!_hasLeft) {
          await _repository.leaveOrHandoverStage(stageId);
        }
      });
    }
  }

  void _handleIncomingReaction(String emoji, double xOffset) {
    final current = state.value;
    if (current == null) return;
    final reaction = StageReaction(
      id: 'rt_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000)}',
      emoji: emoji,
      xOffset: xOffset,
    );
    state = AsyncData(
      current.copyWith(activeReactions: [...current.activeReactions, reaction]),
    );

    late final Timer timer;
    timer = Timer(const Duration(seconds: 2), () {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData(
          latest.copyWith(
            activeReactions: latest.activeReactions
                .where((r) => r.id != reaction.id)
                .toList(growable: false),
          ),
        );
      }
      _reactionTimers.remove(timer);
    });
    _reactionTimers.add(timer);
  }

  void setMinimized(bool minimized) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(isMinimized: minimized));
  }

  Future<void> setAudioRoute(CallAudioRoute route) async {
    await _audioService.setAudioRoute(route);
  }

  Future<void> toggleMic() async {
    final current = state.value;
    if (current == null || !current.canLocalSpeak) return;
    final targetMuted = !current.isMicMuted;
    await _audioService.setMicrophoneMuted(targetMuted);
    final currentUserId = ref.read(authProvider).user?.id;
    final updatedSpeakers = currentUserId == null
        ? current.speakers
        : current.speakers
            .map((s) =>
                s.id == currentUserId ? s.copyWith(isMuted: targetMuted) : s)
            .toList(growable: false);
    state = AsyncData(
      current.copyWith(
        isMicMuted: targetMuted,
        speakers: updatedSpeakers,
      ),
    );
  }

  Future<void> setPushToTalk(bool active) async {
    final current = state.value;
    if (current == null || !current.canLocalSpeak) return;
    final muted = !active;
    if (current.isMicMuted == muted) return;
    await toggleMic();
  }

  Future<void> toggleHandRaise() async {
    final current = state.value;
    if (current == null) return;
    final userId = ref.read(authProvider).user?.id;
    if (userId == null) return;
    final next = !current.isHandRaised;
    state = AsyncData(current.copyWith(isHandRaised: next));
    await _repository.setHandRaised(stageId, userId, next);
  }

  Future<void> promoteToSpeaker(String participantId) =>
      _moderate(participantId, 'promote');

  Future<void> makeCoHost(String participantId) =>
      _moderate(participantId, 'make_co_host');

  Future<void> demoteToListener(String participantId) =>
      _moderate(participantId, 'demote');

  Future<void> muteParticipant(String participantId) =>
      _moderate(participantId, 'mute');

  Future<void> kickParticipant(String participantId) =>
      _moderate(participantId, 'kick');

  Future<void> _moderate(String participantId, String action) async {
    final current = state.value;
    if (current == null || !current.canLocalModerate) return;
    final res = await _repository.moderateParticipant(
      stageId,
      participantId,
      action,
    );
    if (res['ok'] == true) {
      await _refreshParticipants();
    } else {
      state = AsyncData(
        current.copyWith(
          errorMessage: res['error']?.toString() ?? 'Action failed.',
        ),
      );
    }
  }

  Future<void> sendReaction(String emoji) async {
    final current = state.value;
    if (current == null) return;
    final randomX = 0.2 + (Random().nextDouble() * 0.6);
    _handleIncomingReaction(emoji, randomX);
    await _repository.sendReaction(stageId, emoji, randomX);
  }

  Future<void> leaveStage() async {
    if (_hasLeft) return;
    _hasLeft = true;
    _heartbeatTimer?.cancel();
    _hostReconnectTimer?.cancel();
    await _audioService.leaveStage();
    await _repository.leaveOrHandoverStage(stageId);
    if (ref.read(activeStageIdProvider) == stageId) {
      ref.read(activeStageIdProvider.notifier).setActive(null);
    }
  }

  Future<void> endStage() async {
    _hasLeft = true;
    _heartbeatTimer?.cancel();
    _hostReconnectTimer?.cancel();
    await _audioService.leaveStage();
    await _repository.endStage(stageId);
    if (ref.read(activeStageIdProvider) == stageId) {
      ref.read(activeStageIdProvider.notifier).setActive(null);
    }
  }
}

final stageProvider =
    AsyncNotifierProvider.family<StageNotifier, StageState, String>(
  (stageId) => StageNotifier(stageId),
);

/// Watches the active minimized room summary for [ActiveRoomMiniBar].
final activeStageMiniBarProvider = Provider<ActiveRoomSummary?>((ref) {
  final id = ref.watch(activeStageIdProvider);
  if (id == null) return null;
  final asyncStage = ref.watch(stageProvider(id));
  final stage = asyncStage.value;
  if (stage == null || !stage.isActive || !stage.isMinimized) return null;
  return ActiveRoomSummary(
    roomId: stage.stageId,
    title: stage.title,
    kind: stage.kind,
    participantCount: stage.participantCount,
    hasActiveSpeaker: stage.hasActiveSpeaker,
    canSpeak: stage.canLocalSpeak,
    isMuted: stage.isMicMuted,
    route: stage.kind == StageRoomKind.groupCall
        ? '/group-call/${stage.chatRoomId ?? stage.stageId}'
        : '/stage/${stage.stageId}',
  );
});
