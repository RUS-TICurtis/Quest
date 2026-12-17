import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/features/interaction/feed/data/feed_repository.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/utils/time_utils.dart';

class VideoCommentItem {
  final String id;
  final String authorId;
  final String authorName;
  final String? authorUsername;
  final String? authorAvatarUrl;
  final String text;
  final DateTime createdAt;
  final int likeCount;

  VideoCommentItem({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorUsername,
    this.authorAvatarUrl,
    required this.text,
    required this.createdAt,
    this.likeCount = 0,
  });

  factory VideoCommentItem.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return VideoCommentItem(
      id: json['id']?.toString() ?? '',
      authorId: json['author_id']?.toString() ?? '',
      authorName: profile?['name'] as String? ??
          profile?['username'] as String? ??
          'Explorer',
      authorUsername: profile?['username'] as String?,
      authorAvatarUrl: profile?['avatar_url'] as String?,
      text: json['content'] as String? ?? json['text'] as String? ?? json['comment_text'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class CommentsSheet extends ConsumerStatefulWidget {
  final CreatorVideo video;

  const CommentsSheet({super.key, required this.video});

  static Future<void> show(BuildContext context, CreatorVideo video) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CommentsSheet(video: video),
    );
  }

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final TextEditingController _commentController = TextEditingController();
  final List<VideoCommentItem> _comments = [];
  bool _isLoading = true;
  bool _isPosting = false;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    try {
      final data = await Supabase.instance.client
          .from('video_comments')
          .select('*, profiles(username, name, avatar_url)')
          .eq('video_id', widget.video.id)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false)
          .limit(50);

      if (mounted) {
        setState(() {
          _comments.clear();
          for (final row in data as List) {
            _comments.add(VideoCommentItem.fromJson(row as Map<String, dynamic>));
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _postComment(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isPosting) return;

    HapticFeedback.lightImpact();
    setState(() => _isPosting = true);

    final currentUser = ref.read(userProvider).value;
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? 'u_me';

    // 1. Optimistic insert
    final optimisticComment = VideoCommentItem(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      authorId: currentUserId,
      authorName: currentUser?.name.isNotEmpty == true
          ? currentUser!.name
          : (currentUser?.username ?? 'You'),
      authorUsername: currentUser?.username,
      authorAvatarUrl: currentUser?.avatarUrl,
      text: trimmed,
      createdAt: DateTime.now(),
    );

    setState(() {
      _comments.insert(0, optimisticComment);
      _commentController.clear();
    });

    // 2. Increment comment count in FeedController
    final controller = ref.read(feedControllerProvider);
    controller.incrementCommentCount(widget.video.id);

    // 3. Dispatch to FeedRepository
    try {
      await ref.read(feedRepositoryProvider).commentOnVideo(widget.video.id, trimmed);
    } catch (_) {}

    if (mounted) {
      setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        children: [
          // Drag handle & Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Comments (${_comments.length > widget.video.commentCount ? _comments.length : widget.video.commentCount})',
                      style: TextStyle(
                        color: context.colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20),
                      color: context.colors.textMuted,
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(color: context.colors.border, height: 1),

          // Comments List
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      color: context.colors.questBlue,
                    ),
                  )
                : _comments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.messageCircle,
                          size: 40,
                          color: context.colors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No comments yet',
                          style: TextStyle(
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Be the first to share your thoughts!',
                          style: TextStyle(
                            color: context.colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: _comments.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final comment = _comments[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppAvatar(
                            name: comment.authorName,
                            avatarUrl: comment.authorAvatarUrl,
                            radius: 17,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '@${comment.authorUsername ?? comment.authorName.toLowerCase().replaceAll(' ', '_')}',
                                      style: TextStyle(
                                        color: context.colors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      TimeUtils.formatStoryTime(comment.createdAt),
                                      style: TextStyle(
                                        color: context.colors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  comment.text,
                                  style: TextStyle(
                                    color: context.colors.textPrimary,
                                    fontSize: 14,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),

          // Quick reactions bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: context.colors.background,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: ['🔥', '❤️', '👏', '🎯', '💯', '🙌'].map((emoji) {
                return GestureDetector(
                  onTap: () => _postComment(emoji),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(emoji, style: const TextStyle(fontSize: 20)),
                  ),
                );
              }).toList(),
            ),
          ),

          // Input field
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
            decoration: BoxDecoration(
              color: context.colors.surface,
              border: Border(
                top: BorderSide(color: context.colors.border, width: 1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    style: TextStyle(color: context.colors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Add a comment…',
                      hintStyle: TextStyle(color: context.colors.textMuted, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (val) => _postComment(val),
                  ),
                ),
                IconButton(
                  icon: _isPosting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.colors.questBlue,
                          ),
                        )
                      : Icon(
                          LucideIcons.send,
                          color: context.colors.questBlue,
                        ),
                  onPressed: () => _postComment(_commentController.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
