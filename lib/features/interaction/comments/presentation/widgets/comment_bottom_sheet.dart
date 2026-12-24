import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/number_formatter.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/data/comments_controller.dart';
import 'package:quest/features/interaction/comments/data/comments_repository.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_composer_bar.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_thread_block.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Unified two-tier comment bottom sheet shared by Feed Videos and Community Posts.
class CommentBottomSheet extends ConsumerStatefulWidget {
  final CommentTarget target;
  final ValueChanged<int>? onCountDelta;

  const CommentBottomSheet({
    super.key,
    required this.target,
    this.onCountDelta,
  });

  static Future<void> show(
    BuildContext context, {
    required CommentTarget target,
    ValueChanged<int>? onCountDelta,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CommentBottomSheet(
        target: target,
        onCountDelta: onCountDelta,
      ),
    );
  }

  @override
  ConsumerState<CommentBottomSheet> createState() => _CommentBottomSheetState();
}

class _CommentBottomSheetState extends ConsumerState<CommentBottomSheet> {
  final TextEditingController _composerController = TextEditingController();
  final FocusNode _composerFocus = FocusNode();

  String? get _currentUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _composerController.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  void _openProfileById(String userId) {
    if (userId.isEmpty || userId == 'u_me') return;
    Navigator.pop(context);
    if (userId == _currentUserId) {
      context.push('/profile');
    } else {
      context.push('/profile/$userId');
    }
  }

  Future<void> _handleMentionTap(String username) async {
    final userId = await ref
        .read(commentsRepositoryProvider)
        .resolveUserIdByUsername(username);
    if (userId != null && mounted) {
      _openProfileById(userId);
    }
  }

  void _handleHashtagTap(String tag) {
    Navigator.pop(context);
    context.push('/explore/search');
  }

  Future<void> _submitComment() async {
    final text = _composerController.text.trim();
    if (text.isEmpty) return;

    final user = ref.read(userProvider).value;
    final uid = _currentUserId;
    if (uid == null || uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to post a comment')),
      );
      return;
    }

    final displayName = user?.name.isNotEmpty == true
        ? user!.name
        : (user?.username ?? 'Explorer');

    _composerController.clear();
    final ok = await ref
        .read(commentsControllerProvider(widget.target).notifier)
        .postComment(
          rawText: text,
          currentUserId: uid,
          currentUserName: displayName,
          currentUsername: user?.username,
          currentAvatarUrl: user?.avatarUrl,
          onCountDelta: widget.onCountDelta,
        );

    if (!ok && mounted) {
      _composerController.text = text;
    }
  }

  Future<void> _confirmDelete(CommentItem comment) async {
    final colors = context.colors;
    final hasReplies = !comment.isReply && comment.replyCount > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Delete Comment?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          hasReplies
              ? 'This will permanently delete this comment and its ${comment.replyCount} ${comment.replyCount == 1 ? 'reply' : 'replies'}.'
              : 'This will permanently remove this comment.',
          style: TextStyle(color: colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(
              'Delete',
              style: TextStyle(
                color: colors.crimson,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref
        .read(commentsControllerProvider(widget.target).notifier)
        .deleteComment(comment, onCountDelta: widget.onCountDelta);
  }

  Future<void> _toggleHidden(CommentItem comment) async {
    final nextHidden = !comment.isHidden;
    final notifier =
        ref.read(commentsControllerProvider(widget.target).notifier);
    final ok = await notifier.setHidden(
      comment,
      hidden: nextHidden,
      onCountDelta: widget.onCountDelta,
    );
    if (ok && nextHidden && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Comment hidden'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              notifier.setHidden(
                comment.copyWith(status: 'hidden'),
                hidden: false,
                onCountDelta: widget.onCountDelta,
              );
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.of(context);
    final bottomPad = math.max(media.viewInsets.bottom, media.padding.bottom);
    final state = ref.watch(commentsControllerProvider(widget.target));
    final notifier =
        ref.read(commentsControllerProvider(widget.target).notifier);
    final viewer = ref.watch(userProvider).value;

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      snap: true,
      snapSizes: const [0.68, 0.95],
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(bottom: bottomPad),
          child: Column(
            children: [
              // Drag handle + Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 12, 8),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          'Comments (${NumberFormatter.compact(state.totalCount)})',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Spacer(),
                        // Top / Newest pill toggle
                        _SortTogglePill(
                          current: state.sortMode,
                          onChanged: (mode) {
                            HapticFeedback.selectionClick();
                            notifier.setSortMode(mode);
                          },
                        ),
                        const SizedBox(width: 6),
                        Semantics(
                          button: true,
                          label: 'Close comments',
                          child: IconButton(
                            tooltip: 'Close',
                            icon: const Icon(LucideIcons.x, size: 20),
                            color: colors.textMuted,
                            onPressed: () => Navigator.pop(context),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ),
                      ],
                    ),
                    if (state.canViewHidden && state.hiddenCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              notifier.toggleShowHidden();
                            },
                            child: Text(
                              state.showHidden
                                  ? 'Hide hidden comments (${state.hiddenCount})'
                                  : 'Show hidden (${state.hiddenCount})',
                              style: TextStyle(
                                color: colors.questBlue,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Divider(color: colors.border, height: 1),

              // Comments List
              Expanded(
                child: state.isLoading
                    ? Center(
                        child:
                            CircularProgressIndicator(color: colors.questBlue),
                      )
                    : state.hasLoadError
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(LucideIcons.wifiOff,
                                    size: 36, color: colors.textMuted),
                                const SizedBox(height: 10),
                                Text(
                                  'Could not load comments',
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: notifier.loadInitial,
                                  icon: const Icon(LucideIcons.refreshCw,
                                      size: 15),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        : state.comments.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(LucideIcons.messageCircle,
                                        size: 40, color: colors.textMuted),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No comments yet',
                                      style: TextStyle(
                                        color: colors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.target.isLocked
                                          ? 'Comments are locked on this post.'
                                          : 'Be the first to share your thoughts!',
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                color: colors.questBlue,
                                onRefresh: notifier.loadInitial,
                                child: NotificationListener<ScrollNotification>(
                                  onNotification: (n) {
                                    if (n.metrics.pixels >=
                                        n.metrics.maxScrollExtent - 240) {
                                      notifier.loadMore();
                                    }
                                    return false;
                                  },
                                  child: ListView.separated(
                                    controller: scrollController,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    itemCount: state.comments.length +
                                        (state.isLoadingMore ? 1 : 0),
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 16),
                                    itemBuilder: (context, index) {
                                      if (index >= state.comments.length) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          child: Center(
                                            child: SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: colors.questBlue,
                                              ),
                                            ),
                                          ),
                                        );
                                      }

                                      final item = state.comments[index];
                                      return CommentThreadBlock(
                                        comment: item,
                                        expandedReplies: state
                                            .expandedRepliesByParent[item.id],
                                        hasMoreReplies:
                                            state.replyCursors[item.id] != null,
                                        isLoadingReplies: state
                                            .loadingRepliesFor
                                            .contains(item.id),
                                        onProfileTap: (c) =>
                                            _openProfileById(c.authorId),
                                        onReplyTap: (c) {
                                          notifier.setReplyTarget(c);
                                          _composerFocus.requestFocus();
                                        },
                                        onLikeTap: (c) => notifier.toggleLike(
                                          c,
                                          currentUserId: _currentUserId,
                                        ),
                                        onPinTap: notifier.togglePin,
                                        onHideToggleTap: _toggleHidden,
                                        onDeleteTap: _confirmDelete,
                                        onLoadMoreReplies: () =>
                                            notifier.loadMoreReplies(item.id),
                                        onCollapseReplies: () =>
                                            notifier.collapseReplies(item.id),
                                        onMentionTap: _handleMentionTap,
                                        onHashtagTap: _handleHashtagTap,
                                      );
                                    },
                                  ),
                                ),
                              ),
              ),

              if (state.inlineError != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  color: colors.crimson.withValues(alpha: 0.14),
                  child: Text(
                    state.inlineError!,
                    style: TextStyle(
                      color: colors.crimson,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

              // Sticky Composer
              CommentComposerBar(
                controller: _composerController,
                focusNode: _composerFocus,
                isLocked: widget.target.isLocked,
                isPosting: state.isPosting,
                replyTarget: state.replyTarget,
                viewerName: viewer?.name.isNotEmpty == true
                    ? viewer!.name
                    : (viewer?.username ?? 'You'),
                viewerAvatarUrl: viewer?.avatarUrl,
                onCancelReply: () => notifier.setReplyTarget(null),
                onSubmit: _submitComment,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SortTogglePill extends StatelessWidget {
  final CommentSortMode current;
  final ValueChanged<CommentSortMode> onChanged;

  const _SortTogglePill({
    required this.current,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: CommentSortMode.values.map((mode) {
          final selected = mode == current;
          return GestureDetector(
            onTap: () => onChanged(mode),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: selected ? colors.questBlue : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                mode.label,
                style: TextStyle(
                  color: selected ? Colors.white : colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
