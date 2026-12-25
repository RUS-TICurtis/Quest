import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:video_player/video_player.dart';

/// Telegram-style circular `ClipOval` looping Round Video Note bubble:
/// - Plays muted & looped inline by default.
/// - Tapping unmutes and restarts from `0:00` with a circular perimeter
///   progress ring.
class RoundVideoNoteBubble extends StatefulWidget {
  final String mediaUrl;
  final bool isMe;
  final String time;
  final MessageStatus? status;
  final VoidCallback? onCancelSend;
  final VoidCallback? onRetrySend;

  const RoundVideoNoteBubble({
    super.key,
    required this.mediaUrl,
    required this.isMe,
    required this.time,
    this.status,
    this.onCancelSend,
    this.onRetrySend,
  });

  @override
  State<RoundVideoNoteBubble> createState() => _RoundVideoNoteBubbleState();
}

class _RoundVideoNoteBubbleState extends State<RoundVideoNoteBubble> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _isMuted = true;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final isRemote = widget.mediaUrl.startsWith('http://') ||
          widget.mediaUrl.startsWith('https://');
      final ctrl = isRemote || kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(widget.mediaUrl))
          : VideoPlayerController.file(File(widget.mediaUrl));
      _controller = ctrl;
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      await ctrl.setLooping(false);
      await ctrl.setVolume(0.0);
      ctrl.addListener(_onTick);
      await ctrl.play();
      if (mounted) setState(() => _initialized = true);
    } catch (e) {
      debugPrint('[RoundVideoNoteBubble] init error: $e');
    }
  }

  void _onTick() {
    final ctrl = _controller;
    if (ctrl == null || !mounted || !_initialized) return;
    final dur = ctrl.value.duration.inMilliseconds;
    final pos = ctrl.value.position.inMilliseconds;
    final next = dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0;
    final ended = dur > 0 && pos >= dur && !ctrl.value.isPlaying;
    if ((next - _progress).abs() > 0.01 || ended) {
      setState(() => _progress = next);
    }
  }

  void _togglePlayPause() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    HapticFeedback.selectionClick();
    if (ctrl.value.isPlaying) {
      ctrl.pause();
    } else {
      final dur = ctrl.value.duration;
      if (dur > Duration.zero && ctrl.value.position >= dur) {
        ctrl.seekTo(Duration.zero);
      }
      ctrl.play();
    }
    setState(() {});
  }

  void _toggleMute() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    HapticFeedback.selectionClick();
    setState(() => _isMuted = !_isMuted);
    ctrl.setVolume(_isMuted ? 0.0 : 1.0);
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          crossAxisAlignment:
              widget.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: _togglePlayPause,
              child: SizedBox(
                width: 210,
                height: 210,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 210,
                      height: 210,
                      child: CircularProgressIndicator(
                        value: _initialized ? _progress : null,
                        strokeWidth: 3.2,
                        backgroundColor: Colors.white24,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          colors.questBlue,
                        ),
                      ),
                    ),
                    ClipOval(
                      child: SizedBox(
                        width: 200,
                        height: 200,
                        child: _initialized && _controller != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _controller!.value.size.width > 0
                                      ? _controller!.value.size.width
                                      : 200,
                                  height: _controller!.value.size.height > 0
                                      ? _controller!.value.size.height
                                      : 200,
                                  child: VideoPlayer(_controller!),
                                ),
                              )
                            : const ColoredBox(
                                color: Color(0xFF151922),
                                child: Center(
                                  child: Icon(
                                    LucideIcons.video,
                                    color: Colors.white54,
                                    size: 32,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    if (_initialized &&
                        _controller != null &&
                        !_controller!.value.isPlaying)
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.56),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(
                          _progress >= 0.99
                              ? LucideIcons.rotateCcw
                              : LucideIcons.play,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: GestureDetector(
                        onTap: _toggleMute,
                        child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            BubbleMetaRow(
              time: widget.time,
              status: widget.status ??
                  (widget.isMe ? MessageStatus.sent : MessageStatus.read),
              isMe: widget.isMe,
            ),
          ],
        ),
      ),
    );
  }
}
