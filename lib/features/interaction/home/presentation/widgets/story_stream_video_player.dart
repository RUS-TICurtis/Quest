import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/core/widgets/quest_story_view.dart';
import 'package:video_player/video_player.dart';

/// Streams a remote story video via adaptive HLS (`720p` on cellular, `1080p`
/// on Wi-Fi) with an instant WebP/JPEG thumbnail placeholder, mute toggle,
/// retry button, and exact completion sync with [StoryController].
class StoryStreamVideoPlayer extends StatefulWidget {
  final String streamUrl;
  final String? thumbnailUrl;
  final StoryController controller;

  const StoryStreamVideoPlayer({
    super.key,
    required this.streamUrl,
    this.thumbnailUrl,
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
  bool _isMuted = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    widget.controller.setExternalClock(true);
    widget.controller.setLoading(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isInitialized && !_hasError) {
        _isAutoPaused = true;
        widget.controller.setExternalClock(true);
        widget.controller.setLoading(true);
      }
    });
    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      final vc = _videoController;
      if (state == PlaybackState.pause) {
        _userPaused = true;
        if (vc != null && _isInitialized) vc.pause();
      } else if (state == PlaybackState.play) {
        _userPaused = false;
        if (vc != null && _isInitialized && !_isAutoPaused) {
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

    if (value.isBuffering && !_isAutoPaused) {
      _isAutoPaused = true;
      widget.controller.setLoading(true);
    } else if (!value.isBuffering && _isAutoPaused) {
      _isAutoPaused = false;
      widget.controller.setLoading(false);
    }

    if (value.duration > Duration.zero) {
      final progress =
          value.position.inMilliseconds / value.duration.inMilliseconds;
      widget.controller.reportMediaProgress(progress);
    }

    if (!_completedNotified &&
        value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(milliseconds: 80) &&
        !value.isPlaying) {
      _completedNotified = true;
      widget.controller.reportMediaProgress(1.0);
      widget.controller.next();
    }
  }

  Future<void> _initPlayer() async {
    try {
      bool isCellular = false;
      try {
        final bool isDesktop = !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.macOS ||
                defaultTargetPlatform == TargetPlatform.linux);
        final results = await Connectivity().checkConnectivity();
        final isUnmetered = results.contains(ConnectivityResult.wifi) ||
            results.contains(ConnectivityResult.ethernet) ||
            (isDesktop &&
                !results.contains(ConnectivityResult.mobile) &&
                !results.contains(ConnectivityResult.none));
        isCellular = !isUnmetered;
      } catch (_) {}

      final optimizedUrl = MuxStreamUrlOptimizer.optimizeStreamUrl(
        widget.streamUrl,
        isCellular: isCellular,
      );

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(optimizedUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _videoController = controller;
      await controller.setLooping(false);
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      controller.addListener(_onVideoTick);
      _isInitialized = true;
      _isAutoPaused = false;
      widget.controller.setLoading(false);
      if (!_userPaused) {
        await controller.play();
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('[StoryStreamVideoPlayer] Stream error: $e');
      _isAutoPaused = true;
      if (mounted) {
        // Keep progress paused so Retry UI remains visible instead of flashing.
        widget.controller.setLoading(true);
        setState(() => _hasError = true);
      }
    }
  }

  void _retry() {
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    _videoController = null;
    setState(() {
      _hasError = false;
      _isInitialized = false;
      _completedNotified = false;
      _isAutoPaused = true;
    });
    widget.controller.setLoading(true);
    _initPlayer();
  }

  void _toggleMute() {
    HapticFeedback.selectionClick();
    setState(() => _isMuted = !_isMuted);
    _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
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
    final thumbUrl = MuxStreamUrlOptimizer.deriveThumbnailUrl(
      explicitThumbnail: widget.thumbnailUrl,
      videoUrl: widget.streamUrl,
    );

    if (_hasError) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.circleAlert,
                  color: context.colors.textMuted, size: 36),
              const SizedBox(height: 8),
              Text(
                'Video unavailable',
                style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _retry,
                icon: const Icon(LucideIcons.rotateCw,
                    color: Colors.white, size: 16),
                label: const Text('Retry', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isInitialized || _videoController == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),
          if (thumbUrl != null)
            CachedNetworkImage(
              memCacheWidth: 720,
              imageUrl: thumbUrl,
              fit: BoxFit.contain,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          Center(
            child: CircularProgressIndicator(
              color: context.colors.questBlue,
              strokeWidth: 2.5,
            ),
          ),
        ],
      );
    }

    final value = _videoController!.value;
    final aspect = value.aspectRatio > 0 ? value.aspectRatio : 9 / 16;

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          color: Colors.black,
          alignment: Alignment.center,
          child: AspectRatio(
            aspectRatio: aspect,
            child: VideoPlayer(_videoController!),
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 68,
          right: 16,
          child: GestureDetector(
            onTap: _toggleMute,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _isMuted ? LucideIcons.volumeX : LucideIcons.volume2,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
