import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'emoji_style_resolver.dart';

/// Dedicated disk cache manager for themed emoji pack assets so they persist
/// for 365 days without being evicted by heavy chat photos/videos.
class EmojiCacheManager {
  EmojiCacheManager._();

  static const String key = 'themedEmojiPackCache';

  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 365),
      maxNrOfCacheObjects: 2500,
    ),
  );

  static final Set<String> _prewarmedPacks = {};

  /// Silently pre-warms popular emojis for [pack] once per session into the
  /// unified `themedEmojiPackCache` (no-op on web or [EmojiStylePack.nativeSystem]).
  static void prewarmPopular(EmojiStylePack pack) {
    if (kIsWeb || pack == EmojiStylePack.nativeSystem) return;
    if (!_prewarmedPacks.add(pack.storageKey)) return;
    unawaited(_runPrewarm(pack));
  }

  static Future<void> _runPrewarm(EmojiStylePack pack) async {
    for (final emoji in EmojiStyleResolver.popularEmojis) {
      final url = EmojiStyleResolver.toUrl(pack, emoji);
      if (url == null || EmojiStyleResolver.isKnownMissing(pack, emoji)) {
        continue;
      }
      try {
        await instance.getSingleFile(url);
      } catch (_) {
        EmojiStyleResolver.markMissing(pack, emoji);
      }
    }
  }
}

class EmojiStyleNotifier extends Notifier<EmojiStylePack> {
  static const String _prefsKey = 'quest_emoji_style_pack_v1';

  @override
  EmojiStylePack build() {
    _loadSaved();
    return EmojiStylePack.fluent3d;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null) {
        final pack = EmojiStylePack.fromKey(saved);
        if (state != pack) {
          state = pack;
        }
      }
    } catch (_) {}
  }

  Future<void> setStyle(EmojiStylePack pack) async {
    state = pack;
    EmojiCacheManager.prewarmPopular(pack);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, pack.storageKey);
    } catch (_) {}
  }
}

final emojiStyleProvider =
    NotifierProvider<EmojiStyleNotifier, EmojiStylePack>(
  EmojiStyleNotifier.new,
);
