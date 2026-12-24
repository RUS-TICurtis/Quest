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
