import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/emoji/fluent_3d_emoji_service.dart';

/// Renders a glossy Microsoft Fluent 3D WebP emoji cached persistently on disk
/// via [EmojiCacheManager], with seamless fallback to the native system glyph
/// when loading, offline, or for unsupported codepoints.
class Fluent3dEmoji extends StatelessWidget {
  final String emoji;
  final double size;

  const Fluent3dEmoji({
    super.key,
    required this.emoji,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    final url = Fluent3dEmojiResolver.toUrl(emoji);
    if (url == null) {
      return _NativeEmojiFallback(emoji: emoji, size: size);
    }

    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: EmojiCacheManager.instance,
      width: size,
      height: size,
      memCacheWidth: (size * 2).round(),
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => _NativeEmojiFallback(emoji: emoji, size: size),
      errorWidget: (_, _, _) {
        Fluent3dEmojiResolver.markMissing(emoji);
        return _NativeEmojiFallback(emoji: emoji, size: size);
      },
    );
  }
}

class _NativeEmojiFallback extends StatelessWidget {
  final String emoji;
  final double size;

  const _NativeEmojiFallback({
    required this.emoji,
    required this.size,
  });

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
