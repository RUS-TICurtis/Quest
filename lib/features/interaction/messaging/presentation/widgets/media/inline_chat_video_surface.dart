import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

/// Lazy inline video player surface for chat bubbles and shared short cards.
///
/// Renders a lightweight thumbnail until the user taps Play, then streams
/// inline with Play/Pause, Mute, Scrubber, and Fullscreen controls (non-looping).
class InlineChatVideoSurface extends StatefulWidget {
  final String videoUrl;
  final String? thumbnailUrl;
  final VoidCallback? onFullscreen;
  final double width;
  final double height;

  const InlineChatVideoSurface({
    super.key,
    required this.videoUrl,
    this.thumbnailUrl,
    this.onFullscreen,
    this.width = 240,
    this.height = 175,
  });

  @override
  State<InlineChatVideoSurface> createState() => _InlineChatVideoSurfaceState();
}

class _InlineChatVideoSurfaceState extends State<InlineChatVideoSurface> {
  VideoPlayerController? _controller;
  bool _isInitializing = false;
  bool _isMuted = false;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _startInlinePlayback() async {
    if (_isInitializing) return;
    HapticFeedback.selectionClick();
    if (_controller != null && _controller!.value.isInitialized) {
      if (_controller!.value.isPlaying) {
        await _controller!.pause();
      } else {
        final dur = _controller!.value.duration;
        if (dur > Duration.zero && _controller!.value.position >= dur) {
          await _controller!.seekTo(Duration.zero);
        }
        await _controller!.play();
      }
      if (mounted) setState(() {});
      return;
    }

    setState(() => _isInitializing = true);
    try {
      final isRemote = widget.videoUrl.startsWith('http://') ||
          widget.videoUrl.startsWith('https://');
      final ctrl = (isRemote || kIsWeb)
          ? VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
          : VideoPlayerController.file(File(widget.videoUrl));
      await ctrl.initialize();
      await ctrl.setLooping(false);
      await ctrl.setVolume(_isMuted ? 0.0 : 1.0);
      await ctrl.play();
      if (!mounted) {
        ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _isInitializing = false;
      });
    } catch (e) {
      debugPrint('[InlineChatVideoSurface] init error: $e');
      if (mounted) setState(() => _isInitializing = false);
      widget.onFullscreen?.call();
    }
  }

  void _toggleMute() {
    final ctrl = _controller;
    if (ctrl == null) return;
    HapticFeedback.selectionClick();
    setState(() => _isMuted = !_isMuted);
    ctrl.setVolume(_isMuted ? 0.0 : 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final initialized = ctrl != null && ctrl.value.isInitialized;

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (initialized)
            FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: ctrl.value.size.width > 0 ? ctrl.value.size.width : 16,
                height: ctrl.value.size.height > 0 ? ctrl.value.size.height : 9,
                child: VideoPlayer(ctrl),
              ),
            )
          else if (widget.thumbnailUrl != null)
            CachedNetworkImage(
              memCacheWidth: 540,
              imageUrl: widget.thumbnailUrl!,
              fit: BoxFit.cover,
              placeholder: (_, _) => Container(color: Colors.black45),
              errorWidget: (_, _, _) => Container(
                color: Colors.black54,
                child: const Icon(
                  LucideIcons.film,
                  color: Colors.white38,
                  size: 40,
                ),
              ),
            )
          else
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1A1F2E), Color(0xFF0E1118)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),

          if (!initialized) Container(color: Colors.black.withValues(alpha: 0.25)),

          // Center play/pause or loading tap target
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _startInlinePlayback,
            child: Center(
              child: _isInitializing
                  ? const SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : (!initialized || !ctrl.value.isPlaying)
                      ? Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            LucideIcons.play,
                            color: Colors.white,
                            size: 22,
                          ),
                        )
                      : const SizedBox.shrink(),
            ),
          ),

          // Top-right fullscreen expand button
          if (widget.onFullscreen != null)
            Positioned(
              top: 6,
              right: 6,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  _controller?.pause();
                  widget.onFullscreen!();
                },
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.maximize2,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
            ),

          // Bottom inline controls (when active)
          if (initialized)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: ctrl,
                builder: (_, val, _) {
                  final durMs = val.duration.inMilliseconds;
                  final posMs = val.position.inMilliseconds.clamp(0, durMs > 0 ? durMs : 1);
                  final progress = durMs > 0 ? posMs / durMs : 0.0;

                  return Container(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.78),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: _startInlinePlayback,
                          child: Icon(
                            val.isPlaying ? LucideIcons.pause : LucideIcons.play,
                            color: Colors.white,
                            size: 15,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: SliderTheme(
                            data: const SliderThemeData(
                              trackHeight: 2.5,
                              thumbShape: RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                              ),
                              overlayShape: RoundSliderOverlayShape(
                                overlayRadius: 9,
                              ),
                              activeTrackColor: Colors.white,
                              inactiveTrackColor: Colors.white30,
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: progress.clamp(0.0, 1.0),
                              onChanged: (v) {
                                if (durMs > 0) {
                                  ctrl.seekTo(
                                    Duration(milliseconds: (v * durMs).round()),
                                  );
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: _toggleMute,
                          child: Icon(
                            _isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                            color: Colors.white,
                            size: 15,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
