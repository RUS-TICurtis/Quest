part of '../story_viewer_modal_v2.dart';

class _StoryLocalVideoPlayer extends StatefulWidget {
  final String filePath;
  final StoryController controller;

  const _StoryLocalVideoPlayer({
    super.key,
    required this.filePath,
    required this.controller,
  });

  @override
  State<_StoryLocalVideoPlayer> createState() => _StoryLocalVideoPlayerState();
}

class _StoryLocalVideoPlayerState extends State<_StoryLocalVideoPlayer> {
  VideoPlayerController? _videoController;
  StreamSubscription<PlaybackState>? _playbackSub;
  bool _isInitialized = false;
  bool _isAutoPaused = true;
  bool _userPaused = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    widget.controller.setExternalClock(true);
    widget.controller.setLoading(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isInitialized) {
        _isAutoPaused = true;
        widget.controller.setExternalClock(true);
        widget.controller.setLoading(true);
      }
    });
    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      final vc = _videoController;
      if (state == PlaybackState.pause) {
        _userPaused = true;
        if (vc != null && _isInitialized) {
          vc.pause();
        }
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
      final file = File(widget.filePath);
      if (await file.exists()) {
        final controller = VideoPlayerController.file(file);
        _videoController = controller;
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        await controller.setLooping(false);
        controller.addListener(_onVideoTick);
        _isInitialized = true;
        _isAutoPaused = false;
        widget.controller.setLoading(false);
        if (!_userPaused) {
          await controller.play();
        }
        if (mounted) {
          setState(() {});
        }
      } else {
        _isAutoPaused = true;
        widget.controller.setLoading(true);
      }
    } catch (e) {
      debugPrint('[StoryViewer] Local video init error: $e');
      _isAutoPaused = true;
      if (mounted) {
        widget.controller.setLoading(true);
      }
    }
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _videoController == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: _videoController!.value.aspectRatio,
          child: VideoPlayer(_videoController!),
        ),
      ),
    );
  }
}