import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/number_formatter.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Right-side vertical action rail for [FeedScreen].
///
/// Displays the creator avatar (with quick-message badge), animated filled/outlined
/// like button, comments button, share button, and more-options button with
/// tabular compact counts and readability shadows.
class FeedActionRail extends StatelessWidget {
  final CreatorVideo video;
  final bool isOwnVideo;
  final VoidCallback onProfileTap;
  final VoidCallback? onMessageCreator;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback onMore;

  const FeedActionRail({
    super.key,
    required this.video,
    required this.isOwnVideo,
    required this.onProfileTap,
    this.onMessageCreator,
    required this.onLike,
    required this.onComment,
    required this.onShare,
    required this.onMore,
  });

  static const _iconShadow = [
    Shadow(blurRadius: 10, color: Color(0xAA000000), offset: Offset(0, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Creator Avatar + quick message badge
        Semantics(
          button: true,
          label: 'View ${video.creatorUsername ?? "creator"} profile',
          child: SizedBox(
            width: 48,
            height: 54,
            child: Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onProfileTap();
                  },
                  child: AppAvatar(
                    name: video.creatorUsername ?? 'Creator',
                    avatarUrl: video.creatorAvatarUrl,
                    radius: 22,
                    border: Border.all(color: Colors.white, width: 1.8),
                  ),
                ),
                if (!isOwnVideo && onMessageCreator != null)
                  Positioned(
                    bottom: 0,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onMessageCreator!();
                      },
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colors.questBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: const Icon(
                          LucideIcons.send,
                          color: Colors.white,
                          size: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Like Button (filled red heart when liked + 160ms scale feedback)
        _FeedRailButton(
          semanticLabel: video.isLiked ? 'Unlike video' : 'Like video',
          onTap: onLike,
          iconWidget: TweenAnimationBuilder<double>(
            key: ValueKey('like_${video.id}_${video.isLiked}'),
            tween: Tween(begin: video.isLiked ? 0.8 : 1.0, end: 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Icon(
              video.isLiked ? Icons.favorite_rounded : LucideIcons.heart,
              color: video.isLiked ? Colors.redAccent : Colors.white,
              size: 31,
              shadows: _iconShadow,
            ),
          ),
          label: NumberFormatter.compact(video.likeCount),
        ),
        const SizedBox(height: 16),

        // Comment Button
        _FeedRailButton(
          semanticLabel: 'Comments (${video.commentCount})',
          onTap: onComment,
          iconWidget: const Icon(
            LucideIcons.messageCircle,
            color: Colors.white,
            size: 29,
            shadows: _iconShadow,
          ),
          label: NumberFormatter.compact(video.commentCount),
        ),
        const SizedBox(height: 16),

        // Share Button
        _FeedRailButton(
          semanticLabel: 'Share video',
          onTap: onShare,
          iconWidget: const Icon(
            LucideIcons.share2,
            color: Colors.white,
            size: 28,
            shadows: _iconShadow,
          ),
          label: video.shareCount > 0
              ? NumberFormatter.compact(video.shareCount)
              : 'Share',
        ),
        const SizedBox(height: 14),

        // More Options Button
        Semantics(
          button: true,
          label: 'More options',
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onMore();
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.ellipsis,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedRailButton extends StatelessWidget {
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget iconWidget;
  final String label;

  const _FeedRailButton({
    required this.semanticLabel,
    required this.onTap,
    required this.iconWidget,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              iconWidget,
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                  shadows: [
                    Shadow(
                      blurRadius: 8,
                      color: Color(0xCC000000),
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
