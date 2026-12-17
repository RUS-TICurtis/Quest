import 'package:flutter/material.dart';
import 'package:quest/core/media/overlays/media_overlay_item.dart';
import 'package:quest/core/widgets/media_overlay_content.dart';

/// Read-only overlay layer rendering persisted [MediaOverlayItem]s over videos
/// and photos in Story Viewer & Feed.
///
/// Uses full-bleed viewport coordinates on mobile (`aspectRatio <= 0.75`) and
/// centers a 9:16 frame on wide desktop/tablet screens to prevent horizontal
/// drift while keeping `classicBar` edge-to-edge on phones.
class MediaOverlayLayer extends StatelessWidget {
  final List<MediaOverlayItem> items;

  const MediaOverlayLayer({
    super.key,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          if (maxW <= 0 || maxH <= 0) return const SizedBox.shrink();

          final isWide = (maxW / maxH) > 0.75;
          final frameW = isWide ? (maxH * (9 / 16)).clamp(240.0, maxW) : maxW;
          final frameH = maxH;

          return Center(
            child: SizedBox(
              width: frameW,
              height: frameH,
              child: Stack(
                clipBehavior: Clip.none,
                children: items.map((item) {
                  if (item.type == MediaOverlayType.caption &&
                      item.styleMode == CaptionStyleMode.classicBar) {
                    return Positioned(
                      left: 0,
                      right: 0,
                      top: (item.y * frameH) - 24,
                      child: MediaOverlayContent(
                        item: item,
                        maxWidth: frameW,
                      ),
                    );
                  }

                  return Positioned(
                    left: item.x * frameW,
                    top: item.y * frameH,
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, -0.5),
                      child: Transform.rotate(
                        angle: item.rotation,
                        child: Transform.scale(
                          scale: item.scale,
                          child: MediaOverlayContent(
                            item: item,
                            maxWidth: frameW * 0.84,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }
}
