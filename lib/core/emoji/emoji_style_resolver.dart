/// Available legally-safe emoji visual style packs:
/// - [fluent3d]: MIT-licensed Microsoft Fluent 3D (bundled offline sprite + CDN fallback)
/// - [tossface]: Apache-2.0 Tossface 3D (on-demand disk-cached CDN)
/// - [nativeSystem]: OS native emoji font (0 KB)
enum EmojiStylePack {
  fluent3d('Fluent 3D', 'fluent3d'),
  tossface('Tossface 3D', 'tossface'),
  nativeSystem('System Default', 'native');

  const EmojiStylePack(this.label, this.storageKey);

  final String label;
  final String storageKey;

  static EmojiStylePack fromKey(String? key) {
    return EmojiStylePack.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => EmojiStylePack.fluent3d,
    );
  }
}

/// Resolves Unicode emoji strings to CDN-hosted PNG/WebP URLs and remembers
/// missing codepoints for the current session to avoid repeated 404 requests.
class EmojiStyleResolver {
  EmojiStyleResolver._();

  static final Set<String> _missingCache = {};

  static const List<String> popularEmojis = [
    '😀', '😂', '🤣', '😊', '😍', '🥰', '😘', '😎',
    '🤩', '🥳', '🤔', '😅', '😭', '🥺', '😡', '🤯',
    '😱', '😴', '🤗', '🤭', '🫡', '🫠', '💀', '👀',
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🔥',
    '✨', '💯', '🎉', '🚀', '⚡', '🏆', '👑', '💎',
    '👍', '👎', '👏', '🙌', '🙏', '🤝', '✌️', '💪',
  ];

  static bool isKnownMissing(EmojiStylePack pack, String emoji) =>
      _missingCache.contains('${pack.storageKey}:$emoji');

  static void markMissing(EmojiStylePack pack, String emoji) {
    _missingCache.add('${pack.storageKey}:$emoji');
  }

  /// Resolves an emoji to Google Noto Color Emoji (OFL/Apache, open-source)
  /// as the cross-platform fallback before ever resorting to OS native glyphs.
  static String? notoFallbackUrl(String emoji) {
    final hexUnderscore = emoji.runes
        .where((r) => r != 0xfe0f)
        .map((r) => r.toRadixString(16).toLowerCase())
        .join('_');
    if (hexUnderscore.isEmpty) return null;
    return 'https://cdn.jsdelivr.net/gh/googlefonts/noto-emoji@main/png/128/emoji_u$hexUnderscore.png';
  }

  static bool isKnownMissingNoto(String emoji) =>
      _missingCache.contains('noto_fallback:$emoji');

  static void markMissingNoto(String emoji) {
    _missingCache.add('noto_fallback:$emoji');
  }

  /// Converts an emoji character (e.g. '🚀') into its lowercase hyphenated
  /// hex codepoint URL for the selected [pack], or `null` for [EmojiStylePack.nativeSystem].
  static String? toUrl(EmojiStylePack pack, String emoji) {
    if (pack == EmojiStylePack.nativeSystem) return null;

    final hexNoFe0f = emoji.runes
        .where((r) => r != 0xfe0f)
        .map((r) => r.toRadixString(16).toLowerCase())
        .join('-');
    final hexFull = emoji.runes
        .map((r) => r.toRadixString(16).toLowerCase())
        .join('-');
    if (hexNoFe0f.isEmpty) return null;

    return switch (pack) {
      EmojiStylePack.fluent3d =>
        'https://registry.npmmirror.com/@lobehub/fluent-emoji-3d/latest/files/assets/$hexNoFe0f.webp',
      EmojiStylePack.tossface =>
        'https://cdn.jsdelivr.net/gh/RealityRipple/emoji@master/tossface/$hexFull.png',
      EmojiStylePack.nativeSystem => null,
    };
  }
}
