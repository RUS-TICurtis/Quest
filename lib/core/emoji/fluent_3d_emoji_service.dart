import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Dedicated persistent disk cache for Fluent 3D WebP emojis so they never
/// compete with heavy chat photos/videos in `DefaultCacheManager`.
class EmojiCacheManager {
  static const String key = 'fluent3dEmojiCache';

  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 365),
      maxNrOfCacheObjects: 1500,
    ),
  );
}

/// Maps Unicode emoji strings to `@lobehub/fluent-emoji-3d` WebP CDN URLs
/// with a session negative-lookup cache and background pre-warmer.
class Fluent3dEmojiResolver {
  static const String _baseUrl =
      'https://registry.npmmirror.com/@lobehub/fluent-emoji-3d/latest/files/assets';

  /// Codepoints that returned 404 during this session (avoids retrying on scroll).
  static final Set<String> _missingHex = <String>{};
  static bool _prewarmStarted = false;

  static const List<String> popularEmojis = [
    '😀', '😂', '🤣', '😊', '😍', '🥰', '😘', '😎',
    '🤩', '🥳', '🤔', '😅', '😭', '🥺', '😡', '🤯',
    '😱', '😴', '🤗', '🤭', '🫡', '🫠', '💀', '👀',
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🔥',
    '✨', '💯', '🎉', '🚀', '⚡', '🏆', '👑', '💎',
    '👍', '👎', '👏', '🙌', '🙏', '🤝', '✌️', '💪',
  ];

  /// Converts an emoji character (e.g. '🚀', '❤️') to its lowercase hyphenated
  /// hex codepoint string, stripping variation selector-16 (`0xfe0f`).
  static String toHex(String emoji) {
    return emoji.runes
        .where((r) => r != 0xfe0f)
        .map((r) => r.toRadixString(16).toLowerCase())
        .join('-');
  }

  /// Returns the Fluent 3D WebP CDN URL for [emoji], or `null` if the
  /// codepoint is empty or already known missing this session.
  static String? toUrl(String emoji) {
    final hex = toHex(emoji);
    if (hex.isEmpty || _missingHex.contains(hex)) return null;
    return '$_baseUrl/$hex.webp';
  }

  static void markMissing(String emoji) {
    final hex = toHex(emoji);
    if (hex.isNotEmpty) _missingHex.add(hex);
  }

  /// Silently pre-warms the top ~48 popular emojis once per app session in the
  /// background (~350 KB total, cached 365 days on disk).
  static void prewarmPopular() {
    if (_prewarmStarted || kIsWeb) return;
    _prewarmStarted = true;
    unawaited(_runPrewarm());
  }

  static Future<void> _runPrewarm() async {
    for (final emoji in popularEmojis) {
      final url = toUrl(emoji);
      if (url == null) continue;
      try {
        await EmojiCacheManager.instance.getSingleFile(url);
      } catch (_) {
        // Offline or missing glyph — silently skip; UI falls back to native glyph.
      }
    }
  }
}
