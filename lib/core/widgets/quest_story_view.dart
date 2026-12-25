import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quest/core/widgets/story/story_image_slide.dart';
import 'package:quest/core/widgets/story/story_segmented_progress_bar.dart';

/// Playback state for [StoryController], replacing the `story_view` package.
enum PlaybackState { pause, play, next, previous }

/// Swipe direction for [StoryView.onVerticalSwipeComplete].
enum Direction { up, down }

/// Lightweight controller driving [StoryView] progress, pause/resume,
/// load-gating, external media-clock sync, and slide navigation.
class StoryController {
  final StreamController<PlaybackState> _playbackController =
      StreamController<PlaybackState>.broadcast(sync: true);
  final StreamController<bool> _loadingController =
      StreamController<bool>.broadcast(sync: true);
  final StreamController<bool> _externalClockController =
      StreamController<bool>.broadcast(sync: true);
  final StreamController<double> _mediaProgressController =
      StreamController<double>.broadcast(sync: true);

  Stream<PlaybackState> get playbackNotifier => _playbackController.stream;
  Stream<bool> get loadingNotifier => _loadingController.stream;
  Stream<bool> get externalClockNotifier => _externalClockController.stream;
  Stream<double> get mediaProgressNotifier => _mediaProgressController.stream;

  void pause() => _emit(PlaybackState.pause);
  void play() => _emit(PlaybackState.play);
  void next() => _emit(PlaybackState.next);
  void previous() => _emit(PlaybackState.previous);

  /// Pauses or resumes the active slide timer while media downloads/buffers,
  /// without clobbering an explicit user pause.
  void setLoading(bool isLoading) {
    if (!_loadingController.isClosed) {
      _loadingController.add(isLoading);
    }
  }

  /// Switches the active slide into external-clock mode (used by video/audio
  /// players so the trackbar tracks native `position / duration` with zero drift).
  void setExternalClock(bool enabled) {
    if (!_externalClockController.isClosed) {
      _externalClockController.add(enabled);
    }
  }

  /// Reports normalized `[0.0, 1.0]` playback progress from a native media clock.
  void reportMediaProgress(double progress) {
    if (!_mediaProgressController.isClosed) {
      _mediaProgressController.add(progress.clamp(0.0, 1.0));
    }
  }

  void _emit(PlaybackState state) {
    if (!_playbackController.isClosed) {
      _playbackController.add(state);
    }
  }

  void dispose() {
    _playbackController.close();
    _loadingController.close();
    _externalClockController.close();
    _mediaProgressController.close();
  }
}

/// Story slide model compatible with Quest's story viewer and video players.
class StoryItem {
  final Widget view;
  final Duration duration;

  const StoryItem(
    this.view, {
    this.duration = const Duration(seconds: 7),
  });

  factory StoryItem.pageImage({
    Key? key,
    required String url,
    required StoryController controller,
    BoxFit? imageFit,
    Duration duration = const Duration(seconds: 7),
  }) {
    return StoryItem(
      StoryImageSlide(
        key: key,
        imageUrl: url,
        explicitFit: imageFit,
        onLoadingChanged: controller.setLoading,
      ),
      duration: duration,
    );
  }

  factory StoryItem.pageProviderImage(
    ImageProvider imageProvider, {
    Key? key,
    StoryController? controller,
    BoxFit? imageFit,
    Duration duration = const Duration(seconds: 7),
  }) {
    return StoryItem(
      StoryImageSlide(
        key: key,
        imageProvider: imageProvider,
        explicitFit: imageFit,
        onLoadingChanged: controller?.setLoading,
      ),
      duration: duration,
    );
  }

  factory StoryItem.localImage({
    Key? key,
    required String filePath,
    required StoryController controller,
    BoxFit? imageFit,
    Duration duration = const Duration(seconds: 7),
  }) {
    return StoryItem(
      StoryImageSlide(
        key: key,
        localFilePath: filePath,
        explicitFit: imageFit,
        onLoadingChanged: controller.setLoading,
      ),
      duration: duration,
    );
  }

  factory StoryItem.text({
    Key? key,
    required String title,
    required Color backgroundColor,
    Duration duration = const Duration(seconds: 7),
  }) {
    return StoryItem(
      Container(
        key: key,
        color: backgroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        alignment: Alignment.center,
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ),
      duration: duration,
    );
  }
}

/// Zero-dependency story viewer with load-gated image timers, zero-drift
/// external video clock sync, and >= 25% seen-state threshold reporting.
class StoryView extends StatefulWidget {
  final List<StoryItem> storyItems;
  final StoryController controller;
  final int initialIndex;
  final void Function(StoryItem item, int index)? onStoryShow;
  final void Function(StoryItem item, int index)? onStorySeenThreshold;
  final VoidCallback? onComplete;
  final void Function(Direction? direction)? onVerticalSwipeComplete;

  /// When `false`, gestures (tap/long-press/swipe) are delegated to an outer
  /// [StoryGestureWrapper].
  final bool handleGestures;

  /// Fades the top segmented trackbar (e.g. during long-press clean view).
  final bool hideChrome;

  const StoryView({
    super.key,
    required this.storyItems,
    required this.controller,
    this.initialIndex = 0,
    this.onStoryShow,
    this.onStorySeenThreshold,
    this.onComplete,
    this.onVerticalSwipeComplete,
    this.handleGestures = true,
    this.hideChrome = false,
  });

  @override
  State<StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends State<StoryView>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressController;
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0.0);

  StreamSubscription<PlaybackState>? _playbackSub;
  StreamSubscription<bool>? _loadingSub;
  StreamSubscription<bool>? _externalClockSub;
  StreamSubscription<double>? _mediaProgressSub;

  int _index = 0;
  bool _userPaused = false;
  bool _isLoading = false;
  bool _useExternalClock = false;
  bool _seenReportedForSlide = false;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(vsync: this)
      ..addListener(() {
        if (_useExternalClock) return;
        _updateProgress(_progressController.value);
      })
      ..addStatusListener((status) {
        if (!_useExternalClock && status == AnimationStatus.completed) {
          _advance(1, explicitUserTap: false);
        }
      });

    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      if (!mounted) return;
      switch (state) {
        case PlaybackState.pause:
          _userPaused = true;
          _progressController.stop();
        case PlaybackState.play:
          _userPaused = false;
          _maybeResumeInternalClock();
        case PlaybackState.next:
          _advance(1, explicitUserTap: true);
        case PlaybackState.previous:
          _advance(-1, explicitUserTap: false);
      }
    });

    _loadingSub = widget.controller.loadingNotifier.listen((loading) {
      if (!mounted) return;
      _isLoading = loading;
      if (loading) {
        _progressController.stop();
      } else {
        _maybeResumeInternalClock();
      }
    });

    _externalClockSub = widget.controller.externalClockNotifier.listen((ext) {
      if (!mounted) return;
      _useExternalClock = ext;
      if (ext) {
        _progressController.stop();
      } else {
        _maybeResumeInternalClock();
      }
    });

    _mediaProgressSub = widget.controller.mediaProgressNotifier.listen((value) {
      if (!mounted) return;
      _useExternalClock = true;
      _progressController.stop();
      _updateProgress(value);
    });

    _startSlide(widget.initialIndex);
  }

  void _maybeResumeInternalClock() {
    if (_useExternalClock || _userPaused || _isLoading) return;
    if (!_progressController.isAnimating &&
        _progressController.status != AnimationStatus.completed) {
      _progressController.forward();
    }
  }

  void _updateProgress(double value) {
    final clamped = value.clamp(0.0, 1.0);
    _progressNotifier.value = clamped;
    if (!_seenReportedForSlide &&
        clamped >= 0.25 &&
        _index >= 0 &&
        _index < widget.storyItems.length) {
      _seenReportedForSlide = true;
      widget.onStorySeenThreshold?.call(widget.storyItems[_index], _index);
    }
  }

  void _startSlide(int index) {
    if (widget.storyItems.isEmpty) return;
    final clampedIndex = index.clamp(0, widget.storyItems.length - 1);
    setState(() => _index = clampedIndex);
    final item = widget.storyItems[_index];
    _isLoading = false;
    _useExternalClock = false;
    _seenReportedForSlide = false;
    _progressNotifier.value = 0.0;
    _progressController
      ..stop()
      ..duration = item.duration
      ..value = 0.0;

    if (!_userPaused) {
      _progressController.forward();
    }
    widget.onStoryShow?.call(item, _index);
  }

  void _advance(int delta, {required bool explicitUserTap}) {
    if (explicitUserTap &&
        delta > 0 &&
        !_seenReportedForSlide &&
        _index >= 0 &&
        _index < widget.storyItems.length) {
      _seenReportedForSlide = true;
      widget.onStorySeenThreshold?.call(widget.storyItems[_index], _index);
    }

    final next = _index + delta;
    if (next < 0) {
      _startSlide(0);
      return;
    }
    if (next >= widget.storyItems.length) {
      widget.onComplete?.call();
      return;
    }
    _startSlide(next);
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _loadingSub?.cancel();
    _externalClockSub?.cancel();
    _mediaProgressSub?.cancel();
    _progressController.dispose();
    _progressNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.storyItems.isEmpty) return const SizedBox.shrink();

    final content = Stack(
      fit: StackFit.expand,
      children: [
        widget.storyItems[_index].view,
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: widget.hideChrome ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: StorySegmentedProgressBar(
                    segmentCount: widget.storyItems.length,
                    currentIndex: _index,
                    activeProgress: _progressNotifier,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (!widget.handleGestures) {
      return content;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final width = MediaQuery.sizeOf(context).width;
        if (details.localPosition.dx < width * 0.28) {
          _advance(-1, explicitUserTap: true);
        } else {
          _advance(1, explicitUserTap: true);
        }
      },
      onLongPressStart: (_) => widget.controller.pause(),
      onLongPressEnd: (_) => widget.controller.play(),
      onVerticalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v > 250) {
          widget.onVerticalSwipeComplete?.call(Direction.down);
        } else if (v < -250) {
          widget.onVerticalSwipeComplete?.call(Direction.up);
        }
      },
      child: content,
    );
  }
}
