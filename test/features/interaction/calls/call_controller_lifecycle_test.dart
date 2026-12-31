import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:quest/features/interaction/calls/data/call_log_repository.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';

class _FakeCallRtcGateway implements CallRtcGateway {
  bool connected = false;
  bool micEnabled = true;
  bool camEnabled = false;
  CallRtcCallbacks? lastCallbacks;

  @override
  Room? get room => null;

  @override
  Future<void> connect({
    required String url,
    required String token,
    required bool enableVideo,
    E2EEOptions? e2eeOptions,
    required CallRtcCallbacks callbacks,
  }) async {
    connected = true;
    camEnabled = enableVideo;
    lastCallbacks = callbacks;
    callbacks.onConnected();
    callbacks.onRemoteJoined('peer-1');
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async => micEnabled = enabled;

  @override
  Future<void> setCameraEnabled(bool enabled) async => camEnabled = enabled;

  @override
  Future<void> setScreenShareEnabled(bool enabled) async {}

  @override
  Future<void> switchCamera() async {}

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {}

  @override
  Future<void> release() async {
    connected = false;
  }
}

class _FakeCallRepository implements CallRepository {
  @override
  String? currentUserId;
  bool peerBusy = false;
  AcceptCallOutcome nextAcceptOutcome = AcceptCallOutcome.accepted;
  final Map<String, CallSession> sessions = {};
  final List<({String callId, CallStatus status, CallDiscardReason reason})>
      discarded = [];
  final List<String> sentSignals = [];
  final StreamController<CallSession?> sessionController =
      StreamController<CallSession?>.broadcast();
  final StreamController<List<CallSignal>> signalsController =
      StreamController<List<CallSignal>>.broadcast();

  _FakeCallRepository(this.currentUserId);

  @override
  Future<CallSession> initiateCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
    String? gAHash,
    CallProtocol? protocol,
  }) async {
    final s = CallSession(
      id: 'call-out-1',
      channelId: 'chan-1',
      roomId: roomId,
      callerId: currentUserId!,
      calleeId: calleeId,
      callType: callType,
      status: CallStatus.ringing,
      gAHash: gAHash,
      protocol: protocol,
      createdAt: DateTime.now().toUtc(),
    );
    sessions[s.id] = s;
    return s;
  }

  @override
  Future<CallSession?> getCallSession(String callId) async => sessions[callId];

  @override
  Future<void> updateCallStatus(String callId, CallStatus status) async {}

  @override
  Future<void> acknowledgeCallReceived(String callId) async {}

  @override
  Future<bool> hasActiveCallForUser(String userId) async => peerBusy;

  @override
  Future<AcceptCallResult> acceptCallWithKey(
    String callId, {
    required String gB,
    CallProtocol? protocol,
  }) async {
    final s = sessions[callId];
    return AcceptCallResult(outcome: nextAcceptOutcome, session: s);
  }

  @override
  Future<void> confirmCallWithKey(
    String callId, {
    required String gA,
    required String keyFingerprint,
  }) async {}

  @override
  Future<void> touchCallHeartbeat(String callId) async {}

  @override
  Future<void> discardCall(
    String callId, {
    required CallStatus status,
    required CallDiscardReason reason,
    int durationSeconds = 0,
    bool needRating = false,
    bool needDebug = false,
  }) async {
    discarded.add((callId: callId, status: status, reason: reason));
  }

  @override
  Future<RtcCallCredentials> fetchRtcCredentials(
    String callId, {
    String? channelId,
  }) async =>
      const RtcCallCredentials(
        token: 'tok',
        channelId: 'chan-1',
        url: 'wss://lk.test',
        fallbackUrl: '',
      );

  @override
  Future<CallPeerInfo> fetchPeerInfo(String userId) async => CallPeerInfo(
        id: userId,
        displayName: 'Peer $userId',
      );

  @override
  Stream<CallSession?> watchIncomingCalls(String userId) =>
      const Stream.empty();

  @override
  Stream<CallSession?> watchCallSession(String callId) =>
      sessionController.stream;

  @override
  Future<void> sendSignalingData(String callId, String payload) async {
    sentSignals.add(payload);
  }

  @override
  Stream<List<CallSignal>> watchSignalingData(String callId) =>
      signalsController.stream;

  @override
  Future<void> submitCallRating(CallRating rating) async {}

  @override
  Future<void> uploadCallDebugLog({
    required String callId,
    required Map<String, dynamic> debugData,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer makeContainer(
    _FakeCallRepository repo,
    _FakeCallRtcGateway gateway, {
    Duration ringTimeout = const Duration(seconds: 45),
  }) {
    return ProviderContainer(
      overrides: [
        callRepositoryProvider.overrideWithValue(repo),
        callCurrentUserIdProvider.overrideWithValue(repo.currentUserId),
        callPermissionCheckerProvider.overrideWithValue((_) async => true),
        callRtcGatewayProvider.overrideWithValue(() => gateway),
        callRingTimeoutProvider.overrideWithValue(ringTimeout),
        callLogRepositoryProvider.overrideWithValue(
          CallLogRepository(db: null, supabase: null),
        ),
      ],
    );
  }

  group('CallController lifecycle & race protections', () {
    test('cold-start Decline declines call and NEVER connects RTC', () async {
      final repo = _FakeCallRepository('user-callee');
      final gw = _FakeCallRtcGateway();
      repo.sessions['call-99'] = CallSession(
        id: 'call-99',
        channelId: 'ch-99',
        callerId: 'user-caller',
        calleeId: 'user-callee',
        callType: CallType.audio,
        status: CallStatus.ringing,
        createdAt: DateTime.now().toUtc(),
      );
      final container = makeContainer(repo, gw);
      addTearDown(container.dispose);

      await container.read(callControllerProvider.notifier).joinCallSession(
            'call-99',
            action: CallLaunchAction.decline,
          );

      expect(gw.connected, isFalse);
      expect(repo.discarded.length, 1);
      expect(repo.discarded.first.status, CallStatus.declined);
    });

    test('tapping incoming notification body (inspect) rings instead of auto-answering', () async {
      final repo = _FakeCallRepository('user-callee');
      final gw = _FakeCallRtcGateway();
      repo.sessions['call-100'] = CallSession(
        id: 'call-100',
        channelId: 'ch-100',
        callerId: 'user-caller',
        calleeId: 'user-callee',
        callType: CallType.video,
        status: CallStatus.ringing,
        createdAt: DateTime.now().toUtc(),
      );
      final container = makeContainer(repo, gw);
      addTearDown(container.dispose);

      await container.read(callControllerProvider.notifier).joinCallSession(
            'call-100',
            action: CallLaunchAction.inspect,
          );

      final st = container.read(callControllerProvider);
      expect(st.phase, CallPhase.incomingRinging);
      expect(gw.connected, isFalse);

      container.read(callControllerProvider.notifier).silenceIncomingRing();
      expect(
        container.read(callControllerProvider).phase,
        CallPhase.incomingSilenced,
      );
    });

    test('caller hanging up while ringing records missed status', () async {
      final repo = _FakeCallRepository('user-a');
      final gw = _FakeCallRtcGateway();
      final container = makeContainer(repo, gw);
      addTearDown(container.dispose);

      await container.read(callControllerProvider.notifier).startCall(
            calleeId: 'user-b',
            callType: CallType.audio,
          );
      expect(
        container.read(callControllerProvider).phase,
        CallPhase.outgoingRinging,
      );

      await container.read(callControllerProvider.notifier).endCall();

      expect(repo.discarded.last.status, CallStatus.missed);
      expect(repo.discarded.last.reason, CallDiscardReason.missed);
    });

    test('multi-device atomic accept stops cleanly if answered elsewhere', () async {
      final repo = _FakeCallRepository('user-callee')
        ..nextAcceptOutcome = AcceptCallOutcome.alreadyAnsweredElsewhere;
      final gw = _FakeCallRtcGateway();
      final incoming = CallSession(
        id: 'call-dup',
        channelId: 'ch-dup',
        callerId: 'user-caller',
        calleeId: 'user-callee',
        callType: CallType.audio,
        status: CallStatus.ringing,
        gAHash: 'abc123',
        createdAt: DateTime.now().toUtc(),
      );
      repo.sessions[incoming.id] = incoming;

      final container = makeContainer(repo, gw);
      addTearDown(container.dispose);

      await container
          .read(callControllerProvider.notifier)
          .acceptIncomingCall(incoming);

      final st = container.read(callControllerProvider);
      expect(gw.connected, isFalse);
      expect(st.phase, CallPhase.ended);
      expect(st.errorMessage, contains('another device'));
    });

    test('mid-call voice to video upgrade emits control signals and enables camera', () async {
      final repo = _FakeCallRepository('user-callee');
      final gw = _FakeCallRtcGateway();
      final incoming = CallSession(
        id: 'call-vup',
        channelId: 'ch-vup',
        callerId: 'user-caller',
        calleeId: 'user-callee',
        callType: CallType.audio,
        status: CallStatus.ringing,
        createdAt: DateTime.now().toUtc(),
      );
      repo.sessions[incoming.id] = incoming;

      final container = makeContainer(repo, gw);
      addTearDown(container.dispose);

      final ctrl = container.read(callControllerProvider.notifier);
      await ctrl.acceptIncomingCall(incoming);
      expect(container.read(callControllerProvider).phase, CallPhase.connected);
      expect(gw.camEnabled, isFalse);

      await ctrl.requestVideoUpgrade();
      expect(
        container.read(callControllerProvider).isVideoUpgradePending,
        isTrue,
      );
      final decoded = utf8.decode(base64Decode(repo.sentSignals.last));
      expect(decoded, contains('video_upgrade_request'));

      await ctrl.acceptVideoUpgrade();
      expect(gw.camEnabled, isTrue);
      expect(
        container.read(callControllerProvider).isLocalVideoEnabled,
        isTrue,
      );
    });
  });
}
