import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/number_formatter.dart';
import 'package:quest/core/utils/time_ago_formatter.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_bottom_sheet.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/features/society/communities/data/community_post.dart';
import 'package:quest/features/society/communities/data/community_posts_provider.dart';

class CommunityPostCard extends ConsumerStatefulWidget {
  final CommunityPost post;
  final Community community;

  const CommunityPostCard({
    super.key,
    required this.post,
    required this.community,
  });

  @override
  ConsumerState<CommunityPostCard> createState() => _CommunityPostCardState();
}

class _CommunityPostCardState extends ConsumerState<CommunityPostCard> {
  int _localCommentDelta = 0;

  @override
  void didUpdateWidget(covariant CommunityPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.commentCount != widget.post.commentCount) {
      _localCommentDelta = 0;
    }
  }

  Future<void> _openComments() async {
    final post = widget.post;
    var netDelta = 0;
    await CommentBottomSheet.show(
      context,
      target: CommentTarget.communityPost(
        id: post.id,
        creatorId: post.authorId,
        initialCount: (post.commentCount + _localCommentDelta).clamp(0, 1 << 30),
        isLocked: post.isLocked,
      ),
      onCountDelta: (delta) {
        netDelta += delta;
        if (mounted) {
          setState(() => _localCommentDelta += delta);
        }
      },
    );
    if (netDelta != 0 && mounted) {
      ref.invalidate(communityPostsProvider(widget.community.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final community = widget.community;
    final colors = context.colors;
    final effectiveComments =
        (post.commentCount + _localCommentDelta).clamp(0, 1 << 30);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author Header
          Row(
            children: [
              AppAvatar(
                name: post.authorName,
                avatarUrl: post.authorAvatar,
                radius: 14,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  post.authorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (post.isLocked)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    LucideIcons.lock,
                    size: 13,
                    color: colors.textMuted,
                  ),
                ),
              if (post.createdAt != null)
                Text(
                  TimeAgoFormatter.format(post.createdAt!),
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Content
          Text(
            post.content,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 14,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 12),

          // Actions
          Row(
            children: [
              _buildAction(
                icon: LucideIcons.arrowUp,
                label: NumberFormatter.compact(post.upvotes),
                color: community.accentColor,
              ),
              const SizedBox(width: 16),
              Semantics(
                button: true,
                label: 'Comments ($effectiveComments)',
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _openComments();
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: _buildAction(
                      icon: LucideIcons.messageCircle,
                      label: NumberFormatter.compact(effectiveComments),
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                LucideIcons.share2,
                size: 16,
                color: colors.textMuted,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAction({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
