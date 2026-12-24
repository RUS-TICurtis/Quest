import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_media_reply_bar.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Fullscreen interactive viewer for chat images, GIFs, and stickers.
///
/// Features:
/// - Hero transition from chat bubble
/// - Pinch-to-zoom (`0.5x–4.0x`) & double-tap zoom toggle
/// - Vertical drag-to-dismiss with dynamic backdrop opacity
/// - Save to Quest Storage (`Quest/Media/...`) & Forward/Share actions
class FullscreenImageViewer extends ConsumerStatefulWidget {
  final String imageUrl;
  final String? heroTag;
  final String? caption;
  final String? roomId;
  final QuestMediaCategory category;
  final VoidCallback? onShare;
  final Future<void> Function(String replyText)? onReply;

  const FullscreenImageViewer({
    super.key,
    required this.imageUrl,
    this.heroTag,
    this.caption,
    this.roomId,
    this.category = QuestMediaCategory.images,
    this.onShare,
    this.onReply,
  });

  static Future<void> open(
    BuildContext context, {
    required String imageUrl,
    String? heroTag,
    String? caption,
    String? roomId,
    QuestMediaCategory category = QuestMediaCategory.images,
    VoidCallback? onShare,
    Future<void> Function(String replyText)? onReply,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.transparent,
        pageBuilder: (_, _, _) => FullscreenImageViewer(
          imageUrl: imageUrl,
          heroTag: heroTag,
          caption: caption,
          roomId: roomId,
          category: category,
          onShare: onShare,
          onReply: onReply,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  ConsumerState<FullscreenImageViewer> createState() =>
      _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends ConsumerState<FullscreenImageViewer>
    with SingleTickerProviderStateMixin {
  late final TransformationController _transformCtrl;
  late final AnimationController _snapCtrl;
  Animation<Offset>? _snapAnimation;

  double _dragOffset = 0;
  double _opacity = 1.0;
  bool _isDragging = false;
  bool _showChrome = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _transformCtrl = TransformationController();
    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    _snapCtrl.dispose();
    super.dispose();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_transformCtrl.value.getMaxScaleOnAxis() > 1.05) return;
    setState(() {
      _isDragging = true;
      _dragOffset += details.delta.dy;
      _opacity = (1 - (_dragOffset.abs() / 380)).clamp(0.35, 1.0);
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    if (_dragOffset.abs() > 140) {
      Navigator.of(context).pop();
      return;
    }
    _snapAnimation = Tween<Offset>(
      begin: Offset(0, _dragOffset),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _snapCtrl, curve: Curves.easeOutCubic));
    _snapCtrl.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() {
        _dragOffset = 0;
        _opacity = 1.0;
        _isDragging = false;
      });
    });
  }

  void _toggleDoubleTapZoom() {
    HapticFeedback.selectionClick();
    final isZoomed = _transformCtrl.value.getMaxScaleOnAxis() > 1.2;
    setState(() {
      _transformCtrl.value = isZoomed
          ? Matrix4.identity()
          : (Matrix4.identity()..scaleByDouble(2.4, 2.4, 1.0, 1.0));
    });
  }

  Future<void> _saveToLocalStorage() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      final storage = ref.read(questMediaStorageProvider);
      final record = await storage.downloadAndStore(
        remoteUrl: widget.imageUrl,
        category: widget.category,
        ownerType: 'saved_media',
        ownerId: 'img_${widget.imageUrl.hashCode.abs()}',
        roomId: widget.roomId,
      );
      if (!mounted) return;
      final colors = context.colors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record != null
                ? 'Saved to Quest/${widget.category.folderName}'
                : 'Could not save media on this platform',
          ),
          backgroundColor: record != null ? colors.emerald : colors.crimson,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: _opacity),
      body: Stack(
        children: [
          Center(
            child: GestureDetector(
              onTap: () => setState(() => _showChrome = !_showChrome),
              onDoubleTap: _toggleDoubleTapZoom,
              onVerticalDragUpdate: _onVerticalDragUpdate,
              onVerticalDragEnd: _onVerticalDragEnd,
              child: AnimatedBuilder(
                animation: _snapCtrl,
                builder: (context, child) {
                  final offset = _isDragging
                      ? Offset(0, _dragOffset)
                      : (_snapAnimation?.value ?? Offset.zero);
                  return Transform.translate(offset: offset, child: child);
                },
                child: InteractiveViewer(
                  transformationController: _transformCtrl,
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Hero(
                    tag: widget.heroTag ?? widget.imageUrl,
                    child: CachedNetworkImage(
                      memCacheWidth: 1080,
                      imageUrl: widget.imageUrl,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                      placeholder: (_, _) => const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                      errorWidget: (_, _, _) => const Center(
                        child: Icon(
                          LucideIcons.imageOff,
                          color: Colors.white54,
                          size: 48,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Top bar chrome
          if (_showChrome)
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
                          tooltip: 'Save to Quest Storage',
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
                                  color: Colors.white, size: 22),
                          onPressed: _saveToLocalStorage,
                        ),
                        if (widget.onShare != null)
                          IconButton(
                            tooltip: 'Forward / Share',
                            icon: const Icon(LucideIcons.share2,
                                color: Colors.white, size: 22),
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

          // Bottom Caption + Reply Bar
          if (_showChrome &&
              ((widget.caption != null && widget.caption!.isNotEmpty) ||
                  widget.onReply != null))
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.caption != null && widget.caption!.isNotEmpty)
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        48,
                        20,
                        widget.onReply != null ? 8 : 28,
                      ),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black87, Colors.transparent],
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        bottom: widget.onReply == null,
                        child: Text(
                          widget.caption!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  if (widget.onReply != null)
                    FullscreenMediaReplyBar(onSendReply: widget.onReply!),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
