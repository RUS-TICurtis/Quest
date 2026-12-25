import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/media/media_compressor.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';

class ShareMediaThumbnailCard extends StatelessWidget {
  final CreateSubmissionPayload payload;
  final VoidCallback onEdit;

  const ShareMediaThumbnailCard({
    super.key,
    required this.payload,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isVideo = payload.isVideo;
    final isImage = payload.isImage;
    final mediaPath = payload.effectiveUploadPath;
    final caption = payload.bottomCaption ?? payload.overlayCaption;
    final trimmed = payload.trimmedDuration;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.border.withValues(alpha: 0.6),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // Thumbnail Preview
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 72,
              height: 96,
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isImage && mediaPath != null && !mediaPath.startsWith('http'))
                    Image.file(
                      File(mediaPath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: colors.card,
                        child: Icon(
                          LucideIcons.image,
                          color: colors.textMuted,
                        ),
                      ),
                    )
                  else if (isVideo)
                    _VideoThumbPreview(
                      mediaPath: mediaPath,
                      fallbackColor: colors.card,
                      accentColor: colors.questBlue,
                    )
                  else if (payload.isText)
                    Container(
                      color: payload.textBackgroundColor ?? colors.questBlue,
                      padding: const EdgeInsets.all(6),
                      child: Center(
                        child: Text(
                          payload.textContent ?? '',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      color: colors.card,
                      child: Icon(LucideIcons.clapperboard, color: colors.questBlue),
                    ),

                  // Media Type Badge
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isVideo
                            ? LucideIcons.play
                            : (isImage ? LucideIcons.camera : LucideIcons.type),
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Metadata & Caption summary
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.questBlue.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isVideo ? 'VIDEO' : (isImage ? 'PHOTO' : 'TEXT POST'),
                        style: TextStyle(
                          color: colors.questBlue,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (payload.aspectRatioLabel != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        payload.aspectRatioLabel!,
                        style: TextStyle(color: colors.textMuted, fontSize: 11),
                      ),
                    ],
                    if (trimmed != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${trimmed.inMinutes}:${(trimmed.inSeconds % 60).toString().padLeft(2, '0')}',
                        style: TextStyle(
                          color: colors.questBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  (caption != null && caption.isNotEmpty)
                      ? caption
                      : (payload.isText ? (payload.textContent ?? '') : 'Ready to share with community'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (payload.stickers.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    payload.stickers.join(' '),
                    style: const TextStyle(fontSize: 14),
                  ),
                ],
              ],
            ),
          ),

          // Edit / Adjust Button
          if (!payload.isText)
            IconButton(
              icon: Icon(LucideIcons.pencil, color: colors.questBlue, size: 20),
              tooltip: 'Edit Media',
              onPressed: () {
                HapticFeedback.lightImpact();
                onEdit();
              },
            ),
        ],
      ),
    );
  }
}

class _VideoThumbPreview extends StatelessWidget {
  final String? mediaPath;
  final Color fallbackColor;
  final Color accentColor;

  static final Map<String, File?> _cache = {};

  const _VideoThumbPreview({
    required this.mediaPath,
    required this.fallbackColor,
    required this.accentColor,
  });

  Widget _fallback() => Container(
        color: fallbackColor,
        child: Icon(LucideIcons.clapperboard, color: accentColor, size: 26),
      );

  @override
  Widget build(BuildContext context) {
    final path = mediaPath;
    if (path == null || path.isEmpty || path.startsWith('http')) {
      return _fallback();
    }
    if (_cache.containsKey(path)) {
      final cached = _cache[path];
      if (cached != null) {
        return Image.file(
          cached,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(),
        );
      }
      return _fallback();
    }

    return FutureBuilder<File?>(
      future: MediaCompressor.extractVideoThumbnail(File(path)).then((f) {
        _cache[path] = f;
        return f;
      }),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return _fallback();
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(),
        );
      },
    );
  }
}
