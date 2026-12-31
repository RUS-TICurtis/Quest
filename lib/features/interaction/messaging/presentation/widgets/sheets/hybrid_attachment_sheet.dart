import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/inline_markdown_editing_controller.dart';

part 'parts/hybrid_attachment_parts.dart';

enum HybridAttachmentCategory { gallery, file, location, poll, profile, game }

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
  void _updateState(VoidCallback fn) => setState(fn);
  static const int _maxSelection = 30;
  static const int _pageSize = 48;

  final List<String> _selectedIds = [];
  final Map<String, AssetEntity> _entityById = {};
  final Map<String, SelectedChatMedia> _desktopPickedById = {};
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

  Future<void> _pickDesktopMedia() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.media,
      );
      if (files.isEmpty || !mounted) return;
      const videoExts = {'mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi'};
      setState(() {
        for (final f in files) {
          final path = f.path;
          if (path == null || path.isEmpty) continue;
          if (_selectedIds.length >= _maxSelection) break;
          final ext = (f.extension ?? '').toLowerCase();
          _desktopPickedById[path] = SelectedChatMedia(
            path: path,
            isVideo: videoExts.contains(ext),
          );
          if (!_selectedIds.contains(path)) {
            _selectedIds.add(path);
          }
        }
        if (_selectedIds.length != 1) {
          _isViewOnce = false;
        }
      });
    } catch (e) {
      debugPrint('[HybridAttachmentSheet] Desktop media pick error: $e');
    }
  }

  Future<void> _handleSendSelected() async {
    if (_selectedIds.isEmpty || _isSending) return;
    setState(() => _isSending = true);

    final resolved = <SelectedChatMedia>[];
    if (widget.testAssetIds != null) {
      for (final id in _selectedIds) {
        resolved.add(SelectedChatMedia(path: id, isVideo: false));
      }
    } else if (!_supportsNativeGallery) {
      for (final id in _selectedIds) {
        final item = _desktopPickedById[id];
        if (item != null) resolved.add(item);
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
      // Desktop / Web quick-pick with full caption, HD, Spoiler & View Once parity
      if (_selectedIds.isNotEmpty) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          children: [
            Row(
              children: [
                Text(
                  '${_selectedIds.length} selected',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _pickDesktopMedia,
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add more'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _selectedIds.map((path) {
                final item = _desktopPickedById[path];
                final isVideo = item?.isVideo ?? false;
                return SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: isVideo
                            ? Container(
                                color: colors.card,
                                child: Icon(
                                  LucideIcons.video,
                                  color: colors.questBlue,
                                  size: 28,
                                ),
                              )
                            : Image.file(
                                File(path),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: colors.card,
                                  child: Icon(
                                    LucideIcons.image,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => _toggleSelection(path),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.x,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        );
      }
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
                onPressed: _pickDesktopMedia,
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

}
