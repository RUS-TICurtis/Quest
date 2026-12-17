import 'package:flutter/foundation.dart';

enum CommentTargetType {
  video('video'),
  communityPost('community_post');

  final String dbValue;
  const CommentTargetType(this.dbValue);
}

enum CommentSortMode {
  top('top', 'Top'),
  newest('newest', 'Newest');

  final String rpcValue;
  final String label;
  const CommentSortMode(this.rpcValue, this.label);
}

@immutable
class CommentTarget {
  final CommentTargetType type;
  final String id;
  final String creatorId;
  final int initialCount;
  final bool isLocked;

  const CommentTarget({
    required this.type,
    required this.id,
    required this.creatorId,
    this.initialCount = 0,
    this.isLocked = false,
  });

  const CommentTarget.video({
    required String id,
    required String creatorId,
    int initialCount = 0,
  }) : this(
          type: CommentTargetType.video,
          id: id,
          creatorId: creatorId,
          initialCount: initialCount,
          isLocked: false,
        );

  const CommentTarget.communityPost({
    required String id,
    required String creatorId,
    int initialCount = 0,
    bool isLocked = false,
  }) : this(
          type: CommentTargetType.communityPost,
          id: id,
          creatorId: creatorId,
          initialCount: initialCount,
          isLocked: isLocked,
        );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CommentTarget &&
        other.type == type &&
        other.id == id &&
        other.creatorId == creatorId &&
        other.isLocked == isLocked;
  }

  @override
  int get hashCode => Object.hash(type, id, creatorId, isLocked);
}

@immutable
class CommentCursor {
  final bool? isPinned;
  final int? likeCount;
  final DateTime createdAt;
  final String id;

  const CommentCursor({
    this.isPinned,
    this.likeCount,
    required this.createdAt,
    required this.id,
  });

  factory CommentCursor.fromJson(Map<String, dynamic> json) {
    return CommentCursor(
      isPinned: json['is_pinned'] as bool?,
      likeCount: (json['like_count'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      id: json['id']?.toString() ?? '',
    );
  }
}

@immutable
class CommentItem {
  final String id;
  final String? parentId;
  final String body;
  final String status;
  final DateTime createdAt;
  final String authorId;
  final String authorName;
  final String? authorUsername;
  final String? authorAvatarUrl;
  final bool isAuthorCreator;
  final String? replyToUserId;
  final String? replyToUsername;
  final bool isPinned;
  final bool isCreatorLiked;
  final int likeCount;
  final int replyCount;
  final bool hasLiked;
  final bool canDelete;
  final bool canPin;
  final bool canHide;
  final List<CommentItem> previewReplies;

  const CommentItem({
    required this.id,
    this.parentId,
    required this.body,
    this.status = 'published',
    required this.createdAt,
    required this.authorId,
    required this.authorName,
    this.authorUsername,
    this.authorAvatarUrl,
    this.isAuthorCreator = false,
    this.replyToUserId,
    this.replyToUsername,
    this.isPinned = false,
    this.isCreatorLiked = false,
    this.likeCount = 0,
    this.replyCount = 0,
    this.hasLiked = false,
    this.canDelete = false,
    this.canPin = false,
    this.canHide = false,
    this.previewReplies = const [],
  });

  bool get isHidden => status == 'hidden';
  bool get isReply => parentId != null && parentId!.isNotEmpty;

  String get displayHandle =>
      authorUsername != null && authorUsername!.trim().isNotEmpty
          ? '@${authorUsername!.trim()}'
          : '@${authorName.toLowerCase().replaceAll(' ', '_')}';

  factory CommentItem.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['preview_replies'];
    final replies = rawReplies is List
        ? rawReplies
            .whereType<Map<String, dynamic>>()
            .map(CommentItem.fromJson)
            .toList()
        : const <CommentItem>[];

    return CommentItem(
      id: json['id']?.toString() ?? '',
      parentId: json['parent_id']?.toString(),
      body: json['body']?.toString() ?? '',
      status: json['status']?.toString() ?? 'published',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      authorId: json['author_id']?.toString() ?? '',
      authorName: json['author_name']?.toString() ?? 'Explorer',
      authorUsername: json['author_username']?.toString(),
      authorAvatarUrl: json['author_avatar_url']?.toString(),
      isAuthorCreator: json['is_author_creator'] as bool? ?? false,
      replyToUserId: json['reply_to_user_id']?.toString(),
      replyToUsername: json['reply_to_username']?.toString(),
      isPinned: json['is_pinned'] as bool? ?? false,
      isCreatorLiked: json['is_creator_liked'] as bool? ?? false,
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      replyCount: (json['reply_count'] as num?)?.toInt() ?? 0,
      hasLiked: json['has_liked'] as bool? ?? false,
      canDelete: json['can_delete'] as bool? ?? false,
      canPin: json['can_pin'] as bool? ?? false,
      canHide: json['can_hide'] as bool? ?? false,
      previewReplies: replies,
    );
  }

  CommentItem copyWith({
    String? id,
    String? status,
    bool? isPinned,
    bool? isCreatorLiked,
    int? likeCount,
    int? replyCount,
    bool? hasLiked,
    List<CommentItem>? previewReplies,
  }) {
    return CommentItem(
      id: id ?? this.id,
      parentId: parentId,
      body: body,
      status: status ?? this.status,
      createdAt: createdAt,
      authorId: authorId,
      authorName: authorName,
      authorUsername: authorUsername,
      authorAvatarUrl: authorAvatarUrl,
      isAuthorCreator: isAuthorCreator,
      replyToUserId: replyToUserId,
      replyToUsername: replyToUsername,
      isPinned: isPinned ?? this.isPinned,
      isCreatorLiked: isCreatorLiked ?? this.isCreatorLiked,
      likeCount: likeCount ?? this.likeCount,
      replyCount: replyCount ?? this.replyCount,
      hasLiked: hasLiked ?? this.hasLiked,
      canDelete: canDelete,
      canPin: canPin,
      canHide: canHide,
      previewReplies: previewReplies ?? this.previewReplies,
    );
  }
}

@immutable
class CommentPageResult {
  final int totalCommentCount;
  final int hiddenCommentCount;
  final bool canViewHidden;
  final CommentCursor? nextCursor;
  final List<CommentItem> comments;

  const CommentPageResult({
    required this.totalCommentCount,
    this.hiddenCommentCount = 0,
    this.canViewHidden = false,
    this.nextCursor,
    required this.comments,
  });

  factory CommentPageResult.fromJson(Map<String, dynamic> json) {
    final rawComments = json['comments'];
    final items = rawComments is List
        ? rawComments
            .whereType<Map<String, dynamic>>()
            .map(CommentItem.fromJson)
            .toList()
        : const <CommentItem>[];
    final rawCursor = json['next_cursor'];
    return CommentPageResult(
      totalCommentCount: (json['total_comment_count'] as num?)?.toInt() ?? 0,
      hiddenCommentCount: (json['hidden_comment_count'] as num?)?.toInt() ?? 0,
      canViewHidden: json['can_view_hidden'] as bool? ?? false,
      nextCursor: rawCursor is Map<String, dynamic>
          ? CommentCursor.fromJson(rawCursor)
          : null,
      comments: items,
    );
  }
}

@immutable
class RepliesPageResult {
  final List<CommentItem> replies;
  final CommentCursor? nextCursor;

  const RepliesPageResult({
    required this.replies,
    this.nextCursor,
  });

  factory RepliesPageResult.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['replies'];
    final items = rawReplies is List
        ? rawReplies
            .whereType<Map<String, dynamic>>()
            .map(CommentItem.fromJson)
            .toList()
        : const <CommentItem>[];
    final rawCursor = json['next_cursor'];
    return RepliesPageResult(
      replies: items,
      nextCursor: rawCursor is Map<String, dynamic>
          ? CommentCursor.fromJson(rawCursor)
          : null,
    );
  }
}
