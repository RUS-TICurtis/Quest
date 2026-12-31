import 'dart:async';
import 'dart:convert';

import 'package:emojis/emoji.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/emoji/emoji_style_provider.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/themed_emoji.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/emoji_picker_helpers.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/emoji_style_menu_button.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/gif_picker_tab.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/sticker_picker_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A lightweight, Quest-themed emoji picker powered by `emojis` (Unicode 18.0).
///
/// Features:
/// - 9 standard Unicode categories + persisted Recents
/// - Live keyword search via `Emoji.byKeyword`
/// - Long-press skin-tone selector with persisted preferences
/// - Cursor-aware insertion & grapheme-safe backspace for [textEditingController]
class AppEmojiPicker extends ConsumerStatefulWidget {
  final ValueChanged<String> onEmojiSelected;
  final ValueChanged<KlipyMediaItem>? onMediaSelected;
  final TextEditingController? textEditingController;
  final double? height;
  final VoidCallback? onRequestExpand;
  final ScrollPhysics? gridPhysics;

  const AppEmojiPicker({
    super.key,
    required this.onEmojiSelected,
    this.onMediaSelected,
    this.textEditingController,
    this.height = 300,
    this.onRequestExpand,
    this.gridPhysics,
  });

  @override
  ConsumerState<AppEmojiPicker> createState() => _AppEmojiPickerState();
}

class _AppEmojiPickerState extends ConsumerState<AppEmojiPicker> {
  static const _recentPrefsKey = 'quest_recent_emojis_v1';
  static const _skinPrefsKey = 'quest_emoji_skin_tones_v1';
  static final Map<EmojiGroup, List<Emoji>> _groupCache = {};

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _gridScrollController = ScrollController();
  final ScrollController _categoryScrollController = ScrollController();
  late final List<GlobalKey> _sectionKeys =
      List.generate(_categories.length, (_) => GlobalKey());
  final GlobalKey _gridViewportKey = GlobalKey();
  bool _isJumpingToSection = false;
  Timer? _backspaceRepeatTimer;
  String _searchQuery = '';
  int _selectedCategoryIndex = 1; // Default to Smileys
  int _activePanelIndex = 0; // 0 = Emoji, 1 = Stickers, 2 = GIFs
  List<String> _recentEmojis = [];
  Map<String, String> _skinPreferences = {};

  static const _categories = <({String label, IconData icon, EmojiGroup? group})>[
    (label: 'Recent', icon: LucideIcons.clock, group: null),
    (label: 'Smileys', icon: LucideIcons.smile, group: EmojiGroup.smileysEmotion),
    (label: 'People', icon: LucideIcons.user, group: EmojiGroup.peopleBody),
    (label: 'Animals', icon: LucideIcons.pawPrint, group: EmojiGroup.animalsNature),
    (label: 'Food', icon: LucideIcons.utensils, group: EmojiGroup.foodDrink),
    (label: 'Travel', icon: LucideIcons.plane, group: EmojiGroup.travelPlaces),
    (label: 'Activities', icon: LucideIcons.trophy, group: EmojiGroup.activities),
    (label: 'Objects', icon: LucideIcons.lightbulb, group: EmojiGroup.objects),
    (label: 'Symbols', icon: LucideIcons.heart, group: EmojiGroup.symbols),
    (label: 'Flags', icon: LucideIcons.flag, group: EmojiGroup.flags),
  ];

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    EmojiCacheManager.prewarmPopular(ref.read(emojiStyleProvider));
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _gridScrollController.addListener(_onGridScrolled);
  }

  @override
  void dispose() {
    _backspaceRepeatTimer?.cancel();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _gridScrollController.removeListener(_onGridScrolled);
    _searchFocusNode.dispose();
    _gridScrollController.dispose();
    _categoryScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (_searchFocusNode.hasFocus) {
      widget.onRequestExpand?.call();
    }
  }

  void _onGridScrolled() {
    if (_isJumpingToSection || _searchQuery.trim().isNotEmpty) return;
    final viewportBox =
        _gridViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) return;
    final viewportTop = viewportBox.localToGlobal(Offset.zero).dy;

    int activeIdx = _selectedCategoryIndex;
    for (var i = 0; i < _sectionKeys.length; i++) {
      final ctx = _sectionKeys[i].currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy - viewportTop;
      if (top <= 24.0) {
        activeIdx = i;
      } else {
        break;
      }
    }

    if (activeIdx != _selectedCategoryIndex && mounted) {
      setState(() => _selectedCategoryIndex = activeIdx);
      _centerCategoryChip(activeIdx);
    }
  }

  void _centerCategoryChip(int index) {
    if (!_categoryScrollController.hasClients) return;
    const itemExtent = 44.0;
    final viewportWidth = _categoryScrollController.position.viewportDimension;
    final target = (index * itemExtent - (viewportWidth - itemExtent) / 2)
        .clamp(0.0, _categoryScrollController.position.maxScrollExtent);
    _categoryScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _jumpToCategory(int index) async {
    HapticFeedback.selectionClick();
    setState(() => _selectedCategoryIndex = index);
    _centerCategoryChip(index);
    if (!_gridScrollController.hasClients) return;

    _isJumpingToSection = true;
    try {
      final ctx = _sectionKeys[index].currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: 0.0,
        );
        return;
      }

      // Off-screen lazy sliver fallback: estimate offset from preceding sections.
      final viewportWidth =
          (_gridViewportKey.currentContext?.findRenderObject() as RenderBox?)
                  ?.size
                  .width ??
              360.0;
      final crossAxisCount = ((viewportWidth - 20) / 46).floor().clamp(4, 16);
      var estimatedOffset = 0.0;
      for (var i = 0; i < index; i++) {
        final count = _emojisForCategory(i).length;
        if (count == 0) continue;
        final rows = (count / crossAxisCount).ceil();
        estimatedOffset += 30.0 + (rows * 46.0);
      }
      final clamped = estimatedOffset.clamp(
        0.0,
        _gridScrollController.position.maxScrollExtent,
      );
      await _gridScrollController.animateTo(
        clamped,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      final mountedCtx = _sectionKeys[index].currentContext;
      if (mounted && mountedCtx != null && mountedCtx.mounted) {
        await Scrollable.ensureVisible(
          mountedCtx,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          alignment: 0.0,
        );
      }
    } finally {
      _isJumpingToSection = false;
    }
  }

  List<Emoji> _emojisForCategory(int index) {
    final cat = _categories[index];
    if (cat.group == null) {
      return _recentEmojis
          .map((char) => Emoji.byChar(char))
          .whereType<Emoji>()
          .toList();
    }
    return _groupCache.putIfAbsent(
      cat.group!,
      () => Emoji.byGroup(cat.group!)
          .where(
            (e) =>
                Emoji.stabilize(e.char, skin: true, gender: false) == e.char &&
                EmojiPickerHelpers.isLikelySupported(e),
          )
          .toList(),
    );
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recents = prefs.getStringList(_recentPrefsKey) ?? const [];
      final skinRaw = prefs.getString(_skinPrefsKey);
      Map<String, String> skins = {};
      if (skinRaw != null && skinRaw.isNotEmpty) {
        skins = Map<String, String>.from(jsonDecode(skinRaw) as Map);
      }
      if (!mounted) return;
      setState(() {
        _recentEmojis = List<String>.from(recents);
        _skinPreferences = skins;
        if (_recentEmojis.isNotEmpty) {
          _selectedCategoryIndex = 0;
        }
      });
    } catch (_) {}
  }

  Future<void> _recordRecent(String char) async {
    final next = [char, ..._recentEmojis.where((e) => e != char)].take(24).toList();
    setState(() => _recentEmojis = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentPrefsKey, next);
    } catch (_) {}
  }

  Future<void> _saveSkinTone(String baseChar, String modifiedChar) async {
    setState(() => _skinPreferences[baseChar] = modifiedChar);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_skinPrefsKey, jsonEncode(_skinPreferences));
    } catch (_) {}
  }

  void _handleSelect(String char) {
    HapticFeedback.selectionClick();
    final ctrl = widget.textEditingController;
    if (ctrl != null) {
      final text = ctrl.text;
      final selection = ctrl.selection;
      final start = selection.isValid ? selection.start : text.length;
      final end = selection.isValid ? selection.end : text.length;
      final updated = text.replaceRange(start, end, char);
      ctrl.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: start + char.length),
      );
    }
    _recordRecent(char);
    widget.onEmojiSelected(char);
  }

  void _startBackspaceRepeat() {
    _backspaceRepeatTimer?.cancel();
    _handleBackspace();
    _backspaceRepeatTimer = Timer.periodic(
      const Duration(milliseconds: 70),
      (_) => _handleBackspace(),
    );
  }

  void _stopBackspaceRepeat() {
    _backspaceRepeatTimer?.cancel();
    _backspaceRepeatTimer = null;
  }

  void _handleBackspace() {
    final ctrl = widget.textEditingController;
    if (ctrl == null || ctrl.text.isEmpty) return;
    HapticFeedback.selectionClick();
    final text = ctrl.text;
    final selection = ctrl.selection;
    final start = (selection.isValid ? selection.start : text.length).clamp(0, text.length);
    final end = (selection.isValid ? selection.end : text.length).clamp(0, text.length);

    if (start != end) {
      final lo = start < end ? start : end;
      final hi = start < end ? end : start;
      final updated = text.replaceRange(lo, hi, '');
      ctrl.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: lo),
      );
      return;
    }

    if (start <= 0) return;
    final before = text.substring(0, start);
    final after = text.substring(start);
    final trimmedBefore = before.characters.skipLast(1).toString();
    ctrl.value = TextEditingValue(
      text: '$trimmedBefore$after',
      selection: TextSelection.collapsed(offset: trimmedBefore.length),
    );
  }

  List<Emoji> _currentEmojis() {
    if (_searchQuery.trim().isNotEmpty) {
      return EmojiPickerHelpers.search(
        _searchQuery,
      ).where(EmojiPickerHelpers.isLikelySupported).toList();
    }
    final cat = _categories[_selectedCategoryIndex];
    if (cat.group == null) {
      return _recentEmojis
          .map(
            (c) =>
                Emoji.byChar(c) ??
                Emoji(
                  name: c,
                  char: c,
                  shortName: c,
                  emojiGroup: EmojiGroup.smileysEmotion,
                  emojiSubgroup: EmojiSubgroup.faceSmiling,
                ),
          )
          .toList();
    }
    return _groupCache.putIfAbsent(
      cat.group!,
      () => Emoji.byGroup(cat.group!)
          .where(
            (e) =>
                Emoji.stabilize(e.char, skin: true, gender: false) == e.char &&
                EmojiPickerHelpers.isLikelySupported(e),
          )
          .toList(),
    );
  }

  void _showSkinToneMenu(BuildContext context, Emoji emoji) {
    final variants = EmojiPickerHelpers.skinToneVariants(emoji);
    if (variants.length <= 1) return;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: context.colors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: variants.map((v) {
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.of(dialogCtx).pop();
                  _saveSkinTone(emoji.char, v);
                  _handleSelect(v);
                },
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: ThemedEmoji(emoji: v, size: 28),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final emojis = _currentEmojis();

    return Container(
      height: widget.height,
      color: colors.surface,
      child: Column(
        children: [
          if (widget.onMediaSelected != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              child: Row(
                children: [
                  _buildPanelTab(colors, 0, 'Emoji', LucideIcons.smile),
                  const SizedBox(width: 6),
                  _buildPanelTab(colors, 1, 'Stickers', LucideIcons.sticker),
                  const SizedBox(width: 6),
                  _buildPanelTab(colors, 2, 'GIFs', LucideIcons.film),
                ],
              ),
            ),
          if (_activePanelIndex == 1 && widget.onMediaSelected != null)
            Expanded(
              child: StickerPickerTab(
                onStickerSelected: widget.onMediaSelected!,
                onSearchFocused: widget.onRequestExpand,
                gridPhysics: widget.gridPhysics,
              ),
            )
          else if (_activePanelIndex == 2 && widget.onMediaSelected != null)
            Expanded(
              child: GifPickerTab(
                onGifSelected: widget.onMediaSelected!,
                onSearchFocused: widget.onRequestExpand,
                gridPhysics: widget.gridPhysics,
              ),
            )
          else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: TextField(
                      focusNode: _searchFocusNode,
                      textCapitalization: TextCapitalization.sentences,
                      controller: _searchController,
                      onTap: widget.onRequestExpand,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(color: colors.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search emojis...',
                        hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                        prefixIcon: Icon(LucideIcons.search, size: 16, color: colors.textMuted),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'Close',
                                icon: Icon(LucideIcons.x, size: 14, color: colors.textMuted),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ),
                if (widget.textEditingController != null) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onLongPressStart: (_) => _startBackspaceRepeat(),
                    onLongPressEnd: (_) => _stopBackspaceRepeat(),
                    onLongPressCancel: _stopBackspaceRepeat,
                    child: IconButton(
                      tooltip: 'Backspace',
                      icon: Icon(
                        LucideIcons.delete,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                      onPressed: _handleBackspace,
                    ),
                  ),
                ],
                const EmojiStyleMenuButton(),
              ],
            ),
          ),
          if (_searchQuery.trim().isEmpty)
            SizedBox(
              height: 38,
              child: ListView.builder(
                controller: _categoryScrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final selected = index == _selectedCategoryIndex;
                  return SizedBox(
                    width: 44,
                    child: IconButton(
                      tooltip: _categories[index].label,
                      icon: Icon(
                        _categories[index].icon,
                        size: 18,
                        color: selected ? colors.questBlue : colors.textMuted,
                      ),
                      onPressed: () => _jumpToCategory(index),
                    ),
                  );
                },
              ),
            ),
          Expanded(
            key: _gridViewportKey,
            child: _searchQuery.trim().isNotEmpty
                ? (emojis.isEmpty
                    ? Center(
                        child: Text(
                          'No emojis found',
                          style: TextStyle(color: colors.textMuted, fontSize: 13),
                        ),
                      )
                    : GridView.builder(
                        physics: widget.gridPhysics,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 42,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                        itemCount: emojis.length,
                        itemBuilder: (context, index) =>
                            _buildEmojiCell(context, emojis[index]),
                      ))
                : CustomScrollView(
                    controller: _gridScrollController,
                    physics: widget.gridPhysics,
                    slivers: [
                      for (var i = 0; i < _categories.length; i++) ...[
                        if (_emojisForCategory(i).isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: Container(
                              key: _sectionKeys[i],
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                              child: Text(
                                _categories[i].label,
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            sliver: SliverGrid(
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 42,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, idx) => _buildEmojiCell(
                                  context,
                                  _emojisForCategory(i)[idx],
                                ),
                                childCount: _emojisForCategory(i).length,
                              ),
                            ),
                          ),
                        ],
                      ],
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    ],
                  ),
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmojiCell(BuildContext context, Emoji emoji) {
    final displayChar = _skinPreferences[emoji.char] ?? emoji.char;
    final canPickSkin = EmojiPickerHelpers.skinToneVariants(emoji).length > 1;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _handleSelect(displayChar),
      onLongPress: canPickSkin ? () => _showSkinToneMenu(context, emoji) : null,
      child: Center(
        child: ThemedEmoji(
          emoji: displayChar,
          size: 28,
        ),
      ),
    );
  }

  Widget _buildPanelTab(
    dynamic colors,
    int index,
    String label,
    IconData icon,
  ) {
    final selected = _activePanelIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _activePanelIndex = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 30,
          decoration: BoxDecoration(
            color: selected
                ? colors.questBlue.withValues(alpha: 0.14)
                : colors.background,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? colors.questBlue : colors.border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? colors.questBlue : colors.textMuted,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? colors.questBlue : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
