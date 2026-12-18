import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:video_player/video_player.dart';

/// Telegram-style circular `ClipOval` looping Round Video Note bubble:
/// - Plays muted & looped inline by default.
/// - Tapping unmutes and restarts from `0:00` with a circular perimeter
///   progress ring.
class RoundVideoNoteBubble extends StatefulWidget {
  final String mediaUrl;
  final bool isMe;
  final String time;

  const RoundVideoNoteBubble({
    super.key,
    required this.mediaUrl,
    required this.isMe,
    required this.time,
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
      await ctrl.setLooping(true);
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
    if (dur > 0) {
      final next = (ctrl.value.position.inMilliseconds / dur).clamp(0.0, 1.0);
      if ((next - _progress).abs() > 0.01) {
        setState(() => _progress = next);
      }
    }
  }

  void _toggleMuteAndRestart() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    HapticFeedback.selectionClick();
    setState(() => _isMuted = !_isMuted);
    ctrl.setVolume(_isMuted ? 0.0 : 1.0);
    if (!_isMuted) {
      ctrl.seekTo(Duration.zero);
      ctrl.play();
    }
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
              onTap: _toggleMuteAndRestart,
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
                    Positioned(
                      right: 10,
                      bottom: 10,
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
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.time,
              style: TextStyle(color: colors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
