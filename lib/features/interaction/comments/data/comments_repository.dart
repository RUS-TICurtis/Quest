import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class CommentsRepository {
  Future<CommentPageResult> fetchCommentsPage({
    required CommentTarget target,
    required CommentSortMode sort,
    CommentCursor? cursor,
    int limit = 20,
    bool includeHidden = false,
  });

  Future<RepliesPageResult> fetchRepliesPage({
    required String parentId,
    CommentCursor? cursor,
    int limit = 15,
    bool includeHidden = false,
  });

  Future<String> postComment({
    required CommentTarget target,
    required String body,
    String? parentId,
    String? replyToUserId,
    String? authorDisplayName,
  });

  Future<void> deleteComment(String commentId);

  Future<void> setCommentLiked({
    required String commentId,
    required bool liked,
  });

  Future<bool> togglePin(String commentId);

  Future<void> setHidden({
    required String commentId,
    required bool hidden,
  });

  Future<String?> resolveUserIdByUsername(String username);
}

class SupabaseCommentsRepository implements CommentsRepository {
  final SupabaseClient _client;

  SupabaseCommentsRepository(this._client);

  @override
  Future<CommentPageResult> fetchCommentsPage({
    required CommentTarget target,
    required CommentSortMode sort,
    CommentCursor? cursor,
    int limit = 20,
    bool includeHidden = false,
  }) async {
    final res = await _client.rpc(
      'get_comments_page',
      params: {
        'p_target_type': target.type.dbValue,
        'p_target_id': target.id,
        'p_sort': sort.rpcValue,
        'p_limit': limit,
        'p_cursor_is_pinned': cursor?.isPinned,
        'p_cursor_like_count': cursor?.likeCount,
        'p_cursor_created_at': cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': cursor?.id,
        'p_include_hidden': includeHidden,
      },
    );

    if (res is Map<String, dynamic>) {
      return CommentPageResult.fromJson(res);
    }
    if (res is Map) {
      return CommentPageResult.fromJson(Map<String, dynamic>.from(res));
    }
    return const CommentPageResult(totalCommentCount: 0, comments: []);
  }

  @override
  Future<RepliesPageResult> fetchRepliesPage({
    required String parentId,
    CommentCursor? cursor,
    int limit = 15,
    bool includeHidden = false,
  }) async {
    final res = await _client.rpc(
      'get_comment_replies',
      params: {
        'p_parent_id': parentId,
        'p_limit': limit,
        'p_cursor_created_at': cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': cursor?.id,
        'p_include_hidden': includeHidden,
      },
    );

    if (res is Map<String, dynamic>) {
      return RepliesPageResult.fromJson(res);
    }
    if (res is Map) {
      return RepliesPageResult.fromJson(Map<String, dynamic>.from(res));
    }
    return const RepliesPageResult(replies: []);
  }

  @override
  Future<String> postComment({
    required CommentTarget target,
    required String body,
    String? parentId,
    String? replyToUserId,
    String? authorDisplayName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw StateError('Sign in to post a comment');
    }

    final payload = <String, dynamic>{
      'target_type': target.type.dbValue,
      if (target.type == CommentTargetType.video) 'video_id': target.id,
      if (target.type == CommentTargetType.communityPost)
        'community_post_id': target.id,
      'author_id': userId,
      'body': body,
      if (parentId != null && parentId.isNotEmpty) 'parent_id': parentId,
      if (replyToUserId != null && replyToUserId.isNotEmpty)
        'reply_to_user_id': replyToUserId,
    };

    final row = await _client
        .from('comments')
        .insert(payload)
        .select('id')
        .single();

    final commentId = row['id'].toString();

    // Best-effort push notification to target creator or replied-to user
    _dispatchCommentNotification(
      target: target,
      commentId: commentId,
      authorId: userId,
      authorDisplayName: authorDisplayName ?? 'Someone',
      body: body,
      replyToUserId: replyToUserId,
    );

    return commentId;
  }

  void _dispatchCommentNotification({
    required CommentTarget target,
    required String commentId,
    required String authorId,
    required String authorDisplayName,
    required String body,
    String? replyToUserId,
  }) {
    final isReply = replyToUserId != null && replyToUserId.isNotEmpty;
    final recipientId = isReply ? replyToUserId : target.creatorId;
    if (recipientId.isEmpty || recipientId == authorId) return;

    final snippet = body.length > 90 ? '${body.substring(0, 90)}…' : body;
    final title = isReply
        ? '$authorDisplayName replied to your comment'
        : target.type == CommentTargetType.video
            ? '$authorDisplayName commented on your experience'
            : '$authorDisplayName commented on your post';

    unawaited(
      _client.functions
          .invoke(
            'dispatch-push-notification',
            body: {
              'type': 'MESSAGE_ANNOUNCEMENT',
              'user_ids': [recipientId],
              'title': title,
              'body': snippet,
              'data': {
                'target_type': target.type.dbValue,
                'target_id': target.id,
                'comment_id': commentId,
              },
            },
          )
          .then((_) {})
          .catchError((e) {
        debugPrint('[CommentsRepository] push dispatch notice: $e');
      }),
    );
  }

  @override
  Future<void> deleteComment(String commentId) async {
    await _client.from('comments').delete().eq('id', commentId);
  }

  @override
  Future<void> setCommentLiked({
    required String commentId,
    required bool liked,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw StateError('Sign in to like comments');
    }

    if (liked) {
      await _client.from('comment_likes').upsert({
        'comment_id': commentId,
        'user_id': userId,
      });
    } else {
      await _client
          .from('comment_likes')
          .delete()
          .eq('comment_id', commentId)
          .eq('user_id', userId);
    }
  }

  @override
  Future<bool> togglePin(String commentId) async {
    final res = await _client.rpc(
      'toggle_comment_pin',
      params: {'p_comment_id': commentId},
    );
    if (res is Map) {
      return res['is_pinned'] as bool? ?? false;
    }
    return false;
  }

  @override
  Future<void> setHidden({
    required String commentId,
    required bool hidden,
  }) async {
    await _client.rpc(
      'set_comment_hidden',
      params: {'p_comment_id': commentId, 'p_hidden': hidden},
    );
  }

  @override
  Future<String?> resolveUserIdByUsername(String username) async {
    final clean = username.replaceFirst(RegExp(r'^@+'), '').trim();
    if (clean.isEmpty) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('id')
          .ilike('username', clean)
          .maybeSingle();
      return row?['id']?.toString();
    } catch (_) {
      return null;
    }
  }
}

final commentsRepositoryProvider = Provider<CommentsRepository>((ref) {
  return SupabaseCommentsRepository(Supabase.instance.client);
});
