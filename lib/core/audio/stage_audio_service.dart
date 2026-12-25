import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/core/env/env.dart';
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

/// Production LiveKit implementation of [StageAudioService].
///
/// Obtains a LiveKit JWT from the `stage-token` Edge Function,
/// connects to the LiveKit room, streams `ActiveSpeakersChangedEvent`
/// audio levels, and manages exponential-backoff reconnects.
class QuestStageAudioService implements StageAudioService {
  final SupabaseClient? supabaseClient;

  Room? _room;
  EventsListener<RoomEvent>? _listener;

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
      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultAudioPublishOptions: AudioPublishOptions(dtx: true),
        ),
      );
      final listener = room.createListener();
      listener
        ..on<RoomReconnectingEvent>((_) {
          _updateConnectionState(AudioConnectionState.reconnecting);
        })
        ..on<RoomReconnectedEvent>((_) {
          _reconnectAttempts = 0;
          _updateConnectionState(AudioConnectionState.connected);
        })
        ..on<RoomDisconnectedEvent>((_) {
          if (_currentStageId != null) {
            _triggerAutoReconnect();
          }
        })
        ..on<ActiveSpeakersChangedEvent>((event) {
          if (_volumeLevelsController.isClosed) return;
          final levels = <String, double>{};
          for (final speaker in event.speakers) {
            levels[speaker.identity] = speaker.audioLevel.clamp(0.0, 1.0);
          }
          _volumeLevelsController.add(levels);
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
    _reconnectTimer?.cancel();
    await _releaseRoom();
    _currentStageId = null;
    _currentUserId = null;
    _isSpeaker = false;
    _isMicrophoneMuted = true;
    _updateConnectionState(AudioConnectionState.disconnected);
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async {
    _isMicrophoneMuted = muted;
    await _room?.localParticipant?.setMicrophoneEnabled(!muted);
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

    // Reconnect with updated LiveKit publish grant when role changes
    final stageId = _currentStageId;
    final userId = _currentUserId;
    if (stageId != null && userId != null && _room != null) {
      await _connectToStage(
        stageId: stageId,
        userId: userId,
        isSpeaker: isSpeaker,
      );
    }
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
