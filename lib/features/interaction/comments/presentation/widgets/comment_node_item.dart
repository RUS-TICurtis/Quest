import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/number_formatter.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_text_span_builder.dart';

/// Compact, reusable comment or reply row displaying avatar, creator/pinned
/// signals, expandable highlighted body, moderation menu, and like column.
class CommentNodeItem extends StatelessWidget {
  final CommentItem comment;
  final bool isReply;
  final VoidCallback onProfileTap;
  final VoidCallback onReplyTap;
  final VoidCallback onLikeTap;
  final VoidCallback? onPinTap;
  final VoidCallback? onHideToggleTap;
  final VoidCallback? onDeleteTap;
  final ValueChanged<String>? onMentionTap;
  final ValueChanged<String>? onHashtagTap;

  const CommentNodeItem({
    super.key,
    required this.comment,
    this.isReply = false,
    required this.onProfileTap,
    required this.onReplyTap,
    required this.onLikeTap,
    this.onPinTap,
    this.onHideToggleTap,
    this.onDeleteTap,
    this.onMentionTap,
    this.onHashtagTap,
  });

  bool get _hasModerationActions =>
      (comment.canPin && !isReply && onPinTap != null) ||
      (comment.canHide && onHideToggleTap != null) ||
      (comment.canDelete && onDeleteTap != null);

  void _showActionsSheet(BuildContext context) {
    if (!_hasModerationActions) return;
    HapticFeedback.selectionClick();
    final colors = context.colors;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (comment.canPin && !isReply && onPinTap != null)
                ListTile(
                  leading: Icon(LucideIcons.pin, color: colors.questBlue),
                  title: Text(
                    comment.isPinned ? 'Unpin Comment' : 'Pin Comment',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onPinTap!();
                  },
                ),
              if (comment.canHide && onHideToggleTap != null)
                ListTile(
                  leading: Icon(
                    comment.isHidden ? LucideIcons.eye : LucideIcons.eyeOff,
                    color: colors.textPrimary,
                  ),
                  title: Text(
                    comment.isHidden ? 'Unhide Comment' : 'Hide Comment',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onHideToggleTap!();
                  },
                ),
              if (comment.canDelete && onDeleteTap != null)
                ListTile(
                  leading: Icon(LucideIcons.trash2, color: colors.crimson),
                  title: Text(
                    'Delete Comment',
                    style: TextStyle(
                      color: colors.crimson,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onDeleteTap!();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Opacity(
      opacity: comment.isHidden ? 0.55 : 1.0,
      child: GestureDetector(
        onLongPress: _hasModerationActions ? () => _showActionsSheet(context) : null,
        behavior: HitTestBehavior.translucent,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: Avatar
            Semantics(
              button: true,
              label: 'View ${comment.displayHandle} profile',
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onProfileTap();
                },
                child: AppAvatar(
                  name: comment.authorName,
                  avatarUrl: comment.authorAvatarUrl,
                  radius: isReply ? 12 : 18,
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Center: Header + Body + Action Row
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (comment.isPinned || comment.isHidden)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          if (comment.isPinned) ...[
                            Icon(LucideIcons.pin,
                                size: 11, color: colors.questBlue),
                            const SizedBox(width: 4),
                            Text(
                              'Pinned',
                              style: TextStyle(
                                color: colors.questBlue,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (comment.isHidden) ...[
                            Icon(LucideIcons.eyeOff,
                                size: 11, color: colors.textMuted),
                            const SizedBox(width: 4),
                            Text(
                              'Hidden',
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                  // Handle + Creator Pill + Timestamp
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onProfileTap();
                        },
                        child: Text(
                          comment.displayHandle,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (comment.isAuthorCreator)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.questBlue.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Creator',
                            style: TextStyle(
                              color: colors.questBlue,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (isReply &&
                          comment.replyToUsername != null &&
                          comment.replyToUsername!.isNotEmpty)
                        Text(
                          '▸ @${comment.replyToUsername}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      Text(
                        TimeUtils.formatStoryTime(comment.createdAt),
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),

                  // Comment Body
                  ExpandableCommentBody(
                    text: comment.body,
                    onMentionTap: onMentionTap,
                    onHashtagTap: onHashtagTap,
                  ),
                  const SizedBox(height: 6),

                  // Footer Action Row
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onReplyTap();
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 14, top: 2, bottom: 2),
                          child: Text(
                            'Reply',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (comment.isCreatorLiked)
                        Container(
                          margin: const EdgeInsets.only(right: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.favorite_rounded,
                                size: 11,
                                color: Colors.redAccent,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'Creator',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (comment.isHidden &&
                          comment.canHide &&
                          onHideToggleTap != null)
                        GestureDetector(
                          onTap: onHideToggleTap,
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Text(
                              'Unhide',
                              style: TextStyle(
                                color: colors.questBlue,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      if (_hasModerationActions)
                        Semantics(
                          button: true,
                          label: 'Comment options',
                          child: GestureDetector(
                            onTap: () => _showActionsSheet(context),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Icon(
                                LucideIcons.ellipsis,
                                size: 15,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Right: Like button & count
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: comment.hasLiked ? 'Unlike comment' : 'Like comment',
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onLikeTap();
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey('clike_${comment.id}_${comment.hasLiked}'),
                        tween: Tween(
                          begin: comment.hasLiked ? 0.78 : 1.0,
                          end: 1.0,
                        ),
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Icon(
                          comment.hasLiked
                              ? Icons.favorite_rounded
                              : LucideIcons.heart,
                          size: 16,
                          color: comment.hasLiked
                              ? Colors.redAccent
                              : colors.textMuted,
                        ),
                      ),
                      if (comment.likeCount > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          NumberFormatter.compact(comment.likeCount),
                          style: TextStyle(
                            color: comment.hasLiked
                                ? Colors.redAccent
                                : colors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
