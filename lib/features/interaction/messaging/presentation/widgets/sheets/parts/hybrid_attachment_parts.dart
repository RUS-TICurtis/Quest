part of '../hybrid_attachment_sheet.dart';

extension _HybridAttachmentParts on _HybridAttachmentSheetState {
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
                    _updateState(() => _isHd = !_isHd);
                  },
                ),
                const SizedBox(width: 8),
                _ModifierChip(
                  label: 'Spoiler',
                  icon: LucideIcons.eyeOff,
                  selected: _isSpoiler,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _updateState(() => _isSpoiler = !_isSpoiler);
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
                      _updateState(() => _isViewOnce = !_isViewOnce);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    textCapitalization: TextCapitalization.sentences,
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
            _buildTab(
              colors,
              HybridAttachmentCategory.game,
              LucideIcons.flame,
              'Game',
              colors.crimson,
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
        _updateState(() => _activeTab = cat);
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
