import 'package:livekit_client/livekit_client.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';

/// Explicit deterministic phase state machine for 1:1 calls.
enum CallPhase {
  idle,
  outgoingRinging,
  incomingRinging,
  incomingSilenced,
  connecting,
  connected,
  reconnecting,
  ended,
}

/// Action intent when opening `/call/:id` from a deep link or notification.
enum CallLaunchAction {
  inspect,
  accept,
  decline,
}

/// Immutable UI & connection state for an active or terminating 1:1 call.
class ActiveCallState {
  final CallPhase phase;
  final CallSession? session;
  final CallPeerInfo? peer;
  final Room? room;
  final String? remoteParticipantId;
  final bool isPeerReconnecting;
  final bool isHeldBySystemPhone;
  final ConnectionQuality connectionQuality;
  final bool isMuted;
  final CallAudioRoute activeAudioRoute;
  final List<CallAudioRouteInfo> availableAudioRoutes;
  final bool isLocalVideoEnabled;
  final bool isRemoteVideoEnabled;
  final bool isScreenSharing;
  final bool isLocalSpeaking;
  final bool isPeerSpeaking;
  final bool isVideoUpgradePending;
  final bool incomingVideoUpgradeRequest;
  final bool isMinimized;
  final bool isInOsPip;
  final String? errorMessage;
  final List<String> emojiFingerprint;
  final bool isE2eVerified;
  final String? keyFingerprint;
  final bool awaitingPostCallRating;
  final bool isSubmittingRating;
  final bool debugUploaded;
  final CallDiscardReason? lastDiscardReason;
  final DateTime? connectedAt;

  const ActiveCallState({
    this.phase = CallPhase.idle,
    this.session,
    this.peer,
    this.room,
    this.remoteParticipantId,
    this.isPeerReconnecting = false,
    this.isHeldBySystemPhone = false,
    this.connectionQuality = ConnectionQuality.unknown,
    this.isMuted = false,
    this.activeAudioRoute = CallAudioRoute.earpiece,
    this.availableAudioRoutes = const [
      CallAudioRouteInfo(route: CallAudioRoute.earpiece, label: 'Phone'),
      CallAudioRouteInfo(route: CallAudioRoute.speaker, label: 'Speaker'),
    ],
    this.isLocalVideoEnabled = false,
    this.isRemoteVideoEnabled = false,
    this.isScreenSharing = false,
    this.isLocalSpeaking = false,
    this.isPeerSpeaking = false,
    this.isVideoUpgradePending = false,
    this.incomingVideoUpgradeRequest = false,
    this.isMinimized = false,
    this.isInOsPip = false,
    this.errorMessage,
    this.emojiFingerprint = const [],
    this.isE2eVerified = false,
    this.keyFingerprint,
    this.awaitingPostCallRating = false,
    this.isSubmittingRating = false,
    this.debugUploaded = false,
    this.lastDiscardReason,
    this.connectedAt,
  });

  bool get isConnecting =>
      phase == CallPhase.outgoingRinging || phase == CallPhase.connecting;

  bool get isConnected => phase == CallPhase.connected;

  bool get isReconnecting => phase == CallPhase.reconnecting;

  bool get isIncomingRinging =>
      phase == CallPhase.incomingRinging || phase == CallPhase.incomingSilenced;

  bool get isSpeakerOn => activeAudioRoute == CallAudioRoute.speaker;

  bool get isVideoCallActive =>
      isLocalVideoEnabled ||
      isRemoteVideoEnabled ||
      session?.callType == CallType.video;

  ActiveCallState copyWith({
    CallPhase? phase,
    CallSession? session,
    bool clearSession = false,
    CallPeerInfo? peer,
    Room? room,
    bool clearRoom = false,
    String? remoteParticipantId,
    bool clearRemoteParticipantId = false,
    bool? isConnecting,
    bool? isConnected,
    bool? isReconnecting,
    bool? isPeerReconnecting,
    bool? isHeldBySystemPhone,
    ConnectionQuality? connectionQuality,
    bool? isMuted,
    bool? isSpeakerOn,
    CallAudioRoute? activeAudioRoute,
    List<CallAudioRouteInfo>? availableAudioRoutes,
    bool? isLocalVideoEnabled,
    bool? isRemoteVideoEnabled,
    bool? isScreenSharing,
    bool? isLocalSpeaking,
    bool? isPeerSpeaking,
    bool? isVideoUpgradePending,
    bool? incomingVideoUpgradeRequest,
    bool? isMinimized,
    bool? isInOsPip,
    String? errorMessage,
    bool clearError = false,
    List<String>? emojiFingerprint,
    bool? isE2eVerified,
    String? keyFingerprint,
    bool clearKeyFingerprint = false,
    bool? awaitingPostCallRating,
    bool? isSubmittingRating,
    bool? debugUploaded,
    CallDiscardReason? lastDiscardReason,
    bool clearLastDiscardReason = false,
    DateTime? connectedAt,
    bool clearConnectedAt = false,
  }) {
    CallPhase resolvedPhase = phase ?? this.phase;
    if (phase == null) {
      if (isReconnecting == true) {
        resolvedPhase = CallPhase.reconnecting;
      } else if (isConnected == true) {
        resolvedPhase = CallPhase.connected;
      } else if (isConnecting == true && resolvedPhase == CallPhase.idle) {
        resolvedPhase = CallPhase.connecting;
      } else if (isConnected == false &&
          isConnecting == false &&
          isReconnecting == false &&
          resolvedPhase != CallPhase.idle &&
          resolvedPhase != CallPhase.incomingRinging &&
          resolvedPhase != CallPhase.incomingSilenced) {
        resolvedPhase = CallPhase.ended;
      }
    }

    final resolvedRoute = activeAudioRoute ??
        (isSpeakerOn != null
            ? (isSpeakerOn ? CallAudioRoute.speaker : CallAudioRoute.earpiece)
            : this.activeAudioRoute);

    return ActiveCallState(
      phase: resolvedPhase,
      session: clearSession ? null : (session ?? this.session),
      peer: peer ?? this.peer,
      room: clearRoom ? null : (room ?? this.room),
      remoteParticipantId: clearRemoteParticipantId
          ? null
          : (remoteParticipantId ?? this.remoteParticipantId),
      isPeerReconnecting: isPeerReconnecting ?? this.isPeerReconnecting,
      isHeldBySystemPhone: isHeldBySystemPhone ?? this.isHeldBySystemPhone,
      connectionQuality: connectionQuality ?? this.connectionQuality,
      isMuted: isMuted ?? this.isMuted,
      activeAudioRoute: resolvedRoute,
      availableAudioRoutes: availableAudioRoutes ?? this.availableAudioRoutes,
      isLocalVideoEnabled: isLocalVideoEnabled ?? this.isLocalVideoEnabled,
      isRemoteVideoEnabled: isRemoteVideoEnabled ?? this.isRemoteVideoEnabled,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
      isLocalSpeaking: isLocalSpeaking ?? this.isLocalSpeaking,
      isPeerSpeaking: isPeerSpeaking ?? this.isPeerSpeaking,
      isVideoUpgradePending:
          isVideoUpgradePending ?? this.isVideoUpgradePending,
      incomingVideoUpgradeRequest:
          incomingVideoUpgradeRequest ?? this.incomingVideoUpgradeRequest,
      isMinimized: isMinimized ?? this.isMinimized,
      isInOsPip: isInOsPip ?? this.isInOsPip,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      emojiFingerprint: emojiFingerprint ?? this.emojiFingerprint,
      isE2eVerified: isE2eVerified ?? this.isE2eVerified,
      keyFingerprint: clearKeyFingerprint
          ? null
          : (keyFingerprint ?? this.keyFingerprint),
      awaitingPostCallRating:
          awaitingPostCallRating ?? this.awaitingPostCallRating,
      isSubmittingRating: isSubmittingRating ?? this.isSubmittingRating,
      debugUploaded: debugUploaded ?? this.debugUploaded,
      lastDiscardReason: clearLastDiscardReason
          ? null
          : (lastDiscardReason ?? this.lastDiscardReason),
      connectedAt:
          clearConnectedAt ? null : (connectedAt ?? this.connectedAt),
    );
  }
}
