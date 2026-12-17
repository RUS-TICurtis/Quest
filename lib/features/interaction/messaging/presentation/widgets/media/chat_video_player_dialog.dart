import 'package:flutter/material.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_video_player.dart';

/// Backwards-compatible entry point delegating to [FullscreenVideoPlayer]
/// (with scrubber, playback speed, mute, save, share, and draggable PiP).
class ChatVideoPlayerDialog {
  ChatVideoPlayerDialog._();

  static Future<void> show(
    BuildContext context,
    String videoUrl, {
    String? caption,
    String? roomId,
    VoidCallback? onShare,
  }) {
    return FullscreenVideoPlayer.open(
      context,
      videoUrl: videoUrl,
      caption: caption,
      roomId: roomId,
      onShare: onShare,
    );
  }
}
