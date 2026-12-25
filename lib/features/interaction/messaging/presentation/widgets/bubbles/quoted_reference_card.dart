import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Compact WhatsApp-style quoted reference card used for:
/// 1. Status replies (both composer preview banner and in-chat bubble).
/// 2. Feed experience shares inside chat bubbles.
///
/// Supports self-contained base64 micro-thumbnails, network thumbnail URLs,
/// and styled text-status color swatches so expired statuses never break.
class QuotedReferenceCard extends StatelessWidget {
  final String authorName;
  final String badgeLabel; // e.g. 'Status' or 'Feed'
  final String mediaType; // 'image' | 'video' | 'text' | 'voice'
  final String? snippet;
  final int? durationSeconds;
  final String? thumbnail; // URL or base64-encoded JPEG bytes
  final String? bgColorHex;
  final Color accentColor;
  final bool onDarkBubble;
  final double thumbnailSize;
  final VoidCallback? onTap;

  const QuotedReferenceCard({
    super.key,
    required this.authorName,
    required this.badgeLabel,
    required this.mediaType,
    required this.accentColor,
    this.snippet,
    this.durationSeconds,
    this.thumbnail,
    this.bgColorHex,
    this.onDarkBubble = false,
    this.thumbnailSize = 48,
    this.onTap,
  });

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  IconData _mediaIcon() {
    switch (mediaType) {
      case 'video':
        return LucideIcons.video;
      case 'voice':
        return LucideIcons.mic;
      case 'text':
        return LucideIcons.type;
      case 'image':
      default:
        return LucideIcons.camera;
    }
  }

  String _resolvedSnippet() {
    final text = snippet?.trim() ?? '';
    if (text.isNotEmpty) return text;
    switch (mediaType) {
      case 'video':
        return durationSeconds != null && durationSeconds! > 0
            ? 'Video (${_formatDuration(durationSeconds!)})'
            : 'Video';
      case 'voice':
        return durationSeconds != null && durationSeconds! > 0
            ? 'Voice (${_formatDuration(durationSeconds!)})'
            : 'Voice';
      case 'text':
        return 'Text status';
      case 'image':
      default:
        return 'Photo';
    }
  }

  Color? _parseHexColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final clean = hex.replaceAll('#', '');
    final full = clean.length == 6 ? 'FF$clean' : clean;
    final value = int.tryParse(full, radix: 16);
    return value != null ? Color(value) : null;
  }

  Widget _buildThumbnail(BuildContext context) {
    final raw = thumbnail?.trim() ?? '';
    final isVideo = mediaType == 'video';
    final isNetwork = raw.startsWith('http://') || raw.startsWith('https://');
    final swatchColor = _parseHexColor(bgColorHex);

    Widget content;
    if (raw.isNotEmpty && isNetwork) {
      content = CachedNetworkImage(
        imageUrl: raw,
        width: thumbnailSize,
        height: thumbnailSize,
        memCacheWidth: 160,
        fit: BoxFit.cover,
        placeholder: (_, _) => _fallbackBox(swatchColor),
        errorWidget: (_, _, _) => _fallbackBox(swatchColor),
      );
    } else if (raw.isNotEmpty && !raw.startsWith('/')) {
      try {
        final bytes = base64Decode(raw);
        content = Image.memory(
          bytes,
          width: thumbnailSize,
          height: thumbnailSize,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallbackBox(swatchColor),
        );
      } catch (_) {
        content = _fallbackBox(swatchColor);
      }
    } else {
      content = _fallbackBox(swatchColor);
    }

    return SizedBox(
      width: thumbnailSize,
      height: thumbnailSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          content,
          if (isVideo)
            Center(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.play,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fallbackBox(Color? swatchColor) {
    return Container(
      width: thumbnailSize,
      height: thumbnailSize,
      color: swatchColor ?? accentColor.withValues(alpha: 0.22),
      child: Icon(
        _mediaIcon(),
        size: 18,
        color: swatchColor != null ? Colors.white : accentColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = onDarkBubble
        ? Colors.black.withValues(alpha: 0.2)
        : (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.06));
    final titleColor = onDarkBubble ? Colors.white : accentColor;
    final mutedColor = onDarkBubble
        ? Colors.white.withValues(alpha: 0.72)
        : context.colors.textMuted;

    final card = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        color: cardBg,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 4dp solid vertical accent bar
              Container(width: 4, color: accentColor),
              // Text content
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: authorName,
                              style: TextStyle(
                                color: titleColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            TextSpan(
                              text: ' • $badgeLabel',
                              style: TextStyle(
                                color: mutedColor,
                                fontWeight: FontWeight.w500,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(_mediaIcon(), size: 12.5, color: mutedColor),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _resolvedSnippet(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: 11.5,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              // Flush-right square thumbnail
              _buildThumbnail(context),
            ],
          ),
        ),
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: card,
      ),
    );
  }
}
