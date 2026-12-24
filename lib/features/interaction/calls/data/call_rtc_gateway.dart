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

  const CallRtcCallbacks({
    required this.onConnected,
    required this.onRemoteJoined,
    required this.onRemoteLeft,
    required this.onRemoteVideoChanged,
    required this.onReconnecting,
    required this.onReconnected,
    required this.onDisconnected,
    required this.onError,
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
        defaultAudioPublishOptions: const AudioPublishOptions(dtx: true),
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
      ..on<RoomReconnectingEvent>((_) => callbacks.onReconnecting())
      ..on<RoomReconnectedEvent>((_) => callbacks.onReconnected())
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

    await room.localParticipant?.setMicrophoneEnabled(true);
    if (enableVideo) {
      await room.localParticipant?.setCameraEnabled(true);
    }
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room?.localParticipant?.setMicrophoneEnabled(enabled);
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    await _room?.localParticipant?.setCameraEnabled(enabled);
  }

  @override
  Future<void> switchCamera() async {
    final track = _room?.localParticipant?.videoTrackPublications
        .map((pub) => pub.track)
        .whereType<LocalVideoTrack>()
        .firstOrNull;
    if (track == null) return;
    _cameraPosition = _cameraPosition == CameraPosition.front
        ? CameraPosition.back
        : CameraPosition.front;
    await track.setCameraPosition(_cameraPosition);
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    await AudioManager.instance.setSpeakerOutputPreferred(enabled);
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
