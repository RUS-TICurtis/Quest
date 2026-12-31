import 'package:livekit_client/livekit_client.dart';

/// Shared LiveKit [RoomOptions] factory used across 1:1 calls, Live Stages,
/// Group Voice/Video Calls, and persistent Community Voice Channels.
///
/// Guarantees consistent acoustic echo cancellation (AEC), noise suppression
/// (NS), auto gain control (AGC), and DTX across every real-time room in Quest.
RoomOptions buildQuestLiveKitRoomOptions({
  E2EEOptions? e2eeOptions,
  bool enableVideoSimulcast = false,
}) {
  return RoomOptions(
    adaptiveStream: true,
    dynacast: true,
    defaultAudioCaptureOptions: const AudioCaptureOptions(
      echoCancellation: true,
      noiseSuppression: true,
      autoGainControl: true,
    ),
    defaultAudioPublishOptions: const AudioPublishOptions(dtx: true),
    defaultCameraCaptureOptions: enableVideoSimulcast
        ? const CameraCaptureOptions(
            params: VideoParametersPresets.h540_169,
          )
        : const CameraCaptureOptions(),
    defaultVideoPublishOptions: enableVideoSimulcast
        ? const VideoPublishOptions(simulcast: true)
        : const VideoPublishOptions(),
    e2eeOptions: e2eeOptions,
  );
}
