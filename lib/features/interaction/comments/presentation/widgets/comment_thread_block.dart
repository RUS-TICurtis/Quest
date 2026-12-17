import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_node_item.dart';

/// Renders a top-level comment, its visible 2nd-tier replies (preview slice or
/// paginated expansion), and the inline `View X more replies` / `Hide replies`
/// control.
class CommentThreadBlock extends StatelessWidget {
  final CommentItem comment;
  final List<CommentItem>? expandedReplies;
  final bool hasMoreReplies;
  final bool isLoadingReplies;
  final ValueChanged<CommentItem> onProfileTap;
  final ValueChanged<CommentItem> onReplyTap;
  final ValueChanged<CommentItem> onLikeTap;
  final ValueChanged<CommentItem> onPinTap;
  final ValueChanged<CommentItem> onHideToggleTap;
  final ValueChanged<CommentItem> onDeleteTap;
  final VoidCallback onLoadMoreReplies;
  final VoidCallback onCollapseReplies;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<String>? onHashtagTap;

  const CommentThreadBlock({
    super.key,
    required this.comment,
    required this.expandedReplies,
    required this.hasMoreReplies,
    required this.isLoadingReplies,
    required this.onProfileTap,
    required this.onReplyTap,
    required this.onLikeTap,
    required this.onPinTap,
    required this.onHideToggleTap,
    required this.onDeleteTap,
    required this.onLoadMoreReplies,
    required this.onCollapseReplies,
    this.onMentionTap,
    this.onHashtagTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isExpanded = expandedReplies != null;
    final visibleReplies = isExpanded ? expandedReplies! : comment.previewReplies;
    final remaining = comment.replyCount - visibleReplies.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CommentNodeItem(
          comment: comment,
          isReply: false,
          onProfileTap: () => onProfileTap(comment),
          onReplyTap: () => onReplyTap(comment),
          onLikeTap: () => onLikeTap(comment),
          onPinTap: comment.canPin ? () => onPinTap(comment) : null,
          onHideToggleTap:
              comment.canHide ? () => onHideToggleTap(comment) : null,
          onDeleteTap: comment.canDelete ? () => onDeleteTap(comment) : null,
          onMentionTap: onMentionTap,
          onHashtagTap: onHashtagTap,
        ),

        if (visibleReplies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 40, top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < visibleReplies.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  CommentNodeItem(
                    comment: visibleReplies[i],
                    isReply: true,
                    onProfileTap: () => onProfileTap(visibleReplies[i]),
                    onReplyTap: () => onReplyTap(visibleReplies[i]),
                    onLikeTap: () => onLikeTap(visibleReplies[i]),
                    onHideToggleTap: visibleReplies[i].canHide
                        ? () => onHideToggleTap(visibleReplies[i])
                        : null,
                    onDeleteTap: visibleReplies[i].canDelete
                        ? () => onDeleteTap(visibleReplies[i])
                        : null,
                    onMentionTap: onMentionTap,
                    onHashtagTap: onHashtagTap,
                  ),
                ],
              ],
            ),
          ),

        // Inline reply expansion / collapse trigger
        if (comment.replyCount > 0 &&
            (remaining > 0 || (isExpanded && hasMoreReplies) || isExpanded))
          Padding(
            padding: const EdgeInsets.only(left: 40, top: 10),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 1,
                  color: colors.border,
                ),
                const SizedBox(width: 8),
                if (isLoadingReplies)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: colors.questBlue,
                    ),
                  )
                else if (remaining > 0 || (isExpanded && hasMoreReplies))
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onLoadMoreReplies();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      remaining > 0
                          ? 'View $remaining more ${remaining == 1 ? 'reply' : 'replies'}'
                          : 'View more replies',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (isExpanded && comment.replyCount > 2)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onCollapseReplies();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      'Hide replies',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
