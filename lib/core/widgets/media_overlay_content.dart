import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/widgets/themed_emoji.dart';
import 'package:quest/core/widgets/per_line_pill_painter.dart';

/// Pure stateless renderer for a single [MediaOverlayItem] (caption or emoji
/// sticker) shared by the editor, photo burn-in, and Story/Feed playback layers.
class MediaOverlayContent extends StatelessWidget {
  final MediaOverlayItem item;
  final double maxWidth;

  const MediaOverlayContent({
    super.key,
    required this.item,
    this.maxWidth = 300,
  });

  /// Returns `Colors.black` on bright/pastel pill backgrounds (`luminance > 0.65`)
  /// and `Colors.white` on dark or saturated colors.
  static Color contrastForegroundFor(Color background) {
    return background.computeLuminance() > 0.65 ? Colors.black : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    if (item.type == MediaOverlayType.sticker) {
      if (item.text.startsWith('http://') || item.text.startsWith('https://')) {
        return SizedBox(
          width: 116,
          height: 116,
          child: CachedNetworkImage(
            memCacheWidth: 240,
            imageUrl: item.text,
            fit: BoxFit.contain,
            errorWidget: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white54,
              size: 32,
            ),
          ),
        );
      }
      return ThemedEmoji(emoji: item.text, size: 60);
    }

    switch (item.styleMode) {
      case CaptionStyleMode.classicBar:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Colors.black54,
          child: Text(
            item.text,
            textAlign: item.textAlign,
            style: item.fontStyle.applyTo(
              const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 1.25,
              ),
            ),
          ),
        );

      case CaptionStyleMode.solidPill:
        final fg = contrastForegroundFor(item.color);
        return PerLinePillText(
          text: item.text,
          textAlign: item.textAlign,
          maxWidth: maxWidth,
          pillColor: item.color,
          borderRadius: 10,
          horizontalPadding: 12,
          verticalPadding: 4,
          style: item.fontStyle.applyTo(
            TextStyle(
              color: fg,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.32,
            ),
          ),
        );

      case CaptionStyleMode.translucentPill:
        final fg = contrastForegroundFor(item.color);
        return PerLinePillText(
          text: item.text,
          textAlign: item.textAlign,
          maxWidth: maxWidth,
          pillColor: item.color.withValues(alpha: 0.62),
          borderRadius: 10,
          horizontalPadding: 12,
          verticalPadding: 4,
          style: item.fontStyle.applyTo(
            TextStyle(
              color: fg,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.32,
            ),
          ),
        );

      case CaptionStyleMode.outlineOnly:
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              item.text,
              textAlign: item.textAlign,
              style: item.fontStyle.applyTo(
                TextStyle(
                  color:
                      item.color == Colors.black87 ? Colors.white : item.color,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  shadows: const [
                    Shadow(
                      offset: Offset(-1.5, -1.5),
                      blurRadius: 4,
                      color: Colors.black87,
                    ),
                    Shadow(
                      offset: Offset(1.5, -1.5),
                      blurRadius: 4,
                      color: Colors.black87,
                    ),
                    Shadow(
                      offset: Offset(1.5, 1.5),
                      blurRadius: 4,
                      color: Colors.black87,
                    ),
                    Shadow(
                      offset: Offset(-1.5, 1.5),
                      blurRadius: 4,
                      color: Colors.black87,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

      case CaptionStyleMode.typewriter:
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              item.text,
              textAlign: item.textAlign,
              style: CaptionFontStyle.typewriter.applyTo(
                TextStyle(
                  color:
                      item.color == Colors.black87 ? Colors.white : item.color,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ),
        );

      case CaptionStyleMode.neon:
        final glow =
            item.color == Colors.black87 ? AppColors.questBlue : item.color;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              item.text,
              textAlign: item.textAlign,
              style: item.fontStyle.applyTo(
                TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  shadows: [
                    Shadow(blurRadius: 6, color: glow),
                    Shadow(blurRadius: 14, color: glow),
                    Shadow(blurRadius: 26, color: glow.withValues(alpha: 0.85)),
                  ],
                ),
              ),
            ),
          ),
        );
    }
  }
}
