import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/emoji/emoji_style_provider.dart';
import 'package:quest/core/emoji/emoji_style_resolver.dart';

/// Renders an emoji using the user's selected [EmojiStylePack] (CDN-cached
/// WebP/PNG with 365-day disk persistence) and falls back seamlessly to the
/// native system glyph when offline or unavailable.
class ThemedEmoji extends ConsumerWidget {
  const ThemedEmoji({
    super.key,
    required this.emoji,
    this.size = 28,
  });

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = ref.watch(emojiStyleProvider);
    final url = EmojiStyleResolver.toUrl(pack, emoji);

    if (url == null || EmojiStyleResolver.isKnownMissing(pack, emoji)) {
      return _NativeEmojiGlyph(emoji: emoji, size: size);
    }

    return CachedNetworkImage(
      key: ValueKey(url),
      imageUrl: url,
      cacheManager: EmojiCacheManager.instance,
      width: size,
      height: size,
      memCacheWidth: (size * 2).round().clamp(32, 256),
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => _NativeEmojiGlyph(emoji: emoji, size: size),
      errorWidget: (_, _, _) {
        EmojiStyleResolver.markMissing(pack, emoji);
        return _NativeEmojiGlyph(emoji: emoji, size: size);
      },
    );
  }
}

class _NativeEmojiGlyph extends StatelessWidget {
  const _NativeEmojiGlyph({required this.emoji, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          emoji,
          style: TextStyle(fontSize: size * 0.82, height: 1.0),
        ),
      ),
    );
  }
}
