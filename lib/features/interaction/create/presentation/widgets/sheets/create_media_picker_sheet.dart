import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Result returned when the user selects a photo or video from
/// [CreateMediaPickerSheet].
class PickedMediaResult {
  final String path;
  final bool isVideo;

  const PickedMediaResult({
    required this.path,
    required this.isVideo,
  });
}

enum _MediaFilterTab { all, photos, videos }

/// WhatsApp/Instagram-style bottom sheet gallery grid picker for [CreateScreen].
///
/// - On Android & iOS: displays a draggable thumbnail grid powered by
///   `photo_manager` with `All / Photos / Videos` filter tabs, album selector,
///   video duration badges, and a "Browse" fallback.
/// - On Desktop & Web: seamlessly falls back to [ImagePicker.pickMedia].
class CreateMediaPickerSheet extends StatefulWidget {
  final bool photosOnly;

  const CreateMediaPickerSheet({super.key, this.photosOnly = false});

  static bool get _supportsNativeGallery =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool _isVideoPath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.m4v');
  }

  static Future<PickedMediaResult?> _pickViaOsFallback() async {
    final picker = ImagePicker();
    final file = await picker.pickMedia();
    if (file == null) return null;
    return PickedMediaResult(
      path: file.path,
      isVideo: _isVideoPath(file.path),
    );
  }

  /// Opens the bottom sheet gallery grid on mobile, or the OS picker on desktop/web.
  static Future<PickedMediaResult?> show(
    BuildContext context, {
    bool photosOnly = false,
  }) async {
    if (!_supportsNativeGallery) {
      if (photosOnly) {
        final picker = ImagePicker();
        final file = await picker.pickImage(source: ImageSource.gallery);
        if (file == null) return null;
        return PickedMediaResult(path: file.path, isVideo: false);
      }
      return _pickViaOsFallback();
    }

    HapticFeedback.lightImpact();
    return showModalBottomSheet<PickedMediaResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CreateMediaPickerSheet(photosOnly: photosOnly),
    );
  }

  @override
  State<CreateMediaPickerSheet> createState() => _CreateMediaPickerSheetState();
}

class _CreateMediaPickerSheetState extends State<CreateMediaPickerSheet> {
  static const int _pageSize = 48;

  _MediaFilterTab _filter = _MediaFilterTab.all;
  bool _isLoading = true;
  bool _permissionDenied = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 0;

  List<AssetPathEntity> _albums = const [];
  AssetPathEntity? _selectedAlbum;
  final List<AssetEntity> _assets = [];
  final Map<String, Uint8List?> _thumbCache = {};

  @override
  void initState() {
    super.initState();
    if (widget.photosOnly) {
      _filter = _MediaFilterTab.photos;
    }
    _loadAlbumsAndFirstPage();
  }

  RequestType get _requestType {
    switch (_filter) {
      case _MediaFilterTab.photos:
        return RequestType.image;
      case _MediaFilterTab.videos:
        return RequestType.video;
      case _MediaFilterTab.all:
        return RequestType.common;
    }
  }

  Future<void> _loadAlbumsAndFirstPage() async {
    if (!mounted) return;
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
      type: _requestType,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );

    if (!mounted) return;
    final first = albums.isNotEmpty ? albums.first : null;
    setState(() {
      _albums = albums;
      _selectedAlbum = first;
      _assets.clear();
      _currentPage = 0;
      _hasMore = first != null;
    });

    if (first != null) {
      await _loadNextPage();
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadNextPage() async {
    final album = _selectedAlbum;
    if (album == null || _isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;

    try {
      final items = await album.getAssetListPaged(
        page: _currentPage,
        size: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _assets.addAll(items);
        _currentPage++;
        _hasMore = items.length == _pageSize;
      });
    } finally {
      _isLoadingMore = false;
    }
  }

  Future<void> _selectAlbum(AssetPathEntity album) async {
    if (_selectedAlbum?.id == album.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedAlbum = album;
      _assets.clear();
      _currentPage = 0;
      _hasMore = true;
      _isLoading = true;
    });
    await _loadNextPage();
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _selectFilter(_MediaFilterTab next) async {
    if (_filter == next) return;
    HapticFeedback.selectionClick();
    setState(() => _filter = next);
    await _loadAlbumsAndFirstPage();
  }

  Future<void> _onAssetTap(AssetEntity asset) async {
    HapticFeedback.lightImpact();
    final file = await asset.file;
    if (!mounted || file == null) return;
    Navigator.of(context).pop(
      PickedMediaResult(
        path: file.path,
        isVideo: asset.type == AssetType.video,
      ),
    );
  }

  Future<void> _onBrowseFilesFallback() async {
    HapticFeedback.lightImpact();
    final result = await CreateMediaPickerSheet._pickViaOsFallback();
    if (!mounted || result == null) return;
    Navigator.of(context).pop(result);
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DraggableScrollableSheet(
      initialChildSize: 0.74,
      minChildSize: 0.45,
      maxChildSize: 0.94,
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
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.textMuted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header: Album selector + Browse + Close
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: _albums.length > 1
                          ? DropdownButtonHideUnderline(
                              child: DropdownButton<AssetPathEntity>(
                                value: _selectedAlbum,
                                dropdownColor: colors.card,
                                isDense: true,
                                icon: Icon(
                                  LucideIcons.chevronDown,
                                  size: 16,
                                  color: colors.textPrimary,
                                ),
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                                items: _albums
                                    .map(
                                      (a) => DropdownMenuItem(
                                        value: a,
                                        child: Text(
                                          a.isAll ? 'Recents' : a.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (album) {
                                  if (album != null) _selectAlbum(album);
                                },
                              ),
                            )
                          : Text(
                              _selectedAlbum == null || _selectedAlbum!.isAll
                                  ? 'Recents'
                                  : _selectedAlbum!.name,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    TextButton.icon(
                      onPressed: _onBrowseFilesFallback,
                      icon: Icon(
                        LucideIcons.folderOpen,
                        size: 15,
                        color: colors.questBlue,
                      ),
                      label: Text(
                        'Browse',
                        style: TextStyle(
                          color: colors.questBlue,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: Icon(
                        LucideIcons.x,
                        size: 20,
                        color: colors.textMuted,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Filter Tabs: All / Photos / Videos (hidden in photosOnly mode)
              if (!widget.photosOnly)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Row(
                    children: [
                      _FilterChipPill(
                        label: 'All',
                        selected: _filter == _MediaFilterTab.all,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _selectFilter(_MediaFilterTab.all);
                        },
                      ),
                      const SizedBox(width: 8),
                    _FilterChipPill(
                      label: 'Photos',
                      selected: _filter == _MediaFilterTab.photos,
                      onTap: () => _selectFilter(_MediaFilterTab.photos),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipPill(
                      label: 'Videos',
                      selected: _filter == _MediaFilterTab.videos,
                      onTap: () => _selectFilter(_MediaFilterTab.videos),
                    ),
                  ],
                ),
              ),

              // Body: Grid, Permission state, or Empty state
              Expanded(
                child: _isLoading
                    ? Center(
                        child: CircularProgressIndicator(
                          color: colors.questBlue,
                        ),
                      )
                    : _permissionDenied
                        ? _buildPermissionState(colors)
                        : _assets.isEmpty
                            ? _buildEmptyState(colors)
                            : NotificationListener<ScrollNotification>(
                                onNotification: (scroll) {
                                  if (scroll.metrics.pixels >=
                                      scroll.metrics.maxScrollExtent - 320) {
                                    _loadNextPage();
                                  }
                                  return false;
                                },
                                child: GridView.builder(
                                  controller: scrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    2,
                                    0,
                                    2,
                                    24,
                                  ),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    mainAxisSpacing: 2,
                                    crossAxisSpacing: 2,
                                  ),
                                  itemCount: _assets.length,
                                  itemBuilder: (context, index) {
                                    final asset = _assets[index];
                                    return _MediaGridTile(
                                      key: ValueKey(asset.id),
                                      asset: asset,
                                      cachedBytes: _thumbCache[asset.id],
                                      onThumbnailLoaded: (bytes) {
                                        _thumbCache[asset.id] = bytes;
                                      },
                                      durationLabel:
                                          asset.type == AssetType.video
                                              ? _formatDuration(asset.duration)
                                              : null,
                                      onTap: () => _onAssetTap(asset),
                                    );
                                  },
                                ),
                              ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPermissionState(dynamic colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.images, size: 42, color: colors.textMuted),
            const SizedBox(height: 12),
            Text(
              'Allow Gallery Access',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Grant photo & video access to pick directly from your gallery grid, or browse files instead.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.questBlue,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () async {
                    await PhotoManager.openSetting();
                  },
                  child: const Text('Open Settings'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: _onBrowseFilesFallback,
                  child: const Text('Browse Files'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(dynamic colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.imageOff, size: 38, color: colors.textMuted),
          const SizedBox(height: 10),
          Text(
            'No media found in this album',
            style: TextStyle(color: colors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _onBrowseFilesFallback,
            icon: const Icon(LucideIcons.folderOpen, size: 16),
            label: const Text('Browse device files'),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.questBlue : colors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? colors.questBlue
                : colors.border.withValues(alpha: 0.6),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : colors.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _MediaGridTile extends StatefulWidget {
  final AssetEntity asset;
  final Uint8List? cachedBytes;
  final ValueChanged<Uint8List?> onThumbnailLoaded;
  final String? durationLabel;
  final VoidCallback onTap;

  const _MediaGridTile({
    super.key,
    required this.asset,
    required this.cachedBytes,
    required this.onThumbnailLoaded,
    required this.durationLabel,
    required this.onTap,
  });

  @override
  State<_MediaGridTile> createState() => _MediaGridTileState();
}

class _MediaGridTileState extends State<_MediaGridTile> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.cachedBytes;
    if (_bytes == null) {
      _loadThumb();
    }
  }

  Future<void> _loadThumb() async {
    final data = await widget.asset.thumbnailDataWithSize(
      const ThumbnailSize.square(240),
      quality: 80,
    );
    if (!mounted) return;
    widget.onThumbnailLoaded(data);
    setState(() => _bytes = data);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_bytes != null)
            Image.memory(
              _bytes!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            )
          else
            const ColoredBox(color: Color(0xFF151922)),
          if (widget.durationLabel != null)
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.play,
                      size: 10,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      widget.durationLabel!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
