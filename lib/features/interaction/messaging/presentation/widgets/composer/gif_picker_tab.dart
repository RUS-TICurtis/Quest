import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

/// GIF browser tab for the unified [AppEmojiPicker] panel.
class GifPickerTab extends StatefulWidget {
  final ValueChanged<KlipyMediaItem> onGifSelected;
  final VoidCallback? onSearchFocused;
  final ScrollPhysics? gridPhysics;

  const GifPickerTab({
    super.key,
    required this.onGifSelected,
    this.onSearchFocused,
    this.gridPhysics,
  });

  @override
  State<GifPickerTab> createState() => _GifPickerTabState();
}

class _GifPickerTabState extends State<GifPickerTab> {
  final KlipyService _service = KlipyService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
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
    final q = _searchController.text.trim();
    final items = q.isEmpty
        ? await _service.getTrending(stickers: false)
        : await _service.search(q, stickers: false);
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
                hintText: 'Search GIFs...',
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
                        'No GIFs found',
                        style: TextStyle(color: colors.textMuted, fontSize: 13),
                      ),
                    )
                  : GridView.builder(
                      physics: widget.gridPhysics,
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                        childAspectRatio: 1.25,
                      ),
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onGifSelected(item);
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: CachedNetworkImage(
                              memCacheWidth: 300,
                              imageUrl: item.previewUrl,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => Container(
                                color: colors.background,
                                child: Center(
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.5,
                                      color: colors.questBlue,
                                    ),
                                  ),
                                ),
                              ),
                              errorWidget: (_, _, _) => Container(
                                color: colors.background,
                                child: Icon(
                                  LucideIcons.image,
                                  color: colors.textMuted,
                                ),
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
