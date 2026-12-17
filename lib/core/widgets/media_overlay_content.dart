import 'package:flutter/material.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/theme/app_colors.dart';

/// Pure stateless renderer for a single [MediaOverlayItem] (caption or emoji
/// sticker) shared by the editor and read-only Story/Feed playback layers.
class MediaOverlayContent extends StatelessWidget {
  final MediaOverlayItem item;
  final double maxWidth;

  const MediaOverlayContent({
    super.key,
    required this.item,
    this.maxWidth = 300,
  });

  @override
  Widget build(BuildContext context) {
    if (item.type == MediaOverlayType.sticker) {
      return Text(
        item.text,
        style: const TextStyle(
          fontSize: 56,
          height: 1.05,
          shadows: [
            Shadow(blurRadius: 10, color: Colors.black38, offset: Offset(0, 2)),
          ],
        ),
      );
    }

    switch (item.styleMode) {
      case CaptionStyleMode.classicBar:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Colors.black54,
          child: Text(
            item.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w500,
              height: 1.25,
            ),
          ),
        );

      case CaptionStyleMode.solidPill:
        final fg = item.color.computeLuminance() > 0.55
            ? Colors.black
            : Colors.white;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: item.color,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(
                  blurRadius: 10,
                  color: Colors.black38,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              item.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        );

      case CaptionStyleMode.translucentPill:
        final fg = item.color.computeLuminance() > 0.65
            ? Colors.black87
            : Colors.white;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  blurRadius: 12,
                  color: Colors.black26,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              item.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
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
              textAlign: TextAlign.center,
              style: TextStyle(
                color: item.color == Colors.black87 ? Colors.white : item.color,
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
              textAlign: TextAlign.center,
              style: TextStyle(
                color: item.color == Colors.black87 ? Colors.white : item.color,
                fontFamily: 'monospace',
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                height: 1.3,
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
              textAlign: TextAlign.center,
              style: TextStyle(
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
        );
    }
  }
}
