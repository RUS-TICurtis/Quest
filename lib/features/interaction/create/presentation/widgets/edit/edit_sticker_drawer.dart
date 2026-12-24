import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/themed_emoji.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

/// Spatial Layered Depth searchable Stickers (Klipy) & Emojis sheet
/// shared across [MediaEditPreviewScreen] (Photo, Short, Video).
class EditStickerDrawer extends StatefulWidget {
  final ValueChanged<String> onStickerSelected;

  const EditStickerDrawer({
    super.key,
    required this.onStickerSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<String> onSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => EditStickerDrawer(onStickerSelected: onSelected),
    );
  }

  @override
  State<EditStickerDrawer> createState() => _EditStickerDrawerState();
}

class _EditStickerDrawerState extends State<EditStickerDrawer> {
  final KlipyService _klipyService = KlipyService();
  final TextEditingController _searchController = TextEditingController();

  int _activeTab = 0; // 0 = Emojis, 1 = Stickers (Klipy)
  String _query = '';
  List<String> _stickers = const [];
  bool _isLoadingStickers = false;
  Timer? _debounce;

  static const Map<String, String> _emojiCatalog = {
    '🔥': 'fire lit hot flame',
    '🚀': 'rocket launch fast space',
    '⚡': 'lightning bolt energy zap',
    '🏆': 'trophy win champion award',
    '✨': 'sparkles magic shine star',
    '💯': '100 hundred perfect',
    '👑': 'crown king queen royal',
    '🎯': 'target bullseye goal',
    '🎉': 'party celebrate confetti',
    '💎': 'diamond gem crystal',
    '❤️': 'heart love red',
    '😂': 'laugh lol cry funny',
    '😍': 'love heart eyes crush',
    '😎': 'cool sunglasses',
    '🥳': 'party birthday celebrate',
    '🙌': 'hands praise celebrate',
    '👏': 'clap applause bravo',
    '💪': 'muscle strong gym flex',
    '🧠': 'brain smart mind think',
    '🌟': 'star glow bright',
    '💥': 'boom explosion bang',
    '👀': 'eyes look watch',
    '🙏': 'pray please thank you',
    '✌️': 'peace victory',
    '🍿': 'popcorn movie snack',
    '🎬': 'clapper movie film',
    '🎧': 'headphones music audio',
    '🎸': 'guitar rock music',
    '🎨': 'art paint palette',
    '📝': 'note write memo',
    '🗺️': 'map travel adventure',
    '🧭': 'compass quest explore',
    '⚔️': 'swords battle quest',
    '🛡️': 'shield defend protect',
    '👾': 'alien game retro',
    '🕹️': 'joystick game arcade',
    '🏃': 'run sprint fitness',
    '🚴': 'bike cycle ride',
    '🧗': 'climb adventure',
    '🌈': 'rainbow colorful',
    '☀️': 'sun sunny bright',
    '🌙': 'moon night sleep',
  };

  @override
  void initState() {
    super.initState();
    _loadTrendingStickers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTrendingStickers() async {
    if (!mounted) return;
    setState(() => _isLoadingStickers = true);
    try {
      final items = await _klipyService.getTrending(stickers: true);
      if (!mounted) return;
      setState(() {
        _stickers = items
            .map((e) => e.mediaUrl)
            .where((u) => u.startsWith('https://'))
            .toList();
        _isLoadingStickers = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingStickers = false);
    }
  }

  void _onSearchChanged(String val) {
    final q = val.trim();
    setState(() => _query = q);
    if (_activeTab == 1) {
      _debounce?.cancel();
      if (q.isEmpty) {
        _loadTrendingStickers();
        return;
      }
      _debounce = Timer(const Duration(milliseconds: 350), () async {
        if (!mounted) return;
        setState(() => _isLoadingStickers = true);
        try {
          final items = await _klipyService.search(q, stickers: true);
          if (!mounted) return;
          setState(() {
            _stickers = items
                .map((e) => e.mediaUrl)
                .where((u) => u.startsWith('https://'))
                .toList();
            _isLoadingStickers = false;
          });
        } catch (_) {
          if (mounted) setState(() => _isLoadingStickers = false);
        }
      });
    }
  }

  List<String> get _filteredEmojis {
    final q = _query.toLowerCase();
    if (q.isEmpty) return _emojiCatalog.keys.toList();
    return _emojiCatalog.entries
        .where((e) => e.key.contains(q) || e.value.contains(q))
        .map((e) => e.key)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sheetHeight = MediaQuery.sizeOf(context).height * 0.62;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: sheetHeight,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: colors.border.withValues(alpha: 0.6)),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textMuted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Underline-style Tabs (Emojis | Stickers)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  _TabPill(
                    label: 'Emojis',
                    icon: LucideIcons.smile,
                    selected: _activeTab == 0,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _activeTab = 0);
                    },
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'Stickers',
                    icon: LucideIcons.sparkles,
                    selected: _activeTab == 1,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _activeTab = 1);
                      if (_query.isNotEmpty) {
                        _onSearchChanged(_query);
                      } else if (_stickers.isEmpty) {
                        _loadTrendingStickers();
                      }
                    },
                  ),
                ],
              ),
            ),
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                cursorColor: colors.questBlue,
                decoration: InputDecoration(
                  hintText: _activeTab == 0
                      ? 'Search emojis…'
                      : 'Search stickers…',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                  prefixIcon: Icon(
                    LucideIcons.search,
                    color: colors.textMuted,
                    size: 18,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Close',
                          icon: Icon(
                            LucideIcons.x,
                            color: colors.textMuted,
                            size: 16,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: colors.background.withValues(alpha: 0.65),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: _onSearchChanged,
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.border.withValues(alpha: 0.45)),
            Expanded(
              child: _activeTab == 0
                  ? _buildEmojiGrid()
                  : _buildStickerGrid(colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmojiGrid() {
    final emojis = _filteredEmojis;
    if (emojis.isEmpty) {
      return const Center(
        child: Text('No matching emojis', style: TextStyle(color: Colors.grey)),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: emojis.length,
      itemBuilder: (context, index) {
        final emoji = emojis[index];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
            widget.onStickerSelected(emoji);
          },
          child: Center(
            child: ThemedEmoji(emoji: emoji, size: 30),
          ),
        );
      },
    );
  }

  Widget _buildStickerGrid(AppColorsExtension colors) {
    if (_isLoadingStickers) {
      return Center(
        child: CircularProgressIndicator(
          color: colors.questBlue,
          strokeWidth: 2,
        ),
      );
    }
    if (_stickers.isEmpty) {
      return Center(
        child: Text(
          'No stickers found',
          style: TextStyle(color: colors.textMuted, fontSize: 14),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _stickers.length,
      itemBuilder: (context, index) {
        final url = _stickers[index];
        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
            widget.onStickerSelected(url);
          },
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colors.background.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: CachedNetworkImage(
              memCacheWidth: 240,
              imageUrl: url,
              fit: BoxFit.contain,
              errorWidget: (_, _, _) => Icon(
                LucideIcons.imageOff,
                color: colors.textMuted,
                size: 20,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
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
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? colors.questBlue.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? colors.questBlue.withValues(alpha: 0.6)
                : colors.border.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? colors.questBlue : colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? colors.questBlue : colors.textSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
