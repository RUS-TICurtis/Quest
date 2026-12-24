import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

/// Sticker browser tab for the unified [AppEmojiPicker] panel.
///
/// Supports trending stickers, live keyword search, and Telegram-style
/// emoji-category quick filter chips.
class StickerPickerTab extends StatefulWidget {
  final ValueChanged<KlipyMediaItem> onStickerSelected;
  final VoidCallback? onSearchFocused;
  final ScrollPhysics? gridPhysics;

  const StickerPickerTab({
    super.key,
    required this.onStickerSelected,
    this.onSearchFocused,
    this.gridPhysics,
  });

  @override
  State<StickerPickerTab> createState() => _StickerPickerTabState();
}

class _StickerPickerTabState extends State<StickerPickerTab> {
  static const _quickCategories = <({String emoji, String query})>[
    (emoji: '🔥', query: ''),
    (emoji: '😂', query: 'funny'),
    (emoji: '❤️', query: 'love'),
    (emoji: '👍', query: 'thumbs up'),
    (emoji: '😭', query: 'sad'),
    (emoji: '🎉', query: 'party'),
    (emoji: '👋', query: 'hi'),
    (emoji: '😎', query: 'cool'),
  ];

  final KlipyService _service = KlipyService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _selectedQuickQuery = '';
  bool _loading = true;
  List<KlipyMediaItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final typed = _searchController.text.trim();
    final q = typed.isNotEmpty ? typed : _selectedQuickQuery;
    final items = q.isEmpty
        ? await _service.getTrending(stickers: true)
        : await _service.search(q, stickers: true);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: SizedBox(
            height: 36,
            child: TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _searchController,
              onTap: widget.onSearchFocused,
              onChanged: _onSearchChanged,
              style: TextStyle(color: colors.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search stickers...',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 16,
                  color: colors.textMuted,
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Close',
                        icon: Icon(
                          LucideIcons.x,
                          size: 14,
                          color: colors.textMuted,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          _load();
                        },
                      )
                    : null,
                filled: true,
                fillColor: colors.background,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _quickCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final cat = _quickCategories[index];
              final selected =
                  _searchController.text.isEmpty &&
                  _selectedQuickQuery == cat.query;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _searchController.clear();
                  setState(() => _selectedQuickQuery = cat.query);
                  _load();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.questBlue.withValues(alpha: 0.16)
                        : colors.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? colors.questBlue : colors.border,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(cat.emoji, style: const TextStyle(fontSize: 16)),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: _loading
              ? Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.questBlue,
                  ),
                )
              : _items.isEmpty
                  ? Center(
                      child: Text(
                        'No stickers found',
                        style: TextStyle(color: colors.textMuted, fontSize: 13),
                      ),
                    )
                  : GridView.builder(
                      physics: widget.gridPhysics,
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                      ),
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onStickerSelected(item);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(4),
                            child: CachedNetworkImage(
                              memCacheWidth: 240,
                              imageUrl: item.previewUrl,
                              fit: BoxFit.contain,
                              placeholder: (_, _) => Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: colors.questBlue,
                                  ),
                                ),
                              ),
                              errorWidget: (_, _, _) => Icon(
                                LucideIcons.sticker,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
