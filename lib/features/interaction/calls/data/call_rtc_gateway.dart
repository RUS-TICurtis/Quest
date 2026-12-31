import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

/// Event callbacks emitted by [CallRtcGateway] during a LiveKit call.
class CallRtcCallbacks {
  final VoidCallback onConnected;
  final void Function(String participantId) onRemoteJoined;
  final void Function(String participantId) onRemoteLeft;
  final void Function(bool active) onRemoteVideoChanged;
  final VoidCallback onReconnecting;
  final VoidCallback onReconnected;
  final void Function(String reason) onDisconnected;
  final void Function(String message) onError;
  final void Function(ConnectionQuality quality)? onConnectionQualityChanged;
  final void Function(bool localSpeaking, bool peerSpeaking)?
      onActiveSpeakersChanged;

  const CallRtcCallbacks({
    required this.onConnected,
    required this.onRemoteJoined,
    required this.onRemoteLeft,
    required this.onRemoteVideoChanged,
    required this.onReconnecting,
    required this.onReconnected,
    required this.onDisconnected,
    required this.onError,
    this.onConnectionQualityChanged,
    this.onActiveSpeakersChanged,
  });
}

/// Abstraction over LiveKit RTC [Room] for 1:1 calls (enables unit testing & mocking).
abstract interface class CallRtcGateway {
  Room? get room;

  Future<void> connect({
    required String url,
    required String token,
    required bool enableVideo,
    E2EEOptions? e2eeOptions,
    required CallRtcCallbacks callbacks,
  });

  Future<void> setMicrophoneEnabled(bool enabled);

  Future<void> setCameraEnabled(bool enabled);

  Future<void> setScreenShareEnabled(bool enabled);

  Future<void> switchCamera();

  Future<void> setSpeakerphoneOn(bool enabled);

  Future<void> release();
}

/// Production LiveKit implementation of [CallRtcGateway].
class LiveKitCallRtcGateway implements CallRtcGateway {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  CameraPosition _cameraPosition = CameraPosition.front;

  @override
  Room? get room => _room;

  @override
  Future<void> connect({
    required String url,
    required String token,
    required bool enableVideo,
    E2EEOptions? e2eeOptions,
    required CallRtcCallbacks callbacks,
  }) async {
    await release();

    final room = Room(
      roomOptions: RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        defaultAudioCaptureOptions: const AudioCaptureOptions(
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        ),
        defaultAudioPublishOptions: const AudioPublishOptions(dtx: true),
        defaultCameraCaptureOptions: const CameraCaptureOptions(
          params: VideoParametersPresets.h540_169,
        ),
        defaultVideoPublishOptions: const VideoPublishOptions(simulcast: true),
        e2eeOptions: e2eeOptions,
      ),
    );

    final listener = room.createListener();
    listener
      ..on<ParticipantConnectedEvent>((event) {
        callbacks.onRemoteJoined(event.participant.identity);
      })
      ..on<ParticipantDisconnectedEvent>((event) {
        callbacks.onRemoteLeft(event.participant.identity);
      })
      ..on<TrackSubscribedEvent>((event) {
        if (event.track is VideoTrack) {
          callbacks.onRemoteVideoChanged(true);
        }
      })
      ..on<TrackUnsubscribedEvent>((event) {
        if (event.track is VideoTrack) {
          callbacks.onRemoteVideoChanged(false);
        }
      })
      ..on<TrackMutedEvent>((event) {
        if (event.publication.kind == TrackType.VIDEO &&
            event.participant is RemoteParticipant) {
          callbacks.onRemoteVideoChanged(false);
        }
      })
      ..on<TrackUnmutedEvent>((event) {
        if (event.publication.kind == TrackType.VIDEO &&
            event.participant is RemoteParticipant) {
          callbacks.onRemoteVideoChanged(true);
        }
      })
      ..on<ActiveSpeakersChangedEvent>((event) {
        final localSpeaking =
            event.speakers.any((p) => p is LocalParticipant);
        final peerSpeaking =
            event.speakers.any((p) => p is RemoteParticipant);
        callbacks.onActiveSpeakersChanged?.call(localSpeaking, peerSpeaking);
      })
      ..on<RoomReconnectingEvent>((_) => callbacks.onReconnecting())
      ..on<RoomReconnectedEvent>((_) => callbacks.onReconnected())
      ..on<ParticipantConnectionQualityUpdatedEvent>((event) {
        if (event.participant is LocalParticipant) {
          callbacks.onConnectionQualityChanged?.call(event.connectionQuality);
        }
      })
      ..on<RoomDisconnectedEvent>((event) {
        callbacks.onDisconnected(event.reason?.name ?? 'disconnected');
      });

    _room = room;
    _listener = listener;

    await room.connect(url, token);
    callbacks.onConnected();

    // If a remote participant was already in the room before we connected
    final existingRemote = room.remoteParticipants.values.firstOrNull;
    if (existingRemote != null) {
      callbacks.onRemoteJoined(existingRemote.identity);
      final hasRemoteVideo = existingRemote.videoTrackPublications.any(
        (pub) => pub.subscribed && !pub.muted && pub.track != null,
      );
      callbacks.onRemoteVideoChanged(hasRemoteVideo);
    }

    try {
      await room.localParticipant?.setMicrophoneEnabled(true);
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] setMicrophoneEnabled notice: $e');
    }
    if (enableVideo) {
      try {
        await room.localParticipant?.setCameraEnabled(true);
      } catch (e) {
        debugPrint('[LiveKitCallRtcGateway] setCameraEnabled notice: $e');
      }
    }
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(enabled);
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] setMicrophoneEnabled($enabled): $e');
    }
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    try {
      await _room?.localParticipant?.setCameraEnabled(enabled);
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] setCameraEnabled($enabled): $e');
    }
  }

  @override
  Future<void> setScreenShareEnabled(bool enabled) async {
    try {
      await _room?.localParticipant?.setScreenShareEnabled(enabled);
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] setScreenShareEnabled($enabled): $e');
    }
  }

  @override
  Future<void> switchCamera() async {
    final track = _room?.localParticipant?.videoTrackPublications
        .map((pub) => pub.track)
        .whereType<LocalVideoTrack>()
        .firstOrNull;
    if (track == null) return;
    final nextPos = _cameraPosition == CameraPosition.front
        ? CameraPosition.back
        : CameraPosition.front;
    try {
      await track.setCameraPosition(nextPos);
      _cameraPosition = nextPos;
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] switchCamera notice: $e');
    }
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(enabled);
    } catch (e) {
      debugPrint('[LiveKitCallRtcGateway] setSpeakerphoneOn($enabled): $e');
    }
  }

  @override
  Future<void> release() async {
    final listener = _listener;
    final room = _room;
    _listener = null;
    _room = null;
    await listener?.dispose();
    await room?.disconnect();
    await room?.dispose();
  }
}
