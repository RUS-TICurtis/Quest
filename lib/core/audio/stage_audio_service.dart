import 'dart:async';
import 'dart:io' show Platform;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Connection state of the live audio room.
enum AudioConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  failed,
}

/// Abstract contract for Stage audio streaming providers (Agora RTC, LiveKit, etc.).
abstract class StageAudioService {
  AudioConnectionState get connectionState;
  Stream<AudioConnectionState> get connectionStateStream;
  Stream<Map<String, double>> get speakerVolumeLevelsStream;
  bool get isMicrophoneMuted;
  String? get currentStageId;

  Future<void> joinStage({
    required String stageId,
    required String userId,
    bool isSpeaker = false,
  });

  Future<void> leaveStage();

  Future<void> setMicrophoneMuted(bool muted);

  Future<void> setSpeakerRole(bool isSpeaker);

  void dispose();
}

/// Production Agora RTC implementation of [StageAudioService].
///
/// Obtains an official AccessToken2 token from the `stage-token` Edge Function,
/// joins the Agora channel in `channelProfileLiveBroadcasting`, streams real
/// `onAudioVolumeIndication` levels, and manages exponential-backoff reconnects.
class QuestStageAudioService implements StageAudioService {
  final SupabaseClient? supabaseClient;

  RtcEngine? _engine;
  RtcEngineEventHandler? _eventHandler;

  AudioConnectionState _connectionState = AudioConnectionState.disconnected;
  final StreamController<AudioConnectionState> _connectionController =
      StreamController<AudioConnectionState>.broadcast();

  final StreamController<Map<String, double>> _volumeLevelsController =
      StreamController<Map<String, double>>.broadcast();

  bool _isMicrophoneMuted = true;
  String? _currentStageId;
  String? _currentUserId;
  bool _isSpeaker = false;

  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;

  QuestStageAudioService({this.supabaseClient});

  @override
  AudioConnectionState get connectionState => _connectionState;

  @override
  Stream<AudioConnectionState> get connectionStateStream =>
      _connectionController.stream;

  @override
  Stream<Map<String, double>> get speakerVolumeLevelsStream =>
      _volumeLevelsController.stream;

  @override
  bool get isMicrophoneMuted => _isMicrophoneMuted;

  @override
  String? get currentStageId => _currentStageId;

  void _updateConnectionState(AudioConnectionState newState) {
    if (_connectionState == newState) return;
    _connectionState = newState;
    if (!_connectionController.isClosed) {
      _connectionController.add(newState);
    }
  }

  @override
  Future<void> joinStage({
    required String stageId,
    required String userId,
    bool isSpeaker = false,
  }) async {
    _currentStageId = stageId;
    _currentUserId = userId;
    _isSpeaker = isSpeaker;
    _isMicrophoneMuted = !isSpeaker;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();

    await _connectToStage(stageId: stageId, userId: userId, isSpeaker: isSpeaker);
  }

  Future<void> _connectToStage({
    required String stageId,
    required String userId,
    required bool isSpeaker,
  }) async {
    _updateConnectionState(AudioConnectionState.connecting);

    try {
      if (isSpeaker && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final micStatus = await Permission.microphone.request();
        if (!micStatus.isGranted) {
          throw Exception('Microphone permission denied');
        }
      }

      final creds = await _fetchToken(stageId: stageId, isSpeaker: isSpeaker);
      if (creds == null) {
        // Offline / test mode without Supabase client
        _reconnectAttempts = 0;
        _updateConnectionState(AudioConnectionState.connected);
        return;
      }

      final appId = creds['app_id'] as String?;
      final token = creds['token'] as String?;
      final channelId = (creds['channel_id'] as String?) ?? stageId;
      final uid = (creds['uid'] as num?)?.toInt() ?? 0;

      if (appId == null || appId.isEmpty || token == null || token.isEmpty) {
        throw Exception('Incomplete Agora credentials from stage-token');
      }

      await _releaseEngine();
      final engine = createAgoraRtcEngine();
      _engine = engine;

      await engine.initialize(
        RtcEngineContext(
          appId: appId,
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        ),
      );

      _eventHandler = RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          _reconnectAttempts = 0;
          _updateConnectionState(AudioConnectionState.connected);
        },
        onConnectionStateChanged: (connection, state, reason) {
          if (state == ConnectionStateType.connectionStateReconnecting) {
            _updateConnectionState(AudioConnectionState.reconnecting);
          } else if (state == ConnectionStateType.connectionStateFailed) {
            _triggerAutoReconnect();
          }
        },
        onAudioVolumeIndication: (connection, speakers, speakerNumber, totalVolume) {
          if (_volumeLevelsController.isClosed) return;
          final levels = <String, double>{};
          for (final s in speakers) {
            final key = (s.uid == 0 || s.uid == uid) ? userId : s.uid.toString();
            levels[key] = ((s.volume ?? 0) / 255.0).clamp(0.0, 1.0);
          }
          _volumeLevelsController.add(levels);
        },
        onTokenPrivilegeWillExpire: (connection, token) {
          final stageId = _currentStageId;
          if (stageId == null) return;
          unawaited(() async {
            try {
              final fresh = await _fetchToken(
                stageId: stageId,
                isSpeaker: _isSpeaker,
              );
              final newToken = fresh?['token'] as String?;
              if (newToken != null && newToken.isNotEmpty) {
                await _engine?.renewToken(newToken);
              }
            } catch (e) {
              debugPrint('[StageAudioService] Token renewal failed: $e');
            }
          }());
        },
        onError: (err, msg) {
          debugPrint('[StageAudioService] Agora error $err: $msg');
        },
      );
      engine.registerEventHandler(_eventHandler!);

      await engine.enableAudio();
      await engine.enableAudioVolumeIndication(
        interval: 250,
        smooth: 3,
        reportVad: true,
      );
      await engine.setClientRole(
        role: isSpeaker
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience,
      );

      await engine.joinChannel(
        token: token,
        channelId: channelId,
        uid: uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: isSpeaker
              ? ClientRoleType.clientRoleBroadcaster
              : ClientRoleType.clientRoleAudience,
          publishMicrophoneTrack: isSpeaker,
          autoSubscribeAudio: true,
        ),
      );

      await engine.muteLocalAudioStream(_isMicrophoneMuted);
    } catch (e) {
      debugPrint('[StageAudioService] Connect failed: $e');
      _triggerAutoReconnect();
    }
  }

  Future<Map<String, dynamic>?> _fetchToken({
    required String stageId,
    required bool isSpeaker,
  }) async {
    final client = supabaseClient;
    if (client == null) return null;
    final response = await client.functions.invoke(
      'stage-token',
      body: {
        'stage_id': stageId,
        'role': isSpeaker ? 'speaker' : 'audience',
      },
    );
    if (response.status == 200 && response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception('Stage token request failed (${response.status})');
  }

  void _triggerAutoReconnect() {
    if (_currentStageId == null || _currentUserId == null) {
      _updateConnectionState(AudioConnectionState.failed);
      return;
    }

    if (_reconnectAttempts >= _maxReconnectAttempts) {
      _updateConnectionState(AudioConnectionState.failed);
      return;
    }

    _reconnectAttempts++;
    _updateConnectionState(AudioConnectionState.reconnecting);

    final backoffSeconds = 1 << _reconnectAttempts;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: backoffSeconds), () async {
      debugPrint(
        '[StageAudioService] Attempting reconnect ($_reconnectAttempts/$_maxReconnectAttempts)...',
      );
      await _connectToStage(
        stageId: _currentStageId!,
        userId: _currentUserId!,
        isSpeaker: _isSpeaker,
      );
    });
  }

  Future<void> _releaseEngine() async {
    final engine = _engine;
    _engine = null;
    if (engine != null) {
      try {
        if (_eventHandler != null) {
          engine.unregisterEventHandler(_eventHandler!);
          _eventHandler = null;
        }
        await engine.leaveChannel();
        await engine.release();
      } catch (e) {
        debugPrint('[StageAudioService] Engine release notice: $e');
      }
    }
  }

  @override
  Future<void> leaveStage() async {
    _reconnectTimer?.cancel();
    await _releaseEngine();
    _currentStageId = null;
    _currentUserId = null;
    _isSpeaker = false;
    _isMicrophoneMuted = true;
    _updateConnectionState(AudioConnectionState.disconnected);
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async {
    _isMicrophoneMuted = muted;
    await _engine?.muteLocalAudioStream(muted);
  }

  @override
  Future<void> setSpeakerRole(bool isSpeaker) async {
    _isSpeaker = isSpeaker;
    if (isSpeaker && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        _isSpeaker = false;
        _isMicrophoneMuted = true;
        return;
      }
    }
    if (!isSpeaker) {
      _isMicrophoneMuted = true;
    }

    // Renew token with PUBLISHER/SUBSCRIBER privilege before switching Agora role
    final stageId = _currentStageId;
    if (stageId != null && _engine != null) {
      try {
        final fresh = await _fetchToken(
          stageId: stageId,
          isSpeaker: isSpeaker,
        );
        final newToken = fresh?['token'] as String?;
        if (newToken != null && newToken.isNotEmpty) {
          await _engine?.renewToken(newToken);
        }
      } catch (e) {
        debugPrint('[StageAudioService] Role token renewal notice: $e');
      }
    }

    await _engine?.setClientRole(
      role: isSpeaker
          ? ClientRoleType.clientRoleBroadcaster
          : ClientRoleType.clientRoleAudience,
    );
    await _engine?.muteLocalAudioStream(_isMicrophoneMuted);
  }

  @override
  void dispose() {
    unawaited(leaveStage());
    _connectionController.close();
    _volumeLevelsController.close();
  }
}

/// Provider for [StageAudioService].
final stageAudioServiceProvider = Provider<StageAudioService>((ref) {
  SupabaseClient? client;
  try {
    client = Supabase.instance.client;
  } catch (_) {
    // Allows execution without pre-initialized Supabase in tests
  }
  final service = QuestStageAudioService(supabaseClient: client);
  ref.onDispose(() => service.dispose());
  return service;
});
