import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/data/call_crypto_service.dart';
import 'package:quest/features/interaction/calls/data/call_debug_collector.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';

abstract interface class CallRtcGateway {
  RtcEngine? get rawEngine;

  Future<void> initialize({
    required String appId,
    required RtcEngineEventHandler eventHandler,
  });

  Future<void> enableEncryption({
    required bool enabled,
    required EncryptionConfig config,
  });

  Future<void> enableAudio();

  Future<void> setEnableSpeakerphone(bool enabled);

  Future<void> enableVideo();

  Future<void> startPreview();

  Future<void> joinChannel({
    required String token,
    required String channelId,
    required int uid,
    required ChannelMediaOptions options,
  });

  Future<void> muteLocalAudioStream(bool muted);

  Future<void> enableLocalVideo(bool enabled);

  Future<void> switchCamera();

  Future<void> renewToken(String token);

  Future<void> leaveChannel();

  Future<void> release();
}

class AgoraCallRtcGateway implements CallRtcGateway {
  RtcEngine? _engine;
  RtcEngineEventHandler? _handler;

  @override
  RtcEngine? get rawEngine => _engine;

  @override
  Future<void> initialize({
    required String appId,
    required RtcEngineEventHandler eventHandler,
  }) async {
    final engine = createAgoraRtcEngine();
    await engine.initialize(
      RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );
    engine.registerEventHandler(eventHandler);
    _engine = engine;
    _handler = eventHandler;
  }

  @override
  Future<void> enableEncryption({
    required bool enabled,
    required EncryptionConfig config,
  }) async {
    await _engine?.enableEncryption(enabled: enabled, config: config);
  }

  @override
  Future<void> enableAudio() async {
    await _engine?.enableAudio();
  }

  @override
  Future<void> setEnableSpeakerphone(bool enabled) async {
    await _engine?.setEnableSpeakerphone(enabled);
  }

  @override
  Future<void> enableVideo() async {
    await _engine?.enableVideo();
  }

  @override
  Future<void> startPreview() async {
    await _engine?.startPreview();
  }

  @override
  Future<void> joinChannel({
    required String token,
    required String channelId,
    required int uid,
    required ChannelMediaOptions options,
  }) async {
    await _engine?.joinChannel(
      token: token,
      channelId: channelId,
      uid: uid,
      options: options,
    );
  }

  @override
  Future<void> muteLocalAudioStream(bool muted) async {
    await _engine?.muteLocalAudioStream(muted);
  }

  @override
  Future<void> enableLocalVideo(bool enabled) async {
    await _engine?.enableLocalVideo(enabled);
  }

  @override
  Future<void> switchCamera() async {
    await _engine?.switchCamera();
  }

  @override
  Future<void> renewToken(String token) async {
    await _engine?.renewToken(token);
  }

  @override
  Future<void> leaveChannel() async {
    await _engine?.leaveChannel();
  }

  @override
  Future<void> release() async {
    final engine = _engine;
    _engine = null;
    if (engine != null) {
      if (_handler != null) {
        engine.unregisterEventHandler(_handler!);
        _handler = null;
      }
      await engine.leaveChannel();
      await engine.release();
    }
  }
}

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
  return () => AgoraCallRtcGateway();
});

class ActiveCallState {
  final CallSession? session;
  final CallPeerInfo? peer;
  final RtcEngine? engine;
  final int? remoteUid;
  final bool isConnecting;
  final bool isConnected;
  final bool isMuted;
  final bool isSpeakerOn;
  final bool isLocalVideoEnabled;
  final bool isRemoteVideoEnabled;
  final String? errorMessage;
  final List<String> emojiFingerprint;
  final bool isE2eVerified;
  final String? keyFingerprint;
  final bool awaitingPostCallRating;
  final bool isSubmittingRating;
  final bool debugUploaded;
  final CallDiscardReason? lastDiscardReason;

  const ActiveCallState({
    this.session,
    this.peer,
    this.engine,
    this.remoteUid,
    this.isConnecting = false,
    this.isConnected = false,
    this.isMuted = false,
    this.isSpeakerOn = true,
    this.isLocalVideoEnabled = false,
    this.isRemoteVideoEnabled = false,
    this.errorMessage,
    this.emojiFingerprint = const [],
    this.isE2eVerified = false,
    this.keyFingerprint,
    this.awaitingPostCallRating = false,
    this.isSubmittingRating = false,
    this.debugUploaded = false,
    this.lastDiscardReason,
  });

  ActiveCallState copyWith({
    CallSession? session,
    bool clearSession = false,
    CallPeerInfo? peer,
    RtcEngine? engine,
    bool clearEngine = false,
    int? remoteUid,
    bool clearRemoteUid = false,
    bool? isConnecting,
    bool? isConnected,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isLocalVideoEnabled,
    bool? isRemoteVideoEnabled,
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
  }) {
    return ActiveCallState(
      session: clearSession ? null : (session ?? this.session),
      peer: peer ?? this.peer,
      engine: clearEngine ? null : (engine ?? this.engine),
      remoteUid: clearRemoteUid ? null : (remoteUid ?? this.remoteUid),
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isLocalVideoEnabled: isLocalVideoEnabled ?? this.isLocalVideoEnabled,
      isRemoteVideoEnabled: isRemoteVideoEnabled ?? this.isRemoteVideoEnabled,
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
    );
  }
}

class CallController extends Notifier<ActiveCallState> {
  CallRtcGateway? _rtcGateway;
  StreamSubscription<CallSession?>? _sessionSub;
  StreamSubscription<List<CallSignal>>? _signalSub;
  final StreamController<Uint8List> _signalingController =
      StreamController<Uint8List>.broadcast();
  final Set<String> _seenSignalIds = <String>{};
  final Set<String> _ackedCallIds = <String>{};

  Timer? _ringTimeoutTimer;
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
      _sessionSub?.cancel();
      _sessionSub = null;
      _signalSub?.cancel();
      _signalSub = null;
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
    await _rtcGateway?.muteLocalAudioStream(next);
    state = state.copyWith(isMuted: next);
  }

  Future<void> toggleSpeaker() async {
    final next = !state.isSpeakerOn;
    await _rtcGateway?.setEnableSpeakerphone(next);
    state = state.copyWith(isSpeakerOn: next);
  }

  Future<void> toggleCamera() async {
    final next = !state.isLocalVideoEnabled;
    await _rtcGateway?.enableLocalVideo(next);
    state = state.copyWith(isLocalVideoEnabled: next);
  }

  Future<void> switchCamera() async {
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
      clearEngine: true,
      clearRemoteUid: true,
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

  void _startRingTimeout(String callId) {
    _ringTimeoutTimer?.cancel();
    final timeout = ref.read(callRingTimeoutProvider);
    _ringTimeoutTimer = Timer(timeout, () {
      if (_disposed || _terminalHandled) return;
      final current = state.session;
      if (current != null &&
          current.id == callId &&
          current.status == CallStatus.ringing) {
        unawaited(endCall(reason: CallDiscardReason.missed));
      }
    });
  }

  void _subscribeToSessionAndSignals(String callId) {
    final repo = ref.read(callRepositoryProvider);

    _sessionSub?.cancel();
    _sessionSub = repo.watchCallSession(callId).listen((updated) {
      if (updated == null || _disposed) return;
      unawaited(_handleSessionUpdate(updated));
    });

    _signalSub?.cancel();
    _signalSub = repo.watchSignalingData(callId).listen((signals) {
      if (_disposed) return;
      final currentUserId = _resolveCurrentUserId();
      for (final signal in signals) {
        if (_seenSignalIds.contains(signal.id)) continue;
        _seenSignalIds.add(signal.id);
        if (currentUserId != null && signal.senderId == currentUserId) {
          continue;
        }
        Uint8List decoded;
        try {
          decoded = Uint8List.fromList(base64Decode(signal.payload));
        } catch (_) {
          decoded = Uint8List.fromList(utf8.encode(signal.payload));
        }
        _debugCollector?.recordEvent(
          'signaling_received',
          {'byte_length': decoded.length},
        );
        if (!_signalingController.isClosed) {
          _signalingController.add(decoded);
        }
      }
    });
  }

  Future<void> _handleSessionUpdate(CallSession updated) async {
    final prev = state.session;
    if (!_disposed) {
      state = state.copyWith(session: updated);
    }

    if (updated.receivedAt != null && prev?.receivedAt == null) {
      _debugCollector?.markReceivedAck(updated.receivedAt);
    }

    if (updated.isTerminal) {
      await _handleRemoteTerminal(updated);
      return;
    }

    if (updated.status == CallStatus.accepted) {
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      _debugCollector?.markAnswered(updated.answeredAt);

      if (_isCaller && !_dhCompleted) {
        if (updated.gB != null && _localKeyPair != null) {
          await _completeCallerDh(updated);
        } else if (updated.gB == null && updated.gAHash == null) {
          _dhCompleted = true;
          await _joinRtcWithMaterial(updated, null);
        }
      } else if (!_isCaller && !_dhCompleted && updated.gA != null) {
        await _completeCalleeDh(updated);
      }
    }
  }

  Future<void> _completeCallerDh(CallSession updated) async {
    if (_dhCompleted || _localKeyPair == null || updated.gB == null) return;
    _dhCompleted = true;

    final crypto = ref.read(callCryptoServiceProvider);
    final repo = ref.read(callRepositoryProvider);

    try {
      final gBBytes = crypto.hexToBytes(updated.gB!);
      if (!crypto.validatePeerPublicKeyBytes(gBBytes)) {
        await _abortForSecurityFailure(
          updated,
          'Peer DH public key g_b failed range validation',
        );
        return;
      }

      final material = crypto.deriveCallMaterial(
        privateExponent: _localKeyPair!.privateExponent,
        peerPublicBytes: gBBytes,
        gABytes: _localKeyPair!.publicBytes256,
        callId: updated.id,
      );

      _debugCollector?.updateE2eState(
        dhStage: 'verified',
        keyFingerprint: material.keyFingerprint,
        emojiCount: material.emojiFingerprint.length,
        isE2eVerified: true,
      );
      _debugCollector?.recordEvent('dh_verified', {
        'key_fingerprint': material.keyFingerprint,
        'emoji_count': material.emojiFingerprint.length,
      });

      await repo.confirmCallWithKey(
        updated.id,
        gA: _localKeyPair!.publicHex,
        keyFingerprint: material.keyFingerprint,
      );

      if (_disposed) return;
      final confirmedSession = updated.copyWith(
        gA: _localKeyPair!.publicHex,
        keyFingerprint: material.keyFingerprint,
      );
      state = state.copyWith(
        session: confirmedSession,
        emojiFingerprint: material.emojiFingerprint,
        keyFingerprint: material.keyFingerprint,
        isE2eVerified: true,
      );

      await _joinRtcWithMaterial(confirmedSession, material);
    } catch (e) {
      await _abortForSecurityFailure(updated, 'Caller DH exchange failed: $e');
    }
  }

  Future<void> _completeCalleeDh(CallSession updated) async {
    if (_dhCompleted || _localKeyPair == null || updated.gA == null) return;
    _dhCompleted = true;

    final crypto = ref.read(callCryptoServiceProvider);

    try {
      final gABytes = crypto.hexToBytes(updated.gA!);
      final expectedHash = updated.gAHash;
      if (expectedHash == null || !crypto.verifyGAHash(gABytes, expectedHash)) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: g_a hash mismatch',
        );
        return;
      }

      if (!crypto.validatePeerPublicKeyBytes(gABytes)) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: g_a out of safe DH bounds',
        );
        return;
      }

      final material = crypto.deriveCallMaterial(
        privateExponent: _localKeyPair!.privateExponent,
        peerPublicBytes: gABytes,
        gABytes: gABytes,
        callId: updated.id,
      );

      if (updated.keyFingerprint != null &&
          updated.keyFingerprint != material.keyFingerprint) {
        await _abortForSecurityFailure(
          updated,
          'Security verification failed: key fingerprint mismatch',
        );
        return;
      }

      _debugCollector?.updateE2eState(
        dhStage: 'verified',
        keyFingerprint: material.keyFingerprint,
        emojiCount: material.emojiFingerprint.length,
        isE2eVerified: true,
      );
      _debugCollector?.recordEvent('dh_verified', {
        'key_fingerprint': material.keyFingerprint,
        'emoji_count': material.emojiFingerprint.length,
      });

      if (_disposed) return;
      state = state.copyWith(
        session: updated,
        emojiFingerprint: material.emojiFingerprint,
        keyFingerprint: material.keyFingerprint,
        isE2eVerified: true,
      );

      await _joinRtcWithMaterial(updated, material);
    } catch (e) {
      await _abortForSecurityFailure(updated, 'Callee DH verification failed: $e');
    }
  }

  Future<void> _abortForSecurityFailure(
    CallSession session,
    String reasonMessage,
  ) async {
    _debugCollector?.updateE2eState(
      dhStage: 'mitm_aborted',
      isE2eVerified: false,
    );
    _debugCollector?.recordEvent('mitm_abort', {'reason': reasonMessage});
    _debugCollector?.recordError(reasonMessage);
    if (!_disposed) {
      state = state.copyWith(
        isE2eVerified: false,
        errorMessage: reasonMessage,
      );
    }
    await endCall(reason: CallDiscardReason.disconnect);
  }

  Future<void> _prepareRtcGateway(CallSession session) async {
    try {
      final isVideo = session.callType == CallType.video;
      final checkPerms = ref.read(callPermissionCheckerProvider);
      final granted = await checkPerms(isVideo);
      if (!granted) {
        throw Exception('Microphone permission is required for calls');
      }

      final creds = await ref
          .read(callRepositoryProvider)
          .fetchRtcCredentials(session.id, channelId: session.channelId);
      if (_disposed || _terminalHandled) return;

      // Degrade gracefully to audio-only if camera permission was denied on mobile
      bool effectiveVideo = isVideo;
      if (isVideo && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        try {
          final camStatus = await Permission.camera.status;
          if (!camStatus.isGranted) {
            effectiveVideo = false;
            if (!_disposed) {
              state = state.copyWith(isLocalVideoEnabled: false);
            }
          }
        } catch (_) {}
      }

      await _releaseGateway();
      final gateway = ref.read(callRtcGatewayProvider)();
      await gateway.initialize(
        appId: creds.appId,
        eventHandler: RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (_disposed) return;
            _debugCollector?.markRtcLocalJoined(connection.localUid ?? creds.uid);
            state = state.copyWith(isConnecting: false, isConnected: true);
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            if (_disposed) return;
            _connectedAt ??= DateTime.now();
            _debugCollector?.markRtcRemoteJoined(remoteUid);
            state = state.copyWith(
              remoteUid: remoteUid,
              isRemoteVideoEnabled: isVideo,
            );
          },
          onUserOffline: (connection, remoteUid, reason) {
            if (_disposed) return;
            state = state.copyWith(
              clearRemoteUid: true,
              isRemoteVideoEnabled: false,
            );
            if (reason == UserOfflineReasonType.userOfflineQuit) {
              unawaited(endCall(reason: CallDiscardReason.hangup));
            } else if (reason == UserOfflineReasonType.userOfflineDropped) {
              unawaited(endCall(reason: CallDiscardReason.disconnect));
            }
          },
          onConnectionLost: (connection) {
            if (_disposed) return;
            _debugCollector?.incrementConnectionLost();
            state = state.copyWith(
              isConnected: false,
              errorMessage: 'Connection lost. Reconnecting...',
            );
          },
          onRejoinChannelSuccess: (connection, elapsed) {
            if (_disposed) return;
            _debugCollector?.incrementReconnect();
            state = state.copyWith(
              isConnected: true,
              clearError: true,
            );
          },
          onRemoteVideoStateChanged:
              (connection, remoteUid, remoteState, reason, elapsed) {
            if (_disposed) return;
            final active =
                remoteState == RemoteVideoState.remoteVideoStateStarting ||
                    remoteState == RemoteVideoState.remoteVideoStateDecoding;
            state = state.copyWith(isRemoteVideoEnabled: active);
          },
          onEncryptionError: (connection, errorType) {
            if (_disposed) return;
            _debugCollector?.incrementEncryptionError(
              errorCode: errorType.value(),
            );
            _debugCollector?.recordError('Encryption error: ${errorType.name}');
            state = state.copyWith(
              errorMessage: 'Media encryption error (${errorType.name})',
            );
          },
          onTokenPrivilegeWillExpire: (connection, token) {
            if (_disposed || _terminalHandled) return;
            unawaited(() async {
              try {
                final fresh = await ref
                    .read(callRepositoryProvider)
                    .fetchRtcCredentials(
                      session.id,
                      channelId: session.channelId,
                    );
                if (!_disposed && fresh.token.isNotEmpty) {
                  await _rtcGateway?.renewToken(fresh.token);
                }
              } catch (e) {
                debugPrint('[CallController] Token renewal failed: $e');
              }
            }());
          },
          onError: (err, msg) {
            debugPrint('[CallController] Agora error $err: $msg');
            _debugCollector?.recordError(msg, code: err.value());
          },
        ),
      );

      await gateway.enableAudio();
      await gateway.setEnableSpeakerphone(effectiveVideo);
      if (effectiveVideo) {
        await gateway.enableVideo();
        await gateway.startPreview();
      }

      if (_disposed || _terminalHandled) {
        await gateway.release();
        return;
      }

      _rtcGateway = gateway;
      _pendingCredentials = creds;
      state = state.copyWith(engine: gateway.rawEngine);
    } catch (e) {
      debugPrint('[CallController] _prepareRtcGateway failed: $e');
      _debugCollector?.recordError(e.toString());
      if (!_disposed) {
        state = state.copyWith(
          isConnecting: false,
          errorMessage: e.toString(),
        );
      }
    }
  }

  Future<void> _joinRtcWithMaterial(
    CallSession session,
    E2eKeyMaterial? material,
  ) async {
    if (_prepareFuture != null) {
      await _prepareFuture;
    }
    if (_disposed || _terminalHandled || _rtcJoined) return;

    final gateway = _rtcGateway;
    final creds = _pendingCredentials;
    if (gateway == null || creds == null) {
      return;
    }

    if (material != null) {
      await gateway.enableEncryption(
        enabled: true,
        config: EncryptionConfig(
          encryptionMode: EncryptionMode.aes256Gcm2,
          encryptionKey: material.agoraEncryptionKey,
          encryptionKdfSalt: material.agoraEncryptionSalt,
          datastreamEncryptionEnabled: true,
        ),
      );
      _debugCollector?.updateE2eState(
        agoraEncryptionEnabled: true,
        encryptionMode: 'aes256Gcm2',
      );
      _debugCollector?.recordEvent('agora_encryption_enabled', {
        'encryption_mode': 'aes256Gcm2',
        'agora_encryption_enabled': true,
      });
    }

    final isVideo = session.callType == CallType.video;
    await gateway.joinChannel(
      token: creds.token,
      channelId: creds.channelId,
      uid: creds.uid,
      options: ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileCommunication,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishMicrophoneTrack: true,
        publishCameraTrack: isVideo,
        autoSubscribeAudio: true,
        autoSubscribeVideo: isVideo,
      ),
    );
    _rtcJoined = true;

    if (!_disposed) {
      state = state.copyWith(
        engine: gateway.rawEngine,
        isConnecting: false,
        isConnected: true,
        isMuted: false,
        isSpeakerOn: isVideo,
        isLocalVideoEnabled: isVideo,
      );
    }
  }

  Future<void> _handleRemoteTerminal(CallSession updated) async {
    if (_terminalHandled) return;
    _terminalHandled = true;
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    final inferredReason = updated.discardReason ??
        (updated.status == CallStatus.missed
            ? CallDiscardReason.missed
            : updated.status == CallStatus.declined
                ? CallDiscardReason.hangup
                : CallDiscardReason.hangup);

    final computedDuration = updated.durationSeconds > 0
        ? updated.durationSeconds
        : _computeDurationSeconds(updated, inferredReason);

    final shouldRate = updated.needRating ||
        ((_connectedAt != null || state.isConnected || computedDuration > 0) &&
            inferredReason != CallDiscardReason.missed &&
            inferredReason != CallDiscardReason.busy);

    _debugCollector?.markDiscarded(
      status: updated.status,
      reason: inferredReason,
      durationSeconds: computedDuration,
    );

    _sessionSub?.cancel();
    _sessionSub = null;
    _signalSub?.cancel();
    _signalSub = null;
    await _releaseGateway();

    if (updated.needDebug ||
        inferredReason == CallDiscardReason.disconnect ||
        state.errorMessage != null) {
      await uploadDebugLogs();
    }

    if (!_disposed) {
      state = state.copyWith(
        session: updated.copyWith(durationSeconds: computedDuration),
        isConnecting: false,
        isConnected: false,
        clearEngine: true,
        clearRemoteUid: true,
        lastDiscardReason: inferredReason,
        awaitingPostCallRating: shouldRate,
      );
    }
  }

  int _computeDurationSeconds(CallSession? session, CallDiscardReason reason) {
    if (reason == CallDiscardReason.missed || reason == CallDiscardReason.busy) {
      return 0;
    }
    final start = _connectedAt ?? session?.answeredAt;
    if (start == null) {
      return session?.durationSeconds ?? 0;
    }
    final diff = DateTime.now().difference(start).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  Future<void> _releaseGateway() async {
    final gateway = _rtcGateway;
    _rtcGateway = null;
    if (gateway != null) {
      try {
        await gateway.release();
      } catch (e) {
        debugPrint('[CallController] Gateway release notice: $e');
      }
    }
  }

  Future<void> _resetCallRuntimeState() async {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    await _sessionSub?.cancel();
    _sessionSub = null;
    await _signalSub?.cancel();
    _signalSub = null;
    await _releaseGateway();
    _seenSignalIds.clear();
    _localKeyPair = null;
    _isCaller = false;
    _dhCompleted = false;
    _rtcJoined = false;
    _terminalHandled = false;
    _prepareFuture = null;
    _pendingCredentials = null;
    _debugCollector = null;
    _connectedAt = null;
  }
}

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
