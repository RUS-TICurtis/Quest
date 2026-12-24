/// Available emoji visual style packs.
enum EmojiStylePack {
  fluent3d('Fluent 3D', 'fluent3d'),
  samsungOneUi('Samsung One UI', 'samsung'),
  apple('Apple Glossy', 'apple'),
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
      EmojiStylePack.samsungOneUi =>
        'https://cdn.jsdelivr.net/gh/RealityRipple/emoji@master/oneui/$hexFull.png',
      EmojiStylePack.apple =>
        'https://cdn.jsdelivr.net/gh/RealityRipple/emoji@master/apple/$hexFull.png',
      EmojiStylePack.tossface =>
        'https://cdn.jsdelivr.net/gh/RealityRipple/emoji@master/tossface/$hexFull.png',
      EmojiStylePack.nativeSystem => null,
    };
  }
}
