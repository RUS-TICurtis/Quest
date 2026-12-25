import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/core/video/presentation/widgets/video_feed_scrubber.dart';
import 'package:quest/core/video/tiktok_scroll_physics.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

class VideoFeed<T> extends ConsumerStatefulWidget {
  final List<T> items;
  final String? Function(T item) urlBuilder;
  final String? Function(T item)? thumbnailBuilder;
  final void Function(T item)? onDoubleTap;
  final Widget Function(BuildContext context, T item, int index) overlayBuilder;
  final Widget Function(BuildContext context, T item, int index)?
      fallbackBuilder;
  final Axis scrollDirection;
  final void Function(int index)? onPageChanged;
  final int initialIndex;
  final bool isLoadingMore;
  final NotifierProvider<FeedVideoPool, int> poolProvider;

  const VideoFeed({
    super.key,
    required this.items,
    required this.urlBuilder,
    this.thumbnailBuilder,
    this.onDoubleTap,
    required this.overlayBuilder,
    this.fallbackBuilder,
    this.scrollDirection = Axis.vertical,
    this.onPageChanged,
    this.initialIndex = 0,
    this.isLoadingMore = false,
    required this.poolProvider,
  });

  @override
  ConsumerState<VideoFeed<T>> createState() => _VideoFeedState<T>();
}

class _VideoFeedState<T> extends ConsumerState<VideoFeed<T>>
    with WidgetsBindingObserver {
  late PageController _pageController;
  int _lastSyncedCount = 0;
  int _currentPage = 0;
  bool _isFastForwarding = false;
  DateTime _lastWheelStep = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentPage = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  void _stepPage(int delta) {
    if (!_pageController.hasClients || widget.items.isEmpty) return;
    final target = (_currentPage + delta).clamp(0, widget.items.length - 1);
    if (target == _currentPage) return;
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleCurrentPlayback(FeedVideoPool pool) {
    final controller = pool.getController(_currentPage);
    if (controller == null || !pool.isInitialized(_currentPage)) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final pool = ref.read(widget.poolProvider.notifier);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      pool.setGlobalPause(true);
    } else if (state == AppLifecycleState.resumed) {
      pool.setGlobalPause(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  String? _resolveThumbnail(T item, String? url) {
    final explicit = widget.thumbnailBuilder?.call(item);
    return MuxStreamUrlOptimizer.deriveThumbnailUrl(
      explicitThumbnail: explicit,
      videoUrl: url,
    );
  }

  void _precacheNextThumbnail(int index) {
    final nextIdx = index + 1;
    if (nextIdx >= widget.items.length || !mounted) return;
    final nextItem = widget.items[nextIdx];
    final thumb = _resolveThumbnail(nextItem, widget.urlBuilder(nextItem));
    if (thumb != null && thumb.isNotEmpty) {
      precacheImage(CachedNetworkImageProvider(thumb), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(widget.poolProvider);
    final pool = ref.watch(widget.poolProvider.notifier);

    // Sync URLs to pool
    if (widget.items.length != _lastSyncedCount && widget.items.isNotEmpty) {
      _lastSyncedCount = widget.items.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final urls = widget.items.map((e) => widget.urlBuilder(e) ?? '').toList();
          pool.setVideos(urls);
          _precacheNextThumbnail(widget.initialIndex);
        }
      });
    }

    final itemCount = widget.items.length;
    if (itemCount == 0) {
      return Center(
        child: CircularProgressIndicator(color: context.colors.questBlue),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _stepPage(1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () =>
              _stepPage(1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
              _stepPage(-1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () =>
              _stepPage(-1),
          const SingleActivator(LogicalKeyboardKey.space): () =>
              _toggleCurrentPlayback(pool),
          const SingleActivator(LogicalKeyboardKey.keyM): () =>
              pool.toggleMute(),
        },
        child: Focus(
          autofocus: true,
          child: Listener(
            onPointerSignal: (event) {
              if (widget.scrollDirection != Axis.vertical ||
                  event is! PointerScrollEvent) {
                return;
              }
              if (event.scrollDelta.dy.abs() < 18) return;
              final now = DateTime.now();
              if (now.difference(_lastWheelStep).inMilliseconds < 260) return;
              _lastWheelStep = now;
              _stepPage(event.scrollDelta.dy > 0 ? 1 : -1);
            },
            child: VisibilityDetector(
              key: ValueKey('video-feed-visibility-${widget.poolProvider.hashCode}'),
              onVisibilityChanged: (info) {
                pool.setGlobalPause(info.visibleFraction == 0);
              },
              child: PageView.builder(
                controller: _pageController,
                scrollDirection: widget.scrollDirection,
                physics: widget.scrollDirection == Axis.vertical
                    ? const TikTokScrollPhysics()
                    : null,
                itemCount: itemCount,
                onPageChanged: (index) {
                  _currentPage = index;
                  widget.onPageChanged?.call(index);
                  pool.onPageChanged(index);
                  _precacheNextThumbnail(index);
                },
          itemBuilder: (context, index) {
            final item = widget.items[index];
            final url = widget.urlBuilder(item);
            final thumbUrl = _resolveThumbnail(item, url);
            final hasVideo = url != null && url.isNotEmpty;
            final controller = pool.getController(index);
            final isInitialized = pool.isInitialized(index);
            final isError = pool.isError(index);

            return Stack(
              fit: StackFit.expand,
              children: [
                if (!hasVideo || isError)
                  if (widget.fallbackBuilder != null)
                    widget.fallbackBuilder!(context, item, index)
                  else
                    Container(color: Colors.black)
                else if (controller != null && isInitialized)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (controller.value.isPlaying) {
                        controller.pause();
                      } else {
                        controller.play();
                      }
                      setState(() {});
                    },
                    onDoubleTap: widget.onDoubleTap != null
                        ? () => widget.onDoubleTap!(item)
                        : null,
                    onLongPressStart: (_) {
                      HapticFeedback.lightImpact();
                      setState(() => _isFastForwarding = true);
                      pool.setPlaybackSpeed(2.0);
                    },
                    onLongPressEnd: (_) {
                      setState(() => _isFastForwarding = false);
                      pool.setPlaybackSpeed(1.0);
                    },
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (context, value, _) {
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            if (thumbUrl != null && thumbUrl.isNotEmpty)
                              CachedNetworkImage(
                                memCacheWidth: 720,
                                imageUrl: thumbUrl,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => const SizedBox.shrink(),
                              ),
                            Center(
                              child: AspectRatio(
                                aspectRatio: value.aspectRatio > 0
                                    ? value.aspectRatio
                                    : 9 / 16,
                                child: VideoPlayer(controller),
                              ),
                            ),
                            if (value.isBuffering)
                              Center(
                                child: CircularProgressIndicator(
                                  color: context.colors.questBlue,
                                  strokeWidth: 2.5,
                                ),
                              )
                            else if (!value.isPlaying)
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: const BoxDecoration(
                                    color: Colors.black45,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    LucideIcons.play,
                                    size: 56,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  )
                else
                  Stack(
                    fit: StackFit.expand,
                    children: [
                      if (thumbUrl != null && thumbUrl.isNotEmpty)
                        CachedNetworkImage(
                          memCacheWidth: 720,
                          imageUrl: thumbUrl,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                      Center(
                        child: CircularProgressIndicator(
                          color: context.colors.questBlue,
                        ),
                      ),
                    ],
                  ),

                // Feature Overlay
                widget.overlayBuilder(context, item, index),

                // 2x Speed Pill Indicator
                if (_isFastForwarding)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 16,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.fastForward,
                                color: Colors.white, size: 14),
                            SizedBox(width: 6),
                            Text(
                              '2× Speed',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Floating Mute / Unmute Toggle
                if (hasVideo && controller != null && isInitialized)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 12,
                    right: 16,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        pool.toggleMute();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          pool.isMuted
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),

                // Bottom Interactive Seek Scrubber
                if (hasVideo && controller != null && isInitialized)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: MediaQuery.of(context).padding.bottom + 2,
                    child: VideoFeedScrubber(controller: controller),
                  ),

                // Pagination Loader
                if (widget.isLoadingMore && index == itemCount - 1)
                  Positioned(
                    bottom: widget.scrollDirection == Axis.vertical ? 16 : null,
                    right: widget.scrollDirection == Axis.horizontal
                        ? 16
                        : null,
                    left: widget.scrollDirection == Axis.vertical ? 0 : null,
                    top: widget.scrollDirection == Axis.horizontal ? 0 : null,
                    child: const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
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
    );
  }
}
