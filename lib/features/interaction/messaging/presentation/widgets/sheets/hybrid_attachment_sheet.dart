import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/inline_markdown_editing_controller.dart';

enum HybridAttachmentCategory { gallery, file, location, poll, profile }

/// Single media file selected from [HybridAttachmentSheet].
class SelectedChatMedia {
  final String path;
  final bool isVideo;

  const SelectedChatMedia({
    required this.path,
    required this.isVideo,
  });
}

/// Payload emitted when the user taps Send on selected gallery items.
class HybridMediaSelectionPayload {
  final List<SelectedChatMedia> items;
  final String caption;
  final bool isHd;
  final bool isSpoiler;
  final bool isViewOnce;

  const HybridMediaSelectionPayload({
    required this.items,
    required this.caption,
    required this.isHd,
    required this.isSpoiler,
    required this.isViewOnce,
  });
}

/// Telegram × WhatsApp Unified Draggable Attachment Bottom Sheet (`58% -> 95%`):
/// - Immediate 3-column camera roll (`photo_manager`) with top-left Camera tile
///   and numbered multi-select badges (`1..30`).
/// - Contextual Caption & Modifiers bar (`HD`, `Spoiler Blur`, `View Once ①`
///   for single items) sliding up when 1+ items are selected.
/// - Bottom Category Tabs (`Gallery`, `File`, `Location`, `Poll`, `Profile`)
///   when no media is selected.
class HybridAttachmentSheet extends StatefulWidget {
  final VoidCallback onOpenCamera;
  final VoidCallback onPickSystemGallery;
  final ValueChanged<HybridAttachmentCategory> onSelectCategory;
  final ValueChanged<HybridMediaSelectionPayload> onSendMedia;

  /// Optional test-only asset IDs & thumbnail builder to exercise multi-select
  /// without platform `photo_manager` calls.
  final List<String>? testAssetIds;
  final Widget Function(BuildContext, String id)? testThumbnailBuilder;

  const HybridAttachmentSheet({
    super.key,
    required this.onOpenCamera,
    required this.onPickSystemGallery,
    required this.onSelectCategory,
    required this.onSendMedia,
    this.testAssetIds,
    this.testThumbnailBuilder,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onOpenCamera,
    required VoidCallback onPickSystemGallery,
    required ValueChanged<HybridAttachmentCategory> onSelectCategory,
    required ValueChanged<HybridMediaSelectionPayload> onSendMedia,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HybridAttachmentSheet(
        onOpenCamera: () {
          Navigator.pop(ctx);
          onOpenCamera();
        },
        onPickSystemGallery: () {
          Navigator.pop(ctx);
          onPickSystemGallery();
        },
        onSelectCategory: (cat) {
          Navigator.pop(ctx);
          onSelectCategory(cat);
        },
        onSendMedia: (payload) {
          Navigator.pop(ctx);
          onSendMedia(payload);
        },
      ),
    );
  }

  @override
  State<HybridAttachmentSheet> createState() => _HybridAttachmentSheetState();
}

class _HybridAttachmentSheetState extends State<HybridAttachmentSheet> {
  static const int _maxSelection = 30;
  static const int _pageSize = 48;

  final List<String> _selectedIds = [];
  final Map<String, AssetEntity> _entityById = {};
  final Map<String, Uint8List?> _thumbCache = {};
  final List<AssetEntity> _assets = [];
  final InlineMarkdownEditingController _captionController =
      InlineMarkdownEditingController();

  AssetPathEntity? _recentAlbum;
  bool _isLoading = false;
  bool _permissionDenied = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isSending = false;
  int _page = 0;

  bool _isHd = false;
  bool _isSpoiler = false;
  bool _isViewOnce = false;
  HybridAttachmentCategory _activeTab = HybridAttachmentCategory.gallery;

  bool get _supportsNativeGallery =>
      widget.testAssetIds == null &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_supportsNativeGallery) {
      _loadGallery();
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _loadGallery() async {
    setState(() {
      _isLoading = true;
      _permissionDenied = false;
    });
    final perm = await PhotoManager.requestPermissionExtend();
    if (!mounted) return;
    if (!perm.hasAccess) {
      setState(() {
        _isLoading = false;
        _permissionDenied = true;
      });
      return;
    }

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    if (!mounted) return;
    _recentAlbum = albums.isNotEmpty ? albums.first : null;
    _assets.clear();
    _page = 0;
    _hasMore = _recentAlbum != null;
    if (_recentAlbum != null) {
      await _loadMore();
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadMore() async {
    if (_recentAlbum == null || _isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    try {
      final batch = await _recentAlbum!.getAssetListPaged(
        page: _page,
        size: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        for (final a in batch) {
          _entityById[a.id] = a;
        }
        _assets.addAll(batch);
        _page++;
        _hasMore = batch.length == _pageSize;
      });
    } finally {
      _isLoadingMore = false;
    }
  }

  void _toggleSelection(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else if (_selectedIds.length < _maxSelection) {
        _selectedIds.add(id);
      }
      if (_selectedIds.length != 1) {
        _isViewOnce = false;
      }
    });
  }

  Future<void> _handleSendSelected() async {
    if (_selectedIds.isEmpty || _isSending) return;
    setState(() => _isSending = true);

    final resolved = <SelectedChatMedia>[];
    if (widget.testAssetIds != null) {
      for (final id in _selectedIds) {
        resolved.add(SelectedChatMedia(path: id, isVideo: false));
      }
    } else {
      for (final id in _selectedIds) {
        final entity = _entityById[id];
        if (entity == null) continue;
        final file = await entity.file;
        if (file != null) {
          resolved.add(
            SelectedChatMedia(
              path: file.path,
              isVideo: entity.type == AssetType.video,
            ),
          );
        }
      }
    }

    if (!mounted) return;
    setState(() => _isSending = false);
    if (resolved.isEmpty) return;

    widget.onSendMedia(
      HybridMediaSelectionPayload(
        items: resolved,
        caption: _captionController.text.trim(),
        isHd: _isHd,
        isSpoiler: _isSpoiler,
        isViewOnce: _isViewOnce && resolved.length == 1,
      ),
    );
  }

  String _formatDuration(int sec) {
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ids = widget.testAssetIds ?? _assets.map((a) => a.id).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.58,
      minChildSize: 0.42,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border(
              top: BorderSide(color: colors.border.withValues(alpha: 0.5)),
            ),
          ),
          child: Column(
            children: [
              // Drag handle
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: colors.textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Main Gallery Grid / Desktop Quick-Pick Area
              Expanded(
                child: _buildGalleryArea(colors, scrollController, ids),
              ),

              // Contextual Caption & Modifiers Bar OR Bottom Category Tabs
              if (_selectedIds.isNotEmpty)
                _buildModifiersCaptionBar(colors)
              else
                _buildCategoryTabs(colors),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGalleryArea(
    AppColorsExtension colors,
    ScrollController scrollController,
    List<String> ids,
  ) {
    if (widget.testAssetIds == null && !_supportsNativeGallery) {
      // Desktop / Web quick-pick cards
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.images, size: 42, color: colors.questBlue),
              const SizedBox(height: 10),
              Text(
                'Share Photos, Videos & Files',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                onPressed: widget.onPickSystemGallery,
                icon: const Icon(LucideIcons.image, size: 17),
                label: const Text('Choose Photo or Video'),
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: colors.questBlue),
      );
    }

    if (_permissionDenied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.images, size: 38, color: colors.textMuted),
            const SizedBox(height: 8),
            Text(
              'Allow photo library access',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: () => PhotoManager.openSetting(),
                  child: const Text('Settings'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: widget.onPickSystemGallery,
                  child: const Text('System Picker'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels >= n.metrics.maxScrollExtent - 320) {
          _loadMore();
        }
        return false;
      },
      child: GridView.builder(
        controller: scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 2.5,
          mainAxisSpacing: 2.5,
        ),
        itemCount: ids.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return GestureDetector(
              onTap: widget.onOpenCamera,
              child: Container(
                color: colors.card,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.camera,
                      color: colors.textPrimary,
                      size: 28,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Camera',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final assetId = ids[index - 1];
          final selectedIdx = _selectedIds.indexOf(assetId);
          final isSelected = selectedIdx != -1;
          final entity = _entityById[assetId];

          return GestureDetector(
            onTap: () => _toggleSelection(assetId),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedPadding(
                  duration: const Duration(milliseconds: 110),
                  padding: EdgeInsets.all(isSelected ? 5.0 : 0.0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(isSelected ? 8 : 0),
                    child: widget.testThumbnailBuilder != null
                        ? widget.testThumbnailBuilder!(context, assetId)
                        : _GalleryThumb(
                            entity: entity!,
                            cached: _thumbCache[assetId],
                            onLoaded: (b) => _thumbCache[assetId] = b,
                          ),
                  ),
                ),
                // Numbered Multi-Select Badge (Top-Right)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.questBlue
                          : Colors.black.withValues(alpha: 0.38),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: isSelected
                        ? Text(
                            '${selectedIdx + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                ),
                if (entity != null && entity.type == AssetType.video)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        _formatDuration(entity.duration),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildModifiersCaptionBar(AppColorsExtension colors) {
    final canViewOnce = _selectedIds.length == 1;

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        10 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _ModifierChip(
                  label: 'HD',
                  icon: LucideIcons.sparkles,
                  selected: _isHd,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _isHd = !_isHd);
                  },
                ),
                const SizedBox(width: 8),
                _ModifierChip(
                  label: 'Spoiler',
                  icon: LucideIcons.eyeOff,
                  selected: _isSpoiler,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _isSpoiler = !_isSpoiler);
                  },
                ),
                const SizedBox(width: 8),
                if (canViewOnce)
                  _ModifierChip(
                    label: 'View Once',
                    icon: LucideIcons.circleDot,
                    selected: _isViewOnce,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isViewOnce = !_isViewOnce);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _captionController,
                    maxLines: 3,
                    minLines: 1,
                    style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                    decoration: InputDecoration(
                      hintText: 'Add a caption…',
                      hintStyle: TextStyle(color: colors.textMuted),
                      filled: true,
                      fillColor: colors.surface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _isSending ? null : _handleSendSelected,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.questBlue,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Badge(
                              label: Text('${_selectedIds.length}'),
                              child: const Icon(
                                LucideIcons.send,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryTabs(AppColorsExtension colors) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(color: colors.border.withValues(alpha: 0.45)),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildTab(
              colors,
              HybridAttachmentCategory.gallery,
              LucideIcons.images,
              'Gallery',
              colors.questBlue,
            ),
            _buildTab(
              colors,
              HybridAttachmentCategory.file,
              LucideIcons.fileText,
              'File',
              const Color(0xFF6366F1),
            ),
            _buildTab(
              colors,
              HybridAttachmentCategory.location,
              LucideIcons.mapPin,
              'Location',
              AppColors.emerald,
            ),
            _buildTab(
              colors,
              HybridAttachmentCategory.poll,
              LucideIcons.barChart2,
              'Poll',
              AppColors.gold,
            ),
            _buildTab(
              colors,
              HybridAttachmentCategory.profile,
              LucideIcons.userRound,
              'Profile',
              const Color(0xFF06B6D4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTab(
    AppColorsExtension colors,
    HybridAttachmentCategory cat,
    IconData icon,
    String label,
    Color tint,
  ) {
    final isActive = _activeTab == cat;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _activeTab = cat);
        if (cat != HybridAttachmentCategory.gallery) {
          widget.onSelectCategory(cat);
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: isActive ? tint : tint.withValues(alpha: 0.18),
            child: Icon(
              icon,
              color: isActive ? Colors.white : tint,
              size: 19,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isActive ? colors.textPrimary : colors.textMuted,
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModifierChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModifierChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? colors.questBlue : colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? colors.questBlue : colors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? Colors.white : colors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryThumb extends StatefulWidget {
  final AssetEntity entity;
  final Uint8List? cached;
  final ValueChanged<Uint8List?> onLoaded;

  const _GalleryThumb({
    required this.entity,
    required this.cached,
    required this.onLoaded,
  });

  @override
  State<_GalleryThumb> createState() => _GalleryThumbState();
}

class _GalleryThumbState extends State<_GalleryThumb> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.cached;
    if (_bytes == null) _load();
  }

  Future<void> _load() async {
    final data = await widget.entity.thumbnailDataWithSize(
      const ThumbnailSize.square(240),
      quality: 80,
    );
    if (!mounted) return;
    widget.onLoaded(data);
    setState(() => _bytes = data);
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes == null) {
      return const ColoredBox(color: Color(0xFF151922));
    }
    return Image.memory(_bytes!, fit: BoxFit.cover, gaplessPlayback: true);
  }
}
