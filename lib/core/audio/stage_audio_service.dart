import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/audio/livekit_room_options.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Connection state of the live audio/video room.
enum AudioConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  failed,
}

/// Abstract contract for Stage / Group / Community Voice room audio engines.
abstract class StageAudioService {
  AudioConnectionState get connectionState;
  Stream<AudioConnectionState> get connectionStateStream;
  Stream<Map<String, double>> get speakerVolumeLevelsStream;
  Stream<List<String>> get activeSpeakerIdsStream;
  bool get isMicrophoneMuted;
  String? get currentStageId;
  Room? get room;
  CallAudioRoute get activeAudioRoute;

  Future<void> joinStage({
    required String stageId,
    required String userId,
    bool isSpeaker = false,
    String roomTitle = 'Live Stage',
    bool enableVideoSimulcast = false,
  });

  Future<void> leaveStage();

  Future<void> setMicrophoneMuted(bool muted);

  /// Requests role change. Returns `true` if the local mic/speaker role is active.
  Future<bool> setSpeakerRole(bool isSpeaker);

  Future<void> setAudioRoute(CallAudioRoute route);

  void dispose();
}

/// Production LiveKit implementation of [StageAudioService].
///
/// Obtains a short-lived LiveKit JWT from the `stage-token` Edge Function,
/// connects with Quest's shared AEC/NS/AGC + DTX options, binds Android
/// communication audio mode + foreground service via [CallHardwareService],
/// and handles exponential-backoff reconnects without leaking listeners.
class QuestStageAudioService implements StageAudioService {
  final SupabaseClient? supabaseClient;
  final CallHardwareService _hardware;

  Room? _room;
  EventsListener<RoomEvent>? _listener;

  AudioConnectionState _connectionState = AudioConnectionState.disconnected;
  final StreamController<AudioConnectionState> _connectionController =
      StreamController<AudioConnectionState>.broadcast();

  final StreamController<Map<String, double>> _volumeLevelsController =
      StreamController<Map<String, double>>.broadcast();

  final StreamController<List<String>> _activeSpeakerIdsController =
      StreamController<List<String>>.broadcast();

  bool _isMicrophoneMuted = true;
  bool _intentionalLeave = false;
  bool _enableVideoSimulcast = false;
  String? _currentStageId;
  String? _currentUserId;
  String _currentRoomTitle = 'Live Stage';
  bool _isSpeaker = false;
  CallAudioRoute _activeAudioRoute = CallAudioRoute.speaker;

  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;

  QuestStageAudioService({
    this.supabaseClient,
    CallHardwareService? hardware,
  }) : _hardware = hardware ?? CallHardwareService.instance;

  @override
  AudioConnectionState get connectionState => _connectionState;

  @override
  Stream<AudioConnectionState> get connectionStateStream =>
      _connectionController.stream;

  @override
  Stream<Map<String, double>> get speakerVolumeLevelsStream =>
      _volumeLevelsController.stream;

  @override
  Stream<List<String>> get activeSpeakerIdsStream =>
      _activeSpeakerIdsController.stream;

  @override
  bool get isMicrophoneMuted => _isMicrophoneMuted;

  @override
  String? get currentStageId => _currentStageId;

  @override
  Room? get room => _room;

  @override
  CallAudioRoute get activeAudioRoute => _activeAudioRoute;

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
    String roomTitle = 'Live Stage',
    bool enableVideoSimulcast = false,
  }) async {
    _intentionalLeave = false;
    _currentStageId = stageId;
    _currentUserId = userId;
    _currentRoomTitle = roomTitle;
    _enableVideoSimulcast = enableVideoSimulcast;
    _isSpeaker = isSpeaker;
    _isMicrophoneMuted = !isSpeaker;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();

    await _engageHardwareForRoom(
      stageId: stageId,
      roomTitle: roomTitle,
      isVideo: enableVideoSimulcast,
      isMuted: _isMicrophoneMuted,
    );

    await _connectToStage(
      stageId: stageId,
      userId: userId,
      isSpeaker: isSpeaker,
    );
  }

  Future<void> _engageHardwareForRoom({
    required String stageId,
    required String roomTitle,
    required bool isVideo,
    required bool isMuted,
  }) async {
    try {
      await _hardware.setCallAudioMode(true);
      await _hardware.setKeepScreenOn(isVideo);
      await _hardware.startCallForegroundService(
        callId: stageId,
        peerName: roomTitle,
        isVideo: isVideo,
        isMuted: isMuted,
      );
      await _hardware.setAudioRoute(_activeAudioRoute);
    } catch (e) {
      debugPrint('[StageAudioService] Hardware engage notice: $e');
    }
  }

  Future<void> _connectToStage({
    required String stageId,
    required String userId,
    required bool isSpeaker,
  }) async {
    if (_intentionalLeave) return;
    _updateConnectionState(AudioConnectionState.connecting);

    try {
      if (isSpeaker && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final micStatus = await Permission.microphone.request();
        if (!micStatus.isGranted) {
          _isSpeaker = false;
          _isMicrophoneMuted = true;
          throw Exception('Microphone permission denied');
        }
      }

      final creds = await _fetchToken(stageId: stageId, isSpeaker: isSpeaker);
      if (creds == null) {
        throw Exception('Supabase client unavailable for stage-token');
      }

      final token = creds['token'] as String?;
      final serverUrl = (creds['url'] as String? ?? '').isNotEmpty
          ? creds['url'] as String
          : Env.livekitUrl;
      final fallbackUrl = (creds['fallback_url'] as String? ?? '').isNotEmpty
          ? creds['fallback_url'] as String
          : Env.livekitFallbackUrl;

      if (token == null || token.isEmpty || serverUrl.isEmpty) {
        throw Exception('Incomplete LiveKit credentials from stage-token');
      }

      await _releaseRoom();
      if (_intentionalLeave) return;

      final room = Room(
        roomOptions: buildQuestLiveKitRoomOptions(
          enableVideoSimulcast: _enableVideoSimulcast,
        ),
      );
      final listener = room.createListener();
      listener
        ..on<RoomReconnectingEvent>((_) {
          if (!_intentionalLeave) {
            _updateConnectionState(AudioConnectionState.reconnecting);
          }
        })
        ..on<RoomReconnectedEvent>((_) {
          _reconnectAttempts = 0;
          if (!_intentionalLeave) {
            _updateConnectionState(AudioConnectionState.connected);
          }
        })
        ..on<RoomDisconnectedEvent>((_) {
          if (!_intentionalLeave && _currentStageId != null) {
            _triggerAutoReconnect();
          }
        })
        ..on<ActiveSpeakersChangedEvent>((event) {
          if (!_volumeLevelsController.isClosed) {
            final levels = <String, double>{};
            for (final speaker in event.speakers) {
              levels[speaker.identity] = speaker.audioLevel.clamp(0.0, 1.0);
            }
            _volumeLevelsController.add(levels);
          }
          if (!_activeSpeakerIdsController.isClosed) {
            _activeSpeakerIdsController.add(
              event.speakers.map((s) => s.identity).toList(growable: false),
            );
          }
        });

      _room = room;
      _listener = listener;

      try {
        await room.connect(serverUrl, token);
      } catch (e) {
        if (fallbackUrl.isNotEmpty && fallbackUrl != serverUrl) {
          await room.connect(fallbackUrl, token);
        } else {
          rethrow;
        }
      }

      if (_intentionalLeave) {
        await _releaseRoom();
        return;
      }

      _reconnectAttempts = 0;
      _updateConnectionState(AudioConnectionState.connected);

      if (isSpeaker && !_isMicrophoneMuted) {
        try {
          await room.localParticipant?.setMicrophoneEnabled(true);
        } catch (micErr) {
          _isMicrophoneMuted = true;
          debugPrint('[StageAudioService] Microphone enable failed: $micErr');
        }
      }
    } catch (e) {
      debugPrint('[StageAudioService] Connect failed: $e');
      if (!_intentionalLeave) {
        _triggerAutoReconnect();
      }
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
    if (_intentionalLeave || _currentStageId == null || _currentUserId == null) {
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
      if (_intentionalLeave || _currentStageId == null || _currentUserId == null) {
        return;
      }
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

  Future<void> _releaseRoom() async {
    final listener = _listener;
    final room = _room;
    _listener = null;
    _room = null;
    try {
      await listener?.dispose();
      await room?.disconnect();
      await room?.dispose();
    } catch (e) {
      debugPrint('[StageAudioService] Room release notice: $e');
    }
  }

  @override
  Future<void> leaveStage() async {
    _intentionalLeave = true;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _releaseRoom();
    _currentStageId = null;
    _currentUserId = null;
    _isSpeaker = false;
    _isMicrophoneMuted = true;
    try {
      await _hardware.resetAll();
    } catch (e) {
      debugPrint('[StageAudioService] Hardware reset notice: $e');
    }
    _updateConnectionState(AudioConnectionState.disconnected);
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async {
    _isMicrophoneMuted = muted;
    await _room?.localParticipant?.setMicrophoneEnabled(!muted);
    final stageId = _currentStageId;
    if (stageId != null) {
      unawaited(
        _hardware.startCallForegroundService(
          callId: stageId,
          peerName: _currentRoomTitle,
          isVideo: _enableVideoSimulcast,
          isMuted: muted,
        ),
      );
    }
  }

  @override
  Future<bool> setSpeakerRole(bool isSpeaker) async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    if (isSpeaker && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        _isSpeaker = false;
        _isMicrophoneMuted = true;
        return false;
      }
    }

    _isSpeaker = isSpeaker;
    if (!isSpeaker) {
      _isMicrophoneMuted = true;
    }

    // Reconnect with updated LiveKit publish grant when role changes
    final stageId = _currentStageId;
    final userId = _currentUserId;
    if (stageId != null && userId != null && _room != null) {
      _intentionalLeave = false;
      await _connectToStage(
        stageId: stageId,
        userId: userId,
        isSpeaker: isSpeaker,
      );
    }
    return isSpeaker;
  }

  @override
  Future<void> setAudioRoute(CallAudioRoute route) async {
    _activeAudioRoute = route;
    await _hardware.setAudioRoute(route);
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(
        route == CallAudioRoute.speaker,
      );
    } catch (e) {
      debugPrint('[StageAudioService] setAudioRoute notice: $e');
    }
  }

  @override
  void dispose() {
    unawaited(leaveStage());
    _connectionController.close();
    _volumeLevelsController.close();
    _activeSpeakerIdsController.close();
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
