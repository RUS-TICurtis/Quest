import 'package:livekit_client/livekit_client.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';

/// Immutable UI & connection state for an active or terminating 1:1 call.
class ActiveCallState {
  final CallSession? session;
  final CallPeerInfo? peer;
  final Room? room;
  final String? remoteParticipantId;
  final bool isConnecting;
  final bool isConnected;
  final bool isReconnecting;
  final bool isPeerReconnecting;
  final ConnectionQuality connectionQuality;
  final bool isMuted;
  final bool isSpeakerOn;
  final bool isLocalVideoEnabled;
  final bool isRemoteVideoEnabled;
  final bool isScreenSharing;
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
    this.session,
    this.peer,
    this.room,
    this.remoteParticipantId,
    this.isConnecting = false,
    this.isConnected = false,
    this.isReconnecting = false,
    this.isPeerReconnecting = false,
    this.connectionQuality = ConnectionQuality.unknown,
    this.isMuted = false,
    this.isSpeakerOn = true,
    this.isLocalVideoEnabled = false,
    this.isRemoteVideoEnabled = false,
    this.isScreenSharing = false,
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

  ActiveCallState copyWith({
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
    ConnectionQuality? connectionQuality,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isLocalVideoEnabled,
    bool? isRemoteVideoEnabled,
    bool? isScreenSharing,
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
    return ActiveCallState(
      session: clearSession ? null : (session ?? this.session),
      peer: peer ?? this.peer,
      room: clearRoom ? null : (room ?? this.room),
      remoteParticipantId: clearRemoteParticipantId
          ? null
          : (remoteParticipantId ?? this.remoteParticipantId),
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      isReconnecting: isReconnecting ?? this.isReconnecting,
      isPeerReconnecting: isPeerReconnecting ?? this.isPeerReconnecting,
      connectionQuality: connectionQuality ?? this.connectionQuality,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isLocalVideoEnabled: isLocalVideoEnabled ?? this.isLocalVideoEnabled,
      isRemoteVideoEnabled: isRemoteVideoEnabled ?? this.isRemoteVideoEnabled,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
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
