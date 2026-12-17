import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:quest/core/widgets/quest_story_view.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Streams a remote story video directly via HLS/network URL without
/// downloading full MP4 files to disk cache, and disposes immediately on unmount.
/// Keeps the [StoryController] progress meter synchronized with loading,
/// buffering, pause/resume, and completion.
class StoryStreamVideoPlayer extends StatefulWidget {
  final String streamUrl;
  final StoryController controller;

  const StoryStreamVideoPlayer({
    super.key,
    required this.streamUrl,
    required this.controller,
  });

  @override
  State<StoryStreamVideoPlayer> createState() => _StoryStreamVideoPlayerState();
}

class _StoryStreamVideoPlayerState extends State<StoryStreamVideoPlayer> {
  VideoPlayerController? _videoController;
  StreamSubscription<PlaybackState>? _playbackSub;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _isAutoPaused = true;
  bool _userPaused = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    widget.controller.pause();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isInitialized && !_hasError) {
        _isAutoPaused = true;
        widget.controller.pause();
      }
    });
    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      final vc = _videoController;
      if (state == PlaybackState.pause) {
        if (!_isAutoPaused) {
          _userPaused = true;
        }
        if (vc != null && _isInitialized) {
          vc.pause();
        }
      } else if (state == PlaybackState.play) {
        if (!_isAutoPaused) {
          _userPaused = false;
        }
        if (vc != null && _isInitialized && !_isAutoPaused && !_userPaused) {
          vc.play();
        }
      }
    });
    _initPlayer();
  }

  void _onVideoTick() {
    final vc = _videoController;
    if (vc == null || !mounted || !_isInitialized) return;
    final value = vc.value;

    if (value.isBuffering && !_isAutoPaused && !_userPaused) {
      _isAutoPaused = true;
      widget.controller.pause();
    } else if (!value.isBuffering && _isAutoPaused) {
      _isAutoPaused = false;
      if (!_userPaused) {
        widget.controller.play();
      }
    }

    if (!_completedNotified &&
        value.duration > Duration.zero &&
        value.position >= value.duration &&
        !value.isPlaying) {
      _completedNotified = true;
      widget.controller.next();
    }
  }

  Future<void> _initPlayer() async {
    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.streamUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _videoController = controller;
      await controller.setLooping(false);
      controller.addListener(_onVideoTick);
      _isInitialized = true;
      _isAutoPaused = false;
      if (!_userPaused) {
        await controller.play();
        widget.controller.play();
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('[StoryStreamVideoPlayer] Stream error: $e');
      _isAutoPaused = false;
      if (mounted) {
        widget.controller.play();
        setState(() => _hasError = true);
      }
    }
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    _videoController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.circleAlert, color: context.colors.textMuted, size: 36),
              const SizedBox(height: 8),
              Text(
                'Video unavailable',
                style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isInitialized || _videoController == null) {
      return Container(
        color: Colors.black,
        child: Center(
          child: CircularProgressIndicator(
            color: context.colors.questBlue,
            strokeWidth: 2.5,
          ),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: _videoController!,
          builder: (context, value, _) {
            return Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: value.aspectRatio > 0 ? value.aspectRatio : 9 / 16,
                  child: VideoPlayer(_videoController!),
                ),
                if (value.isBuffering)
                  CircularProgressIndicator(
                    color: context.colors.questBlue,
                    strokeWidth: 2,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}