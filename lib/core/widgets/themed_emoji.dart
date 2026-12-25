import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/emoji/emoji_style_provider.dart';
import 'package:quest/core/emoji/emoji_style_resolver.dart';
import 'package:quest/core/emoji/fluent_3d_sprite_atlas.dart';

/// Renders an emoji using Quest's zero-bloat fallback chain:
/// 1. **Bundled Fluent 3D Sprite Atlas** (0ms, 100% offline, 1 texture in RAM)
/// 2. **Selected pack CDN** (skin-tone variants or Tossface, 365-day disk cache)
/// 3. **Google Noto Color Emoji** (open-source cross-platform fallback)
/// 4. **Native OS glyph** (last-resort offline placeholder)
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

    if (pack == EmojiStylePack.nativeSystem) {
      return _NativeEmojiGlyph(emoji: emoji, size: size);
    }

    // 1. Instant 0ms offline Fluent 3D sprite sheet lookup
    if (pack == EmojiStylePack.fluent3d) {
      final atlas = ref.watch(fluent3dSpriteAtlasProvider).value;
      final spriteIndex = atlas?.indexFor(emoji);
      if (atlas != null && spriteIndex != null) {
        return Fluent3DGlyph(atlas: atlas, index: spriteIndex, size: size);
      }
    }

    // 2. On-demand disk-cached CDN for unbundled variants (e.g. skin tones, Tossface)
    final url = EmojiStyleResolver.toUrl(pack, emoji);
    if (url == null || EmojiStyleResolver.isKnownMissing(pack, emoji)) {
      return _NotoFallbackEmoji(emoji: emoji, size: size);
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
      placeholder: (_, _) => _NotoFallbackEmoji(emoji: emoji, size: size),
      errorWidget: (_, _, _) {
        EmojiStyleResolver.markMissing(pack, emoji);
        return _NotoFallbackEmoji(emoji: emoji, size: size);
      },
    );
  }
}

class _NotoFallbackEmoji extends StatelessWidget {
  const _NotoFallbackEmoji({required this.emoji, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    final notoUrl = EmojiStyleResolver.notoFallbackUrl(emoji);
    if (notoUrl == null || EmojiStyleResolver.isKnownMissingNoto(emoji)) {
      return _NativeEmojiGlyph(emoji: emoji, size: size);
    }

    return CachedNetworkImage(
      key: ValueKey(notoUrl),
      imageUrl: notoUrl,
      cacheManager: EmojiCacheManager.instance,
      width: size,
      height: size,
      memCacheWidth: (size * 2).round().clamp(32, 256),
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => _NativeEmojiGlyph(emoji: emoji, size: size),
      errorWidget: (_, _, _) {
        EmojiStyleResolver.markMissingNoto(emoji);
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
