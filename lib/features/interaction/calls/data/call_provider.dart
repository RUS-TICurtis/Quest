import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';
import 'package:quest/features/interaction/calls/data/call_crypto_service.dart';
import 'package:quest/features/interaction/calls/data/call_debug_collector.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';
import 'package:quest/features/interaction/calls/data/call_rtc_gateway.dart';

export 'package:quest/features/interaction/calls/data/active_call_state.dart';
export 'package:quest/features/interaction/calls/data/call_rtc_gateway.dart';

part 'parts/call_crypto_signaling_part.dart';
part 'parts/call_rtc_lifecycle_part.dart';

Future<bool> _defaultCallPermissionChecker(bool isVideo) async {
  if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
    return true;
  }
  final perms = await [
    Permission.microphone,
    if (isVideo) Permission.camera,
  ].request();
  return perms[Permission.microphone]?.isGranted == true;
}

final callCurrentUserIdProvider = Provider<String?>((ref) {
  final repoUserId = ref.watch(callRepositoryProvider).currentUserId;
  if (repoUserId != null) return repoUserId;
  return ref.watch(authProvider).user?.id;
});

final callCryptoServiceProvider = Provider<CallCryptoService>((ref) {
  return const CallCryptoService();
});

final callRingTimeoutProvider = Provider<Duration>((ref) {
  return const Duration(seconds: 45);
});

final callPermissionCheckerProvider =
    Provider<Future<bool> Function(bool isVideo)>((ref) {
  return _defaultCallPermissionChecker;
});

final callRtcGatewayProvider = Provider<CallRtcGateway Function()>((ref) {
  return () => LiveKitCallRtcGateway();
});

abstract class _CallControllerBase extends Notifier<ActiveCallState> {
  CallRtcGateway? _rtcGateway;
  StreamSubscription<CallSession?>? _sessionSub;
  StreamSubscription<List<CallSignal>>? _signalSub;
  final StreamController<Uint8List> _signalingController =
      StreamController<Uint8List>.broadcast();
  final Set<String> _seenSignalIds = <String>{};
  final Set<String> _ackedCallIds = <String>{};

  Timer? _ringTimeoutTimer;
  Timer? _peerDropGraceTimer;
  Timer? _reconnectTimeoutTimer;
  DhKeyPair? _localKeyPair;
  bool _isCaller = false;
  bool _dhCompleted = false;
  bool _rtcJoined = false;
  bool _terminalHandled = false;
  bool _disposed = false;
  Future<void>? _prepareFuture;
  RtcCallCredentials? _pendingCredentials;
  CallDebugCollector? _debugCollector;
  DateTime? _connectedAt;

  Stream<Uint8List> get signalingDataStream => _signalingController.stream;

  CallDebugCollector? get debugCollector => _debugCollector;

  bool get _hasLiveActiveCall {
    final current = state.session;
    return current != null && !current.isTerminal && !state.awaitingPostCallRating;
  }

  String? _resolveCurrentUserId() {
    return ref.read(callCurrentUserIdProvider) ??
        ref.read(callRepositoryProvider).currentUserId;
  }

  @override
  ActiveCallState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      _peerDropGraceTimer?.cancel();
      _peerDropGraceTimer = null;
      _reconnectTimeoutTimer?.cancel();
      _reconnectTimeoutTimer = null;
      _sessionSub?.cancel();
      _sessionSub = null;
      _signalSub?.cancel();
      _signalSub = null;
      unawaited(AppNotificationService().cancelCallNotification());
      unawaited(CallHardwareService.instance.resetAll());
      unawaited(_releaseGateway());
      if (!_signalingController.isClosed) {
        unawaited(_signalingController.close());
      }
    });
    return const ActiveCallState();
  }

  Future<CallSession> startCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
  }) async {
    if (_hasLiveActiveCall) {
      throw StateError('Already in an active call');
    }

    final repo = ref.read(callRepositoryProvider);
    final crypto = ref.read(callCryptoServiceProvider);

    final isCalleeBusy = await repo.hasActiveCallForUser(calleeId);
    if (isCalleeBusy) {
      throw Exception('User is busy in another call');
    }

    await _resetCallRuntimeState();
    _isCaller = true;
    _localKeyPair = crypto.generateKeyPair();

    final protocol = CallProtocol.defaultProtocol();
    final session = await repo.initiateCall(
      calleeId: calleeId,
      callType: callType,
      roomId: roomId,
      gAHash: _localKeyPair!.gAHashHex,
      protocol: protocol,
    );

    _debugCollector = CallDebugCollector(
      callId: session.id,
      role: 'caller',
      callType: callType,
      protocol: session.protocol ?? protocol,
    );
    _debugCollector!.recordEvent('initiated', {'has_g_a_hash': true});
    _debugCollector!.updateE2eState(dhStage: 'g_a_hash_sent');

    final peer = await repo.fetchPeerInfo(calleeId);
    final isVideo = callType == CallType.video;

    state = ActiveCallState(
      session: session,
      peer: peer,
      isConnecting: true,
      isSpeakerOn: isVideo,
      isLocalVideoEnabled: isVideo,
    );

    _startRingTimeout(session.id);
    _subscribeToSessionAndSignals(session.id);
    _prepareFuture = _prepareRtcGateway(session);

    return session;
  }

  Future<void> acknowledgeIncomingCall(CallSession session) async {
    if (_ackedCallIds.contains(session.id)) {
      return;
    }
    _ackedCallIds.add(session.id);

    if (_hasLiveActiveCall && state.session?.id != session.id) {
      await declineIncomingCall(session, reason: CallDiscardReason.busy);
      return;
    }

    try {
      await ref.read(callRepositoryProvider).acknowledgeCallReceived(session.id);
    } catch (e) {
      debugPrint('[CallController] acknowledgeIncomingCall notice: $e');
    }
  }

  Future<void> acceptIncomingCall(CallSession session) async {
    if (_hasLiveActiveCall && state.session?.id != session.id) {
      await declineIncomingCall(session, reason: CallDiscardReason.busy);
      return;
    }

    final repo = ref.read(callRepositoryProvider);
    final crypto = ref.read(callCryptoServiceProvider);

    await _resetCallRuntimeState();
    _isCaller = false;

    final protocol = session.protocol ?? CallProtocol.defaultProtocol();
    _debugCollector = CallDebugCollector(
      callId: session.id,
      role: 'callee',
      callType: session.callType,
      protocol: protocol,
    );
    if (session.receivedAt != null) {
      _debugCollector!.markReceivedAck(session.receivedAt);
    }

    final peer = await repo.fetchPeerInfo(session.callerId);
    final isVideo = session.callType == CallType.video;

    if (session.gAHash != null) {
      _localKeyPair = crypto.generateKeyPair();
      await repo.acceptCallWithKey(
        session.id,
        gB: _localKeyPair!.publicHex,
        protocol: protocol,
      );
      _debugCollector!.markAnswered();
      _debugCollector!.updateE2eState(dhStage: 'g_b_sent');
    } else {
      await repo.updateCallStatus(session.id, CallStatus.accepted);
      _debugCollector!.markAnswered();
      _debugCollector!.updateE2eState(
        dhStage: 'legacy_unencrypted',
        agoraEncryptionEnabled: false,
        encryptionMode: 'none',
      );
    }

    final updatedLocal = session.copyWith(
      status: CallStatus.accepted,
      answeredAt: DateTime.now().toUtc(),
      gB: _localKeyPair?.publicHex,
      protocol: protocol,
    );

    state = ActiveCallState(
      session: updatedLocal,
      peer: peer,
      isConnecting: true,
      isSpeakerOn: isVideo,
      isLocalVideoEnabled: isVideo,
    );

    _subscribeToSessionAndSignals(session.id);
    _prepareFuture = _prepareRtcGateway(updatedLocal);

    if (session.gAHash == null) {
      _dhCompleted = true;
      await _joinRtcWithMaterial(updatedLocal, null);
    } else if (updatedLocal.gA != null) {
      await _completeCalleeDh(updatedLocal);
    } else {
      _startHandshakeTimeout(session.id);
    }
  }

  Future<void> declineIncomingCall(
    Object sessionOrCallId, {
    CallDiscardReason reason = CallDiscardReason.hangup,
  }) async {
    final String callId;
    if (sessionOrCallId is CallSession) {
      callId = sessionOrCallId.id;
    } else if (sessionOrCallId is String) {
      callId = sessionOrCallId;
    } else {
      throw ArgumentError.value(
        sessionOrCallId,
        'sessionOrCallId',
        'Expected CallSession or String call ID',
      );
    }

    final status = reason == CallDiscardReason.missed
        ? CallStatus.missed
        : CallStatus.declined;

    await ref.read(callRepositoryProvider).discardCall(
          callId,
          status: status,
          reason: reason,
          durationSeconds: 0,
          needRating: false,
          needDebug: reason == CallDiscardReason.disconnect,
        );
  }

  Future<void> joinCallSession(String callId) async {
    if (state.session?.id == callId &&
        (_rtcJoined || state.isConnecting || state.isConnected)) {
      return;
    }

    final repo = ref.read(callRepositoryProvider);
    final currentUserId = _resolveCurrentUserId();

    state = state.copyWith(isConnecting: true, clearError: true);

    try {
      final session = await repo.getCallSession(callId);
      if (_disposed) return;
      if (session == null) {
        state = state.copyWith(
          isConnecting: false,
          errorMessage: 'Call not found',
        );
        return;
      }

      final peerId =
          session.callerId == currentUserId ? session.calleeId : session.callerId;
      final peer = await repo.fetchPeerInfo(peerId);
      if (_disposed) return;

      if (session.isTerminal) {
        state = state.copyWith(
          session: session,
          peer: peer,
          isConnecting: false,
          isConnected: false,
          lastDiscardReason: session.discardReason,
          awaitingPostCallRating: session.needRating,
        );
        return;
      }

      // If callee deep-linked directly into /call/:id (e.g. from push notification)
      // while the call is still ringing or awaiting callee's DH g_b, run full accept flow.
      final isCallee = session.callerId != currentUserId;
      if (isCallee &&
          (session.status == CallStatus.ringing ||
              (session.gAHash != null && session.gB == null))) {
        await acceptIncomingCall(session);
        return;
      }

      await _resetCallRuntimeState();
      _isCaller = session.callerId == currentUserId;
      _debugCollector = CallDebugCollector(
        callId: session.id,
        role: _isCaller ? 'caller' : 'callee',
        callType: session.callType,
        protocol: session.protocol ?? CallProtocol.defaultProtocol(),
      );

      final isVideo = session.callType == CallType.video;
      state = ActiveCallState(
        session: session,
        peer: peer,
        isConnecting: true,
        isSpeakerOn: isVideo,
        isLocalVideoEnabled: isVideo,
      );

      _subscribeToSessionAndSignals(session.id);
      _prepareFuture = _prepareRtcGateway(session);

      if (session.gAHash == null) {
        _dhCompleted = true;
        _debugCollector?.updateE2eState(
          dhStage: 'legacy_unencrypted',
          agoraEncryptionEnabled: false,
          encryptionMode: 'none',
        );
        await _joinRtcWithMaterial(session, null);
      }
    } catch (e) {
      debugPrint('[CallController] joinCallSession failed: $e');
      _debugCollector?.recordError(e.toString());
      if (!_disposed) {
        state = state.copyWith(
          isConnecting: false,
          errorMessage: e.toString(),
        );
      }
    }
  }

  Future<void> sendSignalingData(Uint8List data) async {
    final callId = state.session?.id;
    if (callId == null) {
      throw StateError('No active call session for signaling');
    }
    final payload = base64Encode(data);
    await ref.read(callRepositoryProvider).sendSignalingData(callId, payload);
    _debugCollector?.recordEvent(
      'signaling_sent',
      {'byte_length': data.length},
    );
  }

  Future<void> toggleMute() async {
    final next = !state.isMuted;
    await _rtcGateway?.setMicrophoneEnabled(!next);
    state = state.copyWith(isMuted: next);
  }

  Future<void> toggleSpeaker() async {
    if (!CallHardwareService.isMobile) return;
    final next = !state.isSpeakerOn;
    await _rtcGateway?.setSpeakerphoneOn(next);
    state = state.copyWith(isSpeakerOn: next);
    // Near-ear proximity screen-off applies ONLY on earpiece voice calls
    final isVideo = state.session?.callType == CallType.video;
    await CallHardwareService.instance.setProximityEnabled(!isVideo && !next);
  }

  Future<void> toggleCamera() async {
    final next = !state.isLocalVideoEnabled;
    if (next && CallHardwareService.isMobile) {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }
      if (!camStatus.isGranted) return;
    }
    await _rtcGateway?.setCameraEnabled(next);
    state = state.copyWith(isLocalVideoEnabled: next);
  }

  Future<void> toggleScreenShare() async {
    if (CallHardwareService.isMobile) return;
    final next = !state.isScreenSharing;
    await _rtcGateway?.setScreenShareEnabled(next);
    state = state.copyWith(isScreenSharing: next);
  }

  Future<void> switchCamera() async {
    if (!CallHardwareService.isMobile) return;
    await _rtcGateway?.switchCamera();
  }

  Future<void> endCall({
    CallDiscardReason reason = CallDiscardReason.hangup,
  }) async {
    if (_terminalHandled) {
      return;
    }
    _terminalHandled = true;
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _peerDropGraceTimer?.cancel();
    _peerDropGraceTimer = null;
    _reconnectTimeoutTimer?.cancel();
    _reconnectTimeoutTimer = null;

    final session = state.session;
    final callId = session?.id;
    final durationSeconds = _computeDurationSeconds(session, reason);
    final status = switch (reason) {
      CallDiscardReason.missed => CallStatus.missed,
      CallDiscardReason.busy => CallStatus.declined,
      CallDiscardReason.hangup || CallDiscardReason.disconnect => CallStatus.ended,
    };

    final wasConnected =
        _connectedAt != null || state.isConnected || durationSeconds > 0;
    final needRating = wasConnected &&
        reason != CallDiscardReason.missed &&
        reason != CallDiscardReason.busy;
    final needDebug = reason == CallDiscardReason.disconnect ||
        state.errorMessage != null ||
        session?.needDebug == true;

    _debugCollector?.markDiscarded(
      status: status,
      reason: reason,
      durationSeconds: durationSeconds,
    );

    _sessionSub?.cancel();
    _sessionSub = null;
    _signalSub?.cancel();
    _signalSub = null;
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(CallHardwareService.instance.resetAll());
    await _releaseGateway();

    if (callId != null) {
      try {
        await ref.read(callRepositoryProvider).discardCall(
              callId,
              status: status,
              reason: reason,
              durationSeconds: durationSeconds,
              needRating: needRating,
              needDebug: needDebug,
            );
      } catch (e) {
        debugPrint('[CallController] discardCall notice: $e');
      }
    }

    if (needDebug) {
      await uploadDebugLogs();
    }

    if (_disposed) return;

    final terminalSession = session?.copyWith(
      status: status,
      discardReason: reason,
      durationSeconds: durationSeconds,
      needRating: needRating,
      needDebug: needDebug,
      endedAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(
      session: terminalSession,
      isConnecting: false,
      isConnected: false,
      isReconnecting: false,
      isPeerReconnecting: false,
      isScreenSharing: false,
      connectionQuality: ConnectionQuality.unknown,
      clearRoom: true,
      clearRemoteParticipantId: true,
      clearConnectedAt: true,
      lastDiscardReason: reason,
      awaitingPostCallRating: needRating,
    );
  }

  Future<void> submitPostCallRating({
    required int rating,
    required List<String> problemTags,
    String? comment,
    bool userInitiative = false,
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'Rating must be between 1 and 5');
    }
    final callId = state.session?.id;
    final raterId = _resolveCurrentUserId();
    if (callId == null || raterId == null) {
      throw StateError('Missing call session or authenticated user for rating');
    }

    state = state.copyWith(isSubmittingRating: true, clearError: true);
    try {
      final repo = ref.read(callRepositoryProvider);
      await repo.submitCallRating(
        CallRating(
          callId: callId,
          raterId: raterId,
          rating: rating,
          problemTags: problemTags,
          comment: comment,
          userInitiative: userInitiative,
        ),
      );
      if ((problemTags.isNotEmpty || rating <= 3) && !state.debugUploaded) {
        await uploadDebugLogs();
      }
      await dismissPostCallSummary();
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(
          isSubmittingRating: false,
          errorMessage: e.toString(),
        );
      }
      rethrow;
    }
  }

  Future<void> dismissPostCallSummary() async {
    await _resetCallRuntimeState();
    if (!_disposed) {
      state = const ActiveCallState();
    }
  }

  Future<void> uploadDebugLogs() async {
    final callId = state.session?.id;
    final collector = _debugCollector;
    if (callId == null || collector == null || state.debugUploaded) {
      return;
    }
    try {
      await ref.read(callRepositoryProvider).uploadCallDebugLog(
            callId: callId,
            debugData: collector.toRedactedJson(),
          );
      if (!_disposed) {
        state = state.copyWith(debugUploaded: true);
      }
    } catch (e) {
      debugPrint('[CallController] uploadDebugLogs notice: $e');
    }
  }


  void _startRingTimeout(String callId);
  void _startHandshakeTimeout(String callId);
  void _subscribeToSessionAndSignals(String callId);
  Future<void> _completeCalleeDh(CallSession updated);
  Future<void> _prepareRtcGateway(CallSession session);
  Future<void> _joinRtcWithMaterial(
    CallSession session,
    E2eKeyMaterial? material,
  );
  Future<void> _handleRemoteTerminal(CallSession updated);
  Future<void> _releaseGateway();
  Future<void> _resetCallRuntimeState();
  int _computeDurationSeconds(CallSession? session, CallDiscardReason reason);
}

class CallController extends _CallControllerBase
    with _CallCryptoSignalingPart, _CallRtcLifecyclePart {}

final callControllerProvider =
    NotifierProvider<CallController, ActiveCallState>(CallController.new);

final incomingCallProvider = StreamProvider<CallSession?>((ref) {
  final auth = ref.watch(authProvider);
  final userId = auth.user?.id;
  if (userId == null || auth.accessLevel != AccessLevel.member) {
    return Stream.value(null);
  }
  return ref.watch(callRepositoryProvider).watchIncomingCalls(userId);
});

/// Cached peer profile lookup for call overlays (avoids repeated DB queries on rebuild).
final callPeerInfoProvider =
    FutureProvider.family<CallPeerInfo, String>((ref, userId) {
  return ref.watch(callRepositoryProvider).fetchPeerInfo(userId);
});
