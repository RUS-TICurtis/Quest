import 'package:emojis/emoji.dart';

/// Search and skin-tone helpers extending `emojis` (Unicode 18.0) with
/// ASCII emoticon matching and ZWJ/gendered human skin-tone variations.
class EmojiPickerHelpers {
  static const Map<String, List<String>> _emoticonMap = {
    ';)': ['😉', '😜'],
    ';-)': ['😉', '😜'],
    ':)': ['😊', '🙂', '😀'],
    ':-)': ['😊', '🙂', '😀'],
    ':d': ['😄', '😁', '😃'],
    ':-d': ['😄', '😁', '😃'],
    'xd': ['😆', '🤣', '😂'],
    ':p': ['😛', '😜', '😝'],
    ':-p': ['😛', '😜', '😝'],
    ':(': ['😞', '😔', '🙁'],
    ':-(': ['😞', '😔', '🙁'],
    ":'(": ['😢', '😭'],
    ':/': ['😕', '🫤', '😒'],
    ':-/': ['😕', '🫤', '😒'],
    ':o': ['😮', '😲', '😱'],
    ':-o': ['😮', '😲', '😱'],
    '<3': ['❤️', '🩷', '💖'],
    '</3': ['💔'],
    'b)': ['😎'],
    '8)': ['😎'],
    '-_-': ['😑', '😒'],
    'o_o': ['😳', '🤨'],
    '^_^': ['😊', '😁'],
    ':*': ['😘', '😗'],
    '>:(': ['😠', '😡'],
  };

  /// Searches Unicode 18.0 emojis by keyword AND ASCII emoticon aliases.
  static List<Emoji> search(String rawQuery) {
    final query = rawQuery.trim();
    if (query.isEmpty) return const [];

    final lower = query.toLowerCase();
    final results = <Emoji>[];
    final seen = <String>{};

    void addChar(String char) {
      if (seen.contains(char)) return;
      final found = Emoji.byChar(char);
      if (found != null) {
        seen.add(char);
        results.add(found);
      }
    }

    final exactAlias = _emoticonMap[lower];
    if (exactAlias != null) {
      for (final c in exactAlias) {
        addChar(c);
      }
    }

    for (final e in Emoji.byKeyword(query)) {
      if (seen.add(e.char)) {
        results.add(e);
      }
    }
    return results;
  }

  /// Generates skin-tone variants for both single-codepoint and ZWJ/gendered emojis.
  static List<String> skinToneVariants(Emoji emoji) {
    const tones = [
      fitzpatrick.light,
      fitzpatrick.mediumLight,
      fitzpatrick.medium,
      fitzpatrick.mediumDark,
      fitzpatrick.dark,
    ];

    if (emoji.modifiable) {
      return [
        emoji.char,
        ...tones.map((t) => Emoji.modify(emoji.char, t)),
      ];
    }

    final parts = Emoji.disassemble(emoji.char);
    if (parts.length <= 1) return const [];

    final hasModifiablePart = parts.any((p) => Emoji.byChar(p)?.modifiable == true);
    if (!hasModifiablePart) return const [];

    final variants = <String>[emoji.char];
    for (final tone in tones) {
      final modifiedParts = parts.map((p) {
        final info = Emoji.byChar(p);
        return (info != null && info.modifiable) ? Emoji.modify(p, tone) : p;
      }).toList();
      final assembled = Emoji.assemble(modifiedParts);
      if (assembled.isNotEmpty && !variants.contains(assembled)) {
        variants.add(assembled);
      }
    }
    return variants.length > 1 ? variants : const [];
  }

  /// Filters out newer Unicode 16/17/18 codepoints that commonly render as
  /// missing-glyph boxes (tofu) on Windows/older Android/iOS system fonts.
  static bool isLikelySupported(Emoji emoji) {
    for (final rune in emoji.char.runes) {
      // Unicode 16.0+ / 17.0+ / 18.0+ Symbols & Pictographs Extended-A tail
      if (rune >= 0x1FAEA && rune <= 0x1FAFF) return false;
      // Unicode 16.0+ Supplemental Symbols & Pictographs / Misc additions
      if (rune == 0x1FABE || rune == 0x1FAC6 || rune == 0x1FADC || rune == 0x1FADF) {
        return false;
      }
      if (rune == 0x1FAE9) return false;
    }
    return true;
  }
}
