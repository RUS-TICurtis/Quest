import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/floating_pip_video_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_media_reply_bar.dart';
import 'package:video_player/video_player.dart';

/// Fullscreen video player with scrubber, skip ±10s, mute, playback speed,
/// Save to Quest Video, Share/Forward, and draggable Picture-in-Picture (PiP).
class FullscreenVideoPlayer extends ConsumerStatefulWidget {
  final String videoUrl;
  final String? caption;
  final String? roomId;
  final VideoPlayerController? existingController;
  final VoidCallback? onShare;
  final Future<void> Function(String replyText)? onReply;

  const FullscreenVideoPlayer({
    super.key,
    required this.videoUrl,
    this.caption,
    this.roomId,
    this.existingController,
    this.onShare,
    this.onReply,
  });

  static Future<void> open(
    BuildContext context, {
    required String videoUrl,
    String? caption,
    String? roomId,
    VideoPlayerController? existingController,
    VoidCallback? onShare,
    Future<void> Function(String replyText)? onReply,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FullscreenVideoPlayer(
          videoUrl: videoUrl,
          caption: caption,
          roomId: roomId,
          existingController: existingController,
          onShare: onShare,
          onReply: onReply,
        ),
      ),
    );
  }

  @override
  ConsumerState<FullscreenVideoPlayer> createState() =>
      _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends ConsumerState<FullscreenVideoPlayer> {
  static const List<double> _speeds = [1.0, 1.25, 1.5, 2.0];

  late VideoPlayerController _controller;
  bool _isLoading = true;
  bool _hasError = false;
  bool _showControls = true;
  bool _showPulse = false;
  bool _isSaving = false;
  bool _handedOffToPip = false;
  int _speedIndex = 0;

  Timer? _hideTimer;
  Timer? _pulseTimer;

  @override
  void initState() {
    super.initState();
    PipVideoManager.instance.dismiss(disposeController: true);
    _initController();
    _scheduleHideControls();
  }

  Future<void> _initController() async {
    try {
      if (widget.existingController != null &&
          widget.existingController!.value.isInitialized) {
        _controller = widget.existingController!;
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final isRemote = widget.videoUrl.startsWith('http://') ||
          widget.videoUrl.startsWith('https://');
      _controller = isRemote
          ? VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
          : VideoPlayerController.file(File(widget.videoUrl));

      await _controller.initialize();
      await _controller.setLooping(false);
      await _controller.play();
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('[FullscreenVideoPlayer] Init error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isInitialized && _controller.value.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  void _togglePlayPause() {
    if (!_controller.value.isInitialized) return;
    HapticFeedback.selectionClick();
    if (_controller.value.isPlaying) {
      _controller.pause();
    } else {
      final dur = _controller.value.duration;
      if (dur > Duration.zero && _controller.value.position >= dur) {
        _controller.seekTo(Duration.zero);
      }
      _controller.play();
    }
    setState(() {
      _showPulse = true;
      _showControls = true;
    });
    _pulseTimer?.cancel();
    _pulseTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _showPulse = false);
    });
    _scheduleHideControls();
  }

  void _skip(Duration delta) {
    if (!_controller.value.isInitialized) return;
    HapticFeedback.selectionClick();
    final target = _controller.value.position + delta;
    final dur = _controller.value.duration;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > dur ? dur : target);
    _controller.seekTo(clamped);
    _scheduleHideControls();
  }

  void _cycleSpeed() {
    if (!_controller.value.isInitialized) return;
    HapticFeedback.selectionClick();
    setState(() => _speedIndex = (_speedIndex + 1) % _speeds.length);
    _controller.setPlaybackSpeed(_speeds[_speedIndex]);
    _scheduleHideControls();
  }

  void _enterPip() {
    if (!_controller.value.isInitialized) return;
    HapticFeedback.mediumImpact();
    _handedOffToPip = true;
    final navContext = Navigator.of(context).context;
    final videoUrl = widget.videoUrl;
    final caption = widget.caption;
    final roomId = widget.roomId;
    final onShare = widget.onShare;
    final ctrl = _controller;

    Navigator.of(context).pop();
    PipVideoManager.instance.show(
      context: navContext,
      controller: ctrl,
      onExpand: () {
        FullscreenVideoPlayer.open(
          navContext,
          videoUrl: videoUrl,
          caption: caption,
          roomId: roomId,
          existingController: ctrl,
          onShare: onShare,
        );
      },
    );
  }

  Future<void> _saveVideo() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      final storage = ref.read(questMediaStorageProvider);
      final record = await storage.downloadAndStore(
        remoteUrl: widget.videoUrl,
        category: QuestMediaCategory.video,
        ownerType: 'saved_media',
        ownerId: 'vid_${widget.videoUrl.hashCode.abs()}',
        roomId: widget.roomId,
      );
      if (!mounted) return;
      final colors = context.colors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record != null
                ? 'Saved to Quest/Quest Video'
                : 'Could not save video on this platform',
          ),
          backgroundColor: record != null ? colors.emerald : colors.crimson,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _pulseTimer?.cancel();
    if (!_handedOffToPip) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (!_isLoading && !_hasError)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                if (!value.isInitialized) return const SizedBox.shrink();
                return GestureDetector(
                  onTap: _toggleControls,
                  onDoubleTap: _togglePlayPause,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: value.aspectRatio > 0
                          ? value.aspectRatio
                          : 9 / 16,
                      child: VideoPlayer(_controller),
                    ),
                  ),
                );
              },
            ),

          if (_isLoading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),

          if (_hasError)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.circleAlert,
                      color: Colors.redAccent, size: 46),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to play video',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _hasError = false;
                        _isLoading = true;
                      });
                      _controller.dispose();
                      _initController();
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),

          // Transient center pulse
          if (!_isLoading && !_hasError)
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showPulse ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _controller.value.isPlaying
                          ? LucideIcons.play
                          : LucideIcons.pause,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),

          // Top & Bottom Controls Overlay
          if (_showControls && !_isLoading && !_hasError) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.transparent],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(LucideIcons.x,
                              color: Colors.white, size: 24),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Picture-in-Picture',
                          icon: const Icon(LucideIcons.pictureInPicture2,
                              color: Colors.white, size: 21),
                          onPressed: _enterPip,
                        ),
                        IconButton(
                          tooltip: 'Save to Quest Video',
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.download,
                                  color: Colors.white, size: 21),
                          onPressed: _saveVideo,
                        ),
                        if (widget.onShare != null)
                          IconButton(
                            tooltip: 'Forward / Share',
                            icon: const Icon(LucideIcons.share2,
                                color: Colors.white, size: 21),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              widget.onShare!();
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Colors.black87],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        final pos = value.position;
                        final dur = value.duration;
                        final progress = dur.inMilliseconds > 0
                            ? (pos.inMilliseconds / dur.inMilliseconds)
                                .clamp(0.0, 1.0)
                            : 0.0;
                        final isMuted = value.volume == 0;

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.caption != null &&
                                widget.caption!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  widget.caption!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            SliderTheme(
                              data: const SliderThemeData(
                                trackHeight: 3,
                                thumbShape: RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                                overlayShape: RoundSliderOverlayShape(
                                  overlayRadius: 12,
                                ),
                                activeTrackColor: Colors.white,
                                inactiveTrackColor: Colors.white30,
                                thumbColor: Colors.white,
                              ),
                              child: Slider(
                                value: progress,
                                onChanged: (v) {
                                  final ms =
                                      (v * dur.inMilliseconds).round();
                                  _controller.seekTo(
                                    Duration(milliseconds: ms),
                                  );
                                  _scheduleHideControls();
                                },
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  '${_fmt(pos)} / ${_fmt(dur)}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'Rewind 10s',
                                  icon: const Icon(LucideIcons.rotateCcw,
                                      color: Colors.white, size: 19),
                                  onPressed: () =>
                                      _skip(const Duration(seconds: -10)),
                                ),
                                IconButton(
                                  tooltip: value.isPlaying ? 'Pause' : 'Play',
                                  icon: Icon(
                                    value.isPlaying
                                        ? LucideIcons.pause
                                        : LucideIcons.play,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                  onPressed: _togglePlayPause,
                                ),
                                IconButton(
                                  tooltip: 'Forward 10s',
                                  icon: const Icon(LucideIcons.rotateCw,
                                      color: Colors.white, size: 19),
                                  onPressed: () =>
                                      _skip(const Duration(seconds: 10)),
                                ),
                                IconButton(
                                  tooltip: isMuted ? 'Unmute' : 'Mute',
                                  icon: Icon(
                                    isMuted
                                        ? LucideIcons.volumeX
                                        : LucideIcons.volume2,
                                    color: Colors.white,
                                    size: 19,
                                  ),
                                  onPressed: () {
                                    _controller.setVolume(isMuted ? 1.0 : 0.0);
                                    _scheduleHideControls();
                                  },
                                ),
                                TextButton(
                                  onPressed: _cycleSpeed,
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(40, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                  ),
                                  child: Text(
                                    '${_speeds[_speedIndex]}x',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                ],
                              ),
                              if (widget.onReply != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: FullscreenMediaReplyBar(
                                    onSendReply: widget.onReply!,
                                  ),
                                ),
                            ],
                          );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
