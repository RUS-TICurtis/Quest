import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';
import 'package:quest/features/interaction/calls/data/call_crypto_service.dart';
import 'package:quest/features/interaction/calls/data/call_debug_collector.dart';
import 'package:quest/features/interaction/calls/data/call_log_repository.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';
import 'package:quest/features/interaction/calls/data/call_rtc_gateway.dart';

export 'package:quest/features/interaction/calls/data/active_call_state.dart';
export 'package:quest/features/interaction/calls/data/call_rtc_gateway.dart';

part 'parts/call_crypto_signaling_part.dart';
part 'parts/call_media_actions_part.dart';
part 'parts/call_rtc_lifecycle_part.dart';

Future<bool> _defaultCallPermissionChecker(bool isVideo) async {
  if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
    return true;
  }
  final requests = <Permission>[
    Permission.microphone,
    if (isVideo) Permission.camera,
    if (Platform.isAndroid) Permission.bluetoothConnect,
  ];
  final perms = await requests.request();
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
  StreamSubscription<CallAudioRoute>? _audioRouteSub;
  StreamSubscription<CallAudioFocusEvent>? _audioFocusSub;
  StreamSubscription<CallTelecomEvent>? _telecomSub;
  StreamSubscription<bool>? _osPipSub;
  final StreamController<Uint8List> _signalingController =
      StreamController<Uint8List>.broadcast();
  final Set<String> _seenSignalIds = <String>{};
  final Set<String> _ackedCallIds = <String>{};
  final Map<String, E2eKeyMaterial> _activeKeyMaterialByCallId =
      <String, E2eKeyMaterial>{};

  Timer? _ringTimeoutTimer;
  Timer? _peerDropGraceTimer;
  Timer? _reconnectTimeoutTimer;
  Timer? _heartbeatTimer;
  DhKeyPair? _localKeyPair;
  bool _isCaller = false;
  bool _dhCompleted = false;
  bool _rtcJoined = false;
  bool _terminalHandled = false;
  bool _disposed = false;
  bool _hadQualityDegradation = false;
  bool _mutedBeforeSystemHold = false;
  Future<void>? _prepareFuture;
  RtcCallCredentials? _pendingCredentials;
  CallDebugCollector? _debugCollector;
  DateTime? _connectedAt;

  Stream<Uint8List> get signalingDataStream => _signalingController.stream;

  CallDebugCollector? get debugCollector => _debugCollector;

  bool get _hasLiveActiveCall {
    final current = state.session;
    return current != null &&
        !current.isTerminal &&
        state.phase != CallPhase.idle &&
        state.phase != CallPhase.ended &&
        !state.awaitingPostCallRating;
  }

  String? _resolveCurrentUserId() {
    return ref.read(callCurrentUserIdProvider) ??
        ref.read(callRepositoryProvider).currentUserId;
  }

  @override
  ActiveCallState build() {
    _disposed = false;
    _bindHardwareEventStreams();
    ref.onDispose(() {
      _disposed = true;
      _cancelTimers();
      _sessionSub?.cancel();
      _sessionSub = null;
      _signalSub?.cancel();
      _signalSub = null;
      _audioRouteSub?.cancel();
      _audioRouteSub = null;
      _audioFocusSub?.cancel();
      _audioFocusSub = null;
      _telecomSub?.cancel();
      _telecomSub = null;
      _osPipSub?.cancel();
      _osPipSub = null;
      _activeKeyMaterialByCallId.clear();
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
      unawaited(CallHardwareService.instance.playTone(CallCueTone.busy));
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
    final routes = await CallHardwareService.instance.getAvailableAudioRoutes();
    final defaultRoute = _pickInitialAudioRoute(isVideo: isVideo, routes: routes);

    state = ActiveCallState(
      phase: CallPhase.outgoingRinging,
      session: session,
      peer: peer,
      activeAudioRoute: defaultRoute,
      availableAudioRoutes: routes,
      isLocalVideoEnabled: isVideo,
    );

    unawaited(
      CallHardwareService.instance.reportOutgoingCall(
        callId: session.id,
        peerName: peer.displayName,
        isVideo: isVideo,
      ),
    );
    unawaited(CallHardwareService.instance.playTone(CallCueTone.ringback));
    unawaited(_syncHardwareState());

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

    final current = state.session;
    final currentUserId = _resolveCurrentUserId();

    // Deterministic glare tie-breaker when two users call each other simultaneously
    if (state.phase == CallPhase.outgoingRinging &&
        current != null &&
        current.calleeId == session.callerId &&
        currentUserId != null) {
      if (currentUserId.compareTo(session.callerId) > 0) {
        // Yield our outgoing call and seamlessly accept the peer's call
        final outgoingId = current.id;
        unawaited(
          ref.read(callRepositoryProvider).discardCall(
                outgoingId,
                status: CallStatus.ended,
                reason: CallDiscardReason.hangup,
              ),
        );
        await acceptIncomingCall(session);
        return;
      }
      // Lower UUID keeps its outgoing call; peer will yield and accept ours
      return;
    }

    if (_hasLiveActiveCall && current?.id != session.id) {
      await declineIncomingCall(session, reason: CallDiscardReason.busy);
      return;
    }

    try {
      await ref.read(callRepositoryProvider).acknowledgeCallReceived(session.id);
    } catch (e) {
      debugPrint('[CallController] acknowledgeIncomingCall notice: $e');
    }
  }

  void silenceIncomingRing() {
    unawaited(CallHardwareService.instance.silenceRingtone());
    if (!_disposed && state.phase == CallPhase.incomingRinging) {
      state = state.copyWith(phase: CallPhase.incomingSilenced);
    }
  }

  Future<void> acceptIncomingCall(CallSession session) async {
    if (_hasLiveActiveCall &&
        state.session?.id != session.id &&
        !state.isIncomingRinging) {
      await declineIncomingCall(session, reason: CallDiscardReason.busy);
      return;
    }

    final repo = ref.read(callRepositoryProvider);
    final crypto = ref.read(callCryptoServiceProvider);

    unawaited(CallHardwareService.instance.silenceRingtone());
    unawaited(AppNotificationService().cancelCallNotification());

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
      final result = await repo.acceptCallWithKey(
        session.id,
        gB: _localKeyPair!.publicHex,
        protocol: protocol,
      );
      if (result.outcome == AcceptCallOutcome.alreadyAnsweredElsewhere) {
        if (!_disposed) {
          state = const ActiveCallState(
            phase: CallPhase.ended,
            errorMessage: 'Call answered on another device',
          );
        }
        return;
      }
      if (result.outcome != AcceptCallOutcome.accepted) {
        if (!_disposed) {
          state = const ActiveCallState(
            phase: CallPhase.ended,
            errorMessage: 'Call is no longer active',
          );
        }
        return;
      }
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

    final routes = await CallHardwareService.instance.getAvailableAudioRoutes();
    final defaultRoute = _pickInitialAudioRoute(isVideo: isVideo, routes: routes);

    state = ActiveCallState(
      phase: CallPhase.connecting,
      session: updatedLocal,
      peer: peer,
      activeAudioRoute: defaultRoute,
      availableAudioRoutes: routes,
      isLocalVideoEnabled: isVideo,
    );
    unawaited(_syncHardwareState());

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
  });

  Future<void> joinCallSession(
    String callId, {
    CallLaunchAction action = CallLaunchAction.inspect,
  }) async {
    if (action == CallLaunchAction.decline) {
      await declineIncomingCall(callId);
      return;
    }

    if (state.session?.id == callId &&
        (_rtcJoined ||
            state.phase == CallPhase.connecting ||
            state.phase == CallPhase.connected ||
            state.phase == CallPhase.outgoingRinging)) {
      if (state.isMinimized && !_disposed) {
        state = state.copyWith(isMinimized: false);
      }
      return;
    }

    final repo = ref.read(callRepositoryProvider);
    final currentUserId = _resolveCurrentUserId();

    state = state.copyWith(phase: CallPhase.connecting, clearError: true);

    try {
      final session = await repo.getCallSession(callId);
      if (_disposed) return;
      if (session == null) {
        state = state.copyWith(
          phase: CallPhase.ended,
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
          phase: CallPhase.ended,
          session: session,
          peer: peer,
          lastDiscardReason: session.discardReason,
          awaitingPostCallRating: false,
        );
        return;
      }

      final isCallee = session.callerId != currentUserId;
      if (isCallee && session.status == CallStatus.ringing) {
        if (action == CallLaunchAction.accept) {
          await acceptIncomingCall(session);
          return;
        }
        // Inspecting an incoming call (e.g. notification body tap) MUST show
        // the incoming call UI and NEVER auto-answer.
        await _resetCallRuntimeState();
        _isCaller = false;
        state = ActiveCallState(
          phase: CallPhase.incomingRinging,
          session: session,
          peer: peer,
          isLocalVideoEnabled: session.callType == CallType.video,
        );
        _subscribeToSessionAndSignals(session.id);
        _startCalleeRingTimeout(session.id);
        unawaited(acknowledgeIncomingCall(session));
        unawaited(
          CallHardwareService.instance
              .setSideKeyInterceptMode(CallSideKeyMode.ringing),
        );
        return;
      }

      // Rejoin guard for already-accepted E2EE calls
      final cachedMaterial = _activeKeyMaterialByCallId[session.id];
      if (session.gAHash != null && cachedMaterial == null) {
        state = ActiveCallState(
          phase: CallPhase.ended,
          session: session,
          peer: peer,
          errorMessage: 'This encrypted call is active on another device',
        );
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
      final routes = await CallHardwareService.instance.getAvailableAudioRoutes();
      final defaultRoute =
          _pickInitialAudioRoute(isVideo: isVideo, routes: routes);

      state = ActiveCallState(
        phase: CallPhase.connecting,
        session: session,
        peer: peer,
        activeAudioRoute: defaultRoute,
        availableAudioRoutes: routes,
        isLocalVideoEnabled: isVideo,
        emojiFingerprint: cachedMaterial?.emojiFingerprint ?? const [],
        keyFingerprint: cachedMaterial?.keyFingerprint,
        isE2eVerified: cachedMaterial != null,
      );

      _subscribeToSessionAndSignals(session.id);
      _prepareFuture = _prepareRtcGateway(session);

      _dhCompleted = true;
      await _joinRtcWithMaterial(session, cachedMaterial);
    } catch (e) {
      debugPrint('[CallController] joinCallSession failed: $e');
      _debugCollector?.recordError(e.toString());
      if (!_disposed) {
        state = state.copyWith(
          phase: CallPhase.ended,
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

  bool _shouldSampleRating({
    required String? callId,
    required bool wasConnected,
    required CallDiscardReason reason,
  }) {
    if (!wasConnected ||
        reason == CallDiscardReason.missed ||
        reason == CallDiscardReason.busy) {
      return false;
    }
    if (_hadQualityDegradation || reason == CallDiscardReason.disconnect) {
      return true;
    }
    if (callId == null || callId.isEmpty) return false;
    return callId.hashCode.abs() % 5 == 0; // ~20% sampling like Telegram
  }

  CallAudioRoute _pickInitialAudioRoute({
    required bool isVideo,
    required List<CallAudioRouteInfo> routes,
  }) {
    if (routes.any((r) => r.route == CallAudioRoute.bluetooth)) {
      return CallAudioRoute.bluetooth;
    }
    if (routes.any((r) => r.route == CallAudioRoute.wiredHeadset)) {
      return CallAudioRoute.wiredHeadset;
    }
    return isVideo ? CallAudioRoute.speaker : CallAudioRoute.earpiece;
  }

  Future<void> _sendControlSignal(Map<String, dynamic> payload) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
      await sendSignalingData(bytes);
    } catch (e) {
      debugPrint('[CallController] control signal notice: $e');
    }
  }

  void _cancelTimers() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _peerDropGraceTimer?.cancel();
    _peerDropGraceTimer = null;
    _reconnectTimeoutTimer?.cancel();
    _reconnectTimeoutTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _bindHardwareEventStreams();
  Future<void> toggleMute();
  Future<void> setAudioRoute(CallAudioRoute route);
  Future<void> toggleSpeaker();
  Future<void> refreshAudioRoutes();
  Future<void> toggleCamera();
  Future<void> requestVideoUpgrade();
  Future<void> acceptVideoUpgrade();
  Future<void> declineVideoUpgrade();
  Future<void> downgradeToVoice();
  Future<void> toggleScreenShare();
  Future<void> switchCamera();
  void setMinimized(bool minimized);
  void setOsPipActive(bool inPip);
  Future<void> endCall({CallDiscardReason reason = CallDiscardReason.hangup});
  Future<void> submitPostCallRating({
    required int rating,
    required List<String> problemTags,
    String? comment,
    bool userInitiative = false,
  });
  Future<void> dismissPostCallSummary();
  Future<void> uploadDebugLogs();

  void _startRingTimeout(String callId);
  void _startCalleeRingTimeout(String callId);
  void _startHandshakeTimeout(String callId);
  void _subscribeToSessionAndSignals(String callId);
  Future<void> _completeCalleeDh(CallSession updated);
  Future<void> _prepareRtcGateway(CallSession session);
  Future<void> _joinRtcWithMaterial(
    CallSession session,
    E2eKeyMaterial? material,
  );
  Future<void> _syncHardwareState();
  Future<void> _handleRemoteTerminal(CallSession updated);
  Future<void> _releaseGateway();
  Future<void> _resetCallRuntimeState();
  int _computeDurationSeconds(CallSession? session, CallDiscardReason reason);
}

class CallController extends _CallControllerBase
    with _CallCryptoSignalingPart, _CallMediaActionsPart, _CallRtcLifecyclePart {}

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
