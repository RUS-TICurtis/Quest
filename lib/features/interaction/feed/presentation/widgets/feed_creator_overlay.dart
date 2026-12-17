import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/utils/number_formatter.dart';
import 'package:quest/core/widgets/expandable_caption.dart';

/// Bottom-left creator identity, title, view count, and expandable caption
/// overlay for [FeedScreen].
class FeedCreatorOverlay extends StatelessWidget {
  final CreatorVideo video;
  final VoidCallback onProfileTap;

  const FeedCreatorOverlay({
    super.key,
    required this.video,
    required this.onProfileTap,
  });

  static const _textShadow = [
    Shadow(blurRadius: 8, color: Color(0xCC000000), offset: Offset(0, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final handle = (video.creatorUsername != null &&
            video.creatorUsername!.trim().isNotEmpty)
        ? '@${video.creatorUsername!.trim()}'
        : '@explorer';
    final hasTitle = video.title.trim().isNotEmpty &&
        video.title.trim() != video.description.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            onProfileTap();
          },
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  handle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    shadows: _textShadow,
                  ),
                ),
              ),
              if (video.viewCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.eye,
                        size: 11,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        NumberFormatter.compact(video.viewCount),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasTitle) ...[
          const SizedBox(height: 5),
          Text(
            video.title.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              shadows: _textShadow,
            ),
          ),
        ],
        if (video.description.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          ExpandableCaption(
            text: video.description.trim(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              height: 1.35,
              shadows: _textShadow,
            ),
            maxLines: 2,
          ),
        ],
      ],
    );
  }
}
