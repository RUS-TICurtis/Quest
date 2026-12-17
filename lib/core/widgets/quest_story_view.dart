import 'dart:async';

import 'package:flutter/material.dart';

/// Playback state for [StoryController], replacing the `story_view` package.
enum PlaybackState { pause, play, next, previous }

/// Swipe direction for [StoryView.onVerticalSwipeComplete].
enum Direction { up, down }

/// Lightweight controller driving [StoryView] progress, pause/resume, and navigation.
class StoryController {
  final StreamController<PlaybackState> _playbackController =
      StreamController<PlaybackState>.broadcast();

  Stream<PlaybackState> get playbackNotifier => _playbackController.stream;

  void pause() => _emit(PlaybackState.pause);
  void play() => _emit(PlaybackState.play);
  void next() => _emit(PlaybackState.next);
  void previous() => _emit(PlaybackState.previous);

  void _emit(PlaybackState state) {
    if (!_playbackController.isClosed) {
      _playbackController.add(state);
    }
  }

  void dispose() {
    _playbackController.close();
  }
}

/// Story slide model compatible with Quest's story viewer and video players.
class StoryItem {
  final Widget view;
  final Duration duration;

  const StoryItem(
    this.view, {
    this.duration = const Duration(seconds: 5),
  });

  factory StoryItem.pageImage({
    Key? key,
    required String url,
    required StoryController controller,
    BoxFit imageFit = BoxFit.contain,
    Duration duration = const Duration(seconds: 5),
  }) {
    return StoryItem(
      _StoryImageSlide(
        key: key,
        imageProvider: NetworkImage(url),
        fit: imageFit,
        controller: controller,
      ),
      duration: duration,
    );
  }

  factory StoryItem.pageProviderImage(
    ImageProvider imageProvider, {
    Key? key,
    BoxFit imageFit = BoxFit.contain,
    Duration duration = const Duration(seconds: 5),
  }) {
    return StoryItem(
      Container(
        key: key,
        color: Colors.black,
        alignment: Alignment.center,
        child: Image(image: imageProvider, fit: imageFit),
      ),
      duration: duration,
    );
  }

  factory StoryItem.text({
    Key? key,
    required String title,
    required Color backgroundColor,
    Duration duration = const Duration(seconds: 5),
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

class _StoryImageSlide extends StatefulWidget {
  final ImageProvider imageProvider;
  final BoxFit fit;
  final StoryController controller;

  const _StoryImageSlide({
    super.key,
    required this.imageProvider,
    required this.fit,
    required this.controller,
  });

  @override
  State<_StoryImageSlide> createState() => _StoryImageSlideState();
}

class _StoryImageSlideState extends State<_StoryImageSlide> {
  bool _loaded = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: Image(
        image: widget.imageProvider,
        fit: widget.fit,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame != null && !_loaded) {
            _loaded = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.controller.play();
            });
          }
          return frame != null
              ? child
              : const CircularProgressIndicator(color: Colors.white);
        },
        errorBuilder: (_, _, _) => const Icon(
          Icons.broken_image_outlined,
          color: Colors.white54,
          size: 48,
        ),
      ),
    );
  }
}

/// Zero-dependency story viewer replacing `story_view`.
class StoryView extends StatefulWidget {
  final List<StoryItem> storyItems;
  final StoryController controller;
  final void Function(StoryItem item, int index)? onStoryShow;
  final VoidCallback? onComplete;
  final void Function(Direction? direction)? onVerticalSwipeComplete;

  const StoryView({
    super.key,
    required this.storyItems,
    required this.controller,
    this.onStoryShow,
    this.onComplete,
    this.onVerticalSwipeComplete,
  });

  @override
  State<StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends State<StoryView>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressController;
  StreamSubscription<PlaybackState>? _sub;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _advance(1);
        }
      });

    _sub = widget.controller.playbackNotifier.listen((state) {
      if (!mounted) return;
      switch (state) {
        case PlaybackState.pause:
          _progressController.stop();
        case PlaybackState.play:
          if (!_progressController.isAnimating &&
              _progressController.status != AnimationStatus.completed) {
            _progressController.forward();
          }
        case PlaybackState.next:
          _advance(1);
        case PlaybackState.previous:
          _advance(-1);
      }
    });

    _startSlide(0);
  }

  void _startSlide(int index) {
    if (widget.storyItems.isEmpty) return;
    setState(() => _index = index.clamp(0, widget.storyItems.length - 1));
    final item = widget.storyItems[_index];
    _progressController
      ..stop()
      ..duration = item.duration
      ..value = 0.0
      ..forward();
    widget.onStoryShow?.call(item, _index);
  }

  void _advance(int delta) {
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
    _sub?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.storyItems.isEmpty) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final width = MediaQuery.sizeOf(context).width;
        if (details.localPosition.dx < width * 0.3) {
          _advance(-1);
        } else {
          _advance(1);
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.storyItems[_index].view,
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Row(
                  children: List.generate(widget.storyItems.length, (i) {
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: AnimatedBuilder(
                          animation: _progressController,
                          builder: (_, _) {
                            final value = i < _index
                                ? 1.0
                                : (i == _index ? _progressController.value : 0.0);
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: value,
                                minHeight: 2.5,
                                backgroundColor: Colors.white24,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
