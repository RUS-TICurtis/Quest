import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_media_reply_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_video_player.dart';

/// Unified media item for [TelegramMediaGalleryViewer] (images, videos, GIFs).
class SharedMediaEntry {
  final String id;
  final String url;
  final bool isVideo;
  final String? caption;
  final String? senderName;
  final String? timestampLabel;
  final QuestMediaCategory category;

  const SharedMediaEntry({
    required this.id,
    required this.url,
    this.isVideo = false,
    this.caption,
    this.senderName,
    this.timestampLabel,
    this.category = QuestMediaCategory.images,
  });
}

/// Telegram-style swipeable shared media gallery viewer for chat rooms:
/// - Horizontal `PageView` across all room photos/videos + bottom thumbnail filmstrip
/// - Pinch-to-zoom (`1.0x–4.0x`) + focal-point double-tap zoom
/// - Vertical drag-to-dismiss with live backdrop opacity & smooth snap-back
/// - Desktop keyboard navigation (`←`, `→`, `Esc`) + inline reply, Save, Forward, and PiP video handoff
class TelegramMediaGalleryViewer extends ConsumerStatefulWidget {
  final List<SharedMediaEntry> items;
  final int initialIndex;
  final String? roomId;
  final void Function(SharedMediaEntry item)? onForward;
  final Future<void> Function(SharedMediaEntry item, String replyText)? onReply;

  const TelegramMediaGalleryViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.roomId,
    this.onForward,
    this.onReply,
  });

  static Future<void> open(
    BuildContext context, {
    required List<SharedMediaEntry> items,
    int initialIndex = 0,
    String? roomId,
    void Function(SharedMediaEntry item)? onForward,
    Future<void> Function(SharedMediaEntry item, String replyText)? onReply,
  }) {
    if (items.isEmpty) return Future.value();
    final safeIndex = initialIndex.clamp(0, items.length - 1);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.transparent,
        pageBuilder: (_, _, _) => TelegramMediaGalleryViewer(
          items: items,
          initialIndex: safeIndex,
          roomId: roomId,
          onForward: onForward,
          onReply: onReply,
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  ConsumerState<TelegramMediaGalleryViewer> createState() =>
      _TelegramMediaGalleryViewerState();
}

class _TelegramMediaGalleryViewerState
    extends ConsumerState<TelegramMediaGalleryViewer>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final TransformationController _transformCtrl;
  late final AnimationController _snapCtrl;
  late final Animation<double> _snapCurve;

  int _currentIndex = 0;
  double _dragOffset = 0.0;
  double _snapStart = 0.0;
  double _opacity = 1.0;
  bool _isDragging = false;
  bool _isZoomed = false;
  bool _showChrome = true;
  bool _isSaving = false;
  TapDownDetails? _lastDoubleTapDetails;

  SharedMediaEntry get _currentItem => widget.items[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    _transformCtrl = TransformationController()..addListener(_onZoomChanged);
    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..addListener(_onSnapTick);
    _snapCurve = CurvedAnimation(parent: _snapCtrl, curve: Curves.easeOutCubic);
  }

  void _onZoomChanged() {
    final zoomed = _transformCtrl.value.getMaxScaleOnAxis() > 1.05;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _onSnapTick() {
    if (!mounted) return;
    final current = _snapStart * (1.0 - _snapCurve.value);
    setState(() {
      _dragOffset = current;
      _opacity = (1.0 - (current.abs() / 360.0)).clamp(0.35, 1.0);
    });
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onZoomChanged);
    _transformCtrl.dispose();
    _snapCtrl.removeListener(_onSnapTick);
    _snapCtrl.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    final clamped = index.clamp(0, widget.items.length - 1);
    if (clamped == _currentIndex) return;
    HapticFeedback.selectionClick();
    _transformCtrl.value = Matrix4.identity();
    _pageController.animateToPage(
      clamped,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleDoubleTapZoom() {
    HapticFeedback.selectionClick();
    if (_transformCtrl.value.getMaxScaleOnAxis() > 1.2) {
      _transformCtrl.value = Matrix4.identity();
      return;
    }
    const scale = 2.4;
    final pos = _lastDoubleTapDetails?.localPosition;
    if (pos != null) {
      final tx = -pos.dx * (scale - 1);
      final ty = -pos.dy * (scale - 1);
      _transformCtrl.value = Matrix4.identity()
        ..translateByDouble(tx, ty, 0.0, 1.0)
        ..scaleByDouble(scale, scale, 1.0, 1.0);
    } else {
      _transformCtrl.value = Matrix4.identity()
        ..scaleByDouble(scale, scale, 1.0, 1.0);
    }
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (_isZoomed) return;
    if (_snapCtrl.isAnimating) _snapCtrl.stop();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isZoomed) return;
    setState(() {
      _isDragging = true;
      _dragOffset += details.delta.dy;
      _opacity = (1.0 - (_dragOffset.abs() / 360.0)).clamp(0.35, 1.0);
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    final velocity = details.primaryVelocity?.abs() ?? 0.0;
    if (_dragOffset.abs() > 130 || velocity > 900) {
      Navigator.of(context).pop();
      return;
    }
    _isDragging = false;
    _snapStart = _dragOffset;
    _snapCtrl.forward(from: 0.0);
  }

  Future<void> _saveCurrent() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      final item = _currentItem;
      final storage = ref.read(questMediaStorageProvider);
      final record = await storage.downloadAndStore(
        remoteUrl: item.url,
        category: item.isVideo ? QuestMediaCategory.video : item.category,
        ownerType: 'saved_media',
        ownerId: 'media_${item.id}',
        roomId: widget.roomId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(record != null ? 'Saved' : "Couldn't save media."),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save media.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openVideoPlayer(SharedMediaEntry item) {
    FullscreenVideoPlayer.open(
      context,
      videoUrl: item.url,
      caption: item.caption,
      roomId: widget.roomId,
      onShare: widget.onForward != null ? () => widget.onForward!(item) : null,
      onReply: widget.onReply != null
          ? (replyText) => widget.onReply!(item, replyText)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final item = _currentItem;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _goToPage(_currentIndex - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _goToPage(_currentIndex + 1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black.withValues(alpha: _opacity),
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => setState(() => _showChrome = !_showChrome),
                onVerticalDragStart: _onVerticalDragStart,
                onVerticalDragUpdate: _onVerticalDragUpdate,
                onVerticalDragEnd: _onVerticalDragEnd,
                onVerticalDragCancel: () =>
                    _onVerticalDragEnd(DragEndDetails()),
                child: Transform.translate(
                  offset: Offset(0, _dragOffset),
                  child: PageView.builder(
                    controller: _pageController,
                    physics: _isZoomed
                        ? const NeverScrollableScrollPhysics()
                        : const BouncingScrollPhysics(),
                    itemCount: widget.items.length,
                    onPageChanged: (idx) {
                      _transformCtrl.value = Matrix4.identity();
                      setState(() => _currentIndex = idx);
                    },
                    itemBuilder: (context, index) {
                      final entry = widget.items[index];
                      if (entry.isVideo) {
                        return Center(
                          child: GestureDetector(
                            onTap: () => _openVideoPlayer(entry),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: entry.url,
                                  fit: BoxFit.contain,
                                  errorWidget: (_, _, _) => Container(
                                    width: 220,
                                    height: 220,
                                    decoration: BoxDecoration(
                                      color: Colors.white10,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Icon(
                                      LucideIcons.video,
                                      color: Colors.white70,
                                      size: 48,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    LucideIcons.play,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return GestureDetector(
                        onDoubleTapDown: (d) => _lastDoubleTapDetails = d,
                        onDoubleTap: _toggleDoubleTapZoom,
                        child: InteractiveViewer(
                          transformationController: index == _currentIndex
                              ? _transformCtrl
                              : null,
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Center(
                            child: CachedNetworkImage(
                              imageUrl: entry.url,
                              fit: BoxFit.contain,
                              errorWidget: (_, _, _) => const Icon(
                                LucideIcons.imageOff,
                                color: Colors.white54,
                                size: 42,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              if (isDesktop && _showChrome && widget.items.length > 1) ...[
                if (_currentIndex > 0)
                  Positioned(
                    left: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IconButton(
                        tooltip: 'Previous',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black45,
                        ),
                        icon: const Icon(
                          LucideIcons.chevronLeft,
                          color: Colors.white,
                        ),
                        onPressed: () => _goToPage(_currentIndex - 1),
                      ),
                    ),
                  ),
                if (_currentIndex < widget.items.length - 1)
                  Positioned(
                    right: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IconButton(
                        tooltip: 'Next',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black45,
                        ),
                        icon: const Icon(
                          LucideIcons.chevronRight,
                          color: Colors.white,
                        ),
                        onPressed: () => _goToPage(_currentIndex + 1),
                      ),
                    ),
                  ),
              ],

              // Top Chrome
              AnimatedOpacity(
                opacity: _showChrome ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: !_showChrome,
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Close',
                              icon: const Icon(
                                LucideIcons.arrowLeft,
                                color: Colors.white,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    widget.items.length > 1
                                        ? '${_currentIndex + 1} of ${widget.items.length}'
                                        : (item.senderName ?? 'Media'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (item.timestampLabel != null &&
                                      item.timestampLabel!.isNotEmpty)
                                    Text(
                                      item.timestampLabel!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Save',
                              icon: _isSaving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.download,
                                      color: Colors.white,
                                    ),
                              onPressed: _isSaving ? null : _saveCurrent,
                            ),
                            if (widget.onForward != null)
                              IconButton(
                                tooltip: 'Forward',
                                icon: const Icon(
                                  LucideIcons.forward,
                                  color: Colors.white,
                                ),
                                onPressed: () => widget.onForward!(item),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom Caption, Thumbnail Strip & Reply Bar
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  opacity: _showChrome ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: !_showChrome,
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
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.caption != null &&
                                item.caption!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  8,
                                ),
                                child: Text(
                                  item.caption!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            if (widget.items.length > 1)
                              SizedBox(
                                height: 52,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 4,
                                  ),
                                  itemCount: widget.items.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 6),
                                  itemBuilder: (_, idx) {
                                    final thumb = widget.items[idx];
                                    final active = idx == _currentIndex;
                                    return GestureDetector(
                                      onTap: () => _goToPage(idx),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 150,
                                        ),
                                        width: active ? 46 : 38,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: active
                                                ? colors.questBlue
                                                : Colors.white24,
                                            width: active ? 2 : 0.8,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: CachedNetworkImage(
                                            imageUrl: thumb.url,
                                            memCacheWidth: 120,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) => Container(
                                              color: Colors.white12,
                                              child: Icon(
                                                thumb.isVideo
                                                    ? LucideIcons.play
                                                    : LucideIcons.image,
                                                size: 14,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            if (widget.onReply != null)
                              FullscreenMediaReplyBar(
                                onSendReply: (text) =>
                                    widget.onReply!(item, text),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
