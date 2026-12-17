import 'dart:convert';

import 'package:emojis/emoji.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/emoji_picker_helpers.dart';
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
class AppEmojiPicker extends StatefulWidget {
  final ValueChanged<String> onEmojiSelected;
  final ValueChanged<KlipyMediaItem>? onMediaSelected;
  final TextEditingController? textEditingController;
  final double height;

  const AppEmojiPicker({
    super.key,
    required this.onEmojiSelected,
    this.onMediaSelected,
    this.textEditingController,
    this.height = 300,
  });

  @override
  State<AppEmojiPicker> createState() => _AppEmojiPickerState();
}

class _AppEmojiPickerState extends State<AppEmojiPicker> {
  static const _recentPrefsKey = 'quest_recent_emojis_v1';
  static const _skinPrefsKey = 'quest_emoji_skin_tones_v1';
  static final Map<EmojiGroup, List<Emoji>> _groupCache = {};

  final TextEditingController _searchController = TextEditingController();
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
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
                  child: Text(v, style: const TextStyle(fontSize: 26)),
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
              ),
            )
          else if (_activePanelIndex == 2 && widget.onMediaSelected != null)
            Expanded(
              child: GifPickerTab(
                onGifSelected: widget.onMediaSelected!,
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
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(color: colors.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search emojis...',
                        hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                        prefixIcon: Icon(LucideIcons.search, size: 16, color: colors.textMuted),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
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
                  IconButton(
                    tooltip: 'Backspace',
                    icon: Icon(LucideIcons.delete, size: 18, color: colors.textSecondary),
                    onPressed: _handleBackspace,
                  ),
                ],
              ],
            ),
          ),
          if (_searchQuery.trim().isEmpty)
            SizedBox(
              height: 38,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final selected = index == _selectedCategoryIndex;
                  return IconButton(
                    tooltip: _categories[index].label,
                    icon: Icon(
                      _categories[index].icon,
                      size: 18,
                      color: selected ? colors.questBlue : colors.textMuted,
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCategoryIndex = index);
                    },
                  );
                },
              ),
            ),
          Expanded(
            child: emojis.isEmpty
                ? Center(
                    child: Text(
                      _searchQuery.isNotEmpty ? 'No emojis found' : 'No recent emojis yet',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 42,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: emojis.length,
                    itemBuilder: (context, index) {
                      final emoji = emojis[index];
                      final displayChar = _skinPreferences[emoji.char] ?? emoji.char;
                      final canPickSkin =
                          EmojiPickerHelpers.skinToneVariants(emoji).length > 1;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _handleSelect(displayChar),
                        onLongPress: canPickSkin
                            ? () => _showSkinToneMenu(context, emoji)
                            : null,
                        child: Center(
                          child: Text(
                            displayChar,
                            style: const TextStyle(
                              fontSize: 24,
                              fontFamilyFallback: AppTheme.emojiFontFallback,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          ],
        ],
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
