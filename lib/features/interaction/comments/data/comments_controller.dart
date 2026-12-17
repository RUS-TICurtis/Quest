import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/data/comments_repository.dart';

@immutable
class CommentsState {
  final List<CommentItem> comments;
  final Map<String, List<CommentItem>> expandedRepliesByParent;
  final Map<String, CommentCursor?> replyCursors;
  final Set<String> loadingRepliesFor;
  final CommentSortMode sortMode;
  final int totalCount;
  final int hiddenCount;
  final bool canViewHidden;
  final bool showHidden;
  final CommentCursor? nextCursor;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isPosting;
  final bool hasLoadError;
  final String? inlineError;
  final CommentItem? replyTarget;

  const CommentsState({
    this.comments = const [],
    this.expandedRepliesByParent = const {},
    this.replyCursors = const {},
    this.loadingRepliesFor = const {},
    this.sortMode = CommentSortMode.top,
    this.totalCount = 0,
    this.hiddenCount = 0,
    this.canViewHidden = false,
    this.showHidden = false,
    this.nextCursor,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.isPosting = false,
    this.hasLoadError = false,
    this.inlineError,
    this.replyTarget,
  });

  static const _sentinel = Object();

  CommentsState copyWith({
    List<CommentItem>? comments,
    Map<String, List<CommentItem>>? expandedRepliesByParent,
    Map<String, CommentCursor?>? replyCursors,
    Set<String>? loadingRepliesFor,
    CommentSortMode? sortMode,
    int? totalCount,
    int? hiddenCount,
    bool? canViewHidden,
    bool? showHidden,
    Object? nextCursor = _sentinel,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isPosting,
    bool? hasLoadError,
    Object? inlineError = _sentinel,
    Object? replyTarget = _sentinel,
  }) {
    return CommentsState(
      comments: comments ?? this.comments,
      expandedRepliesByParent:
          expandedRepliesByParent ?? this.expandedRepliesByParent,
      replyCursors: replyCursors ?? this.replyCursors,
      loadingRepliesFor: loadingRepliesFor ?? this.loadingRepliesFor,
      sortMode: sortMode ?? this.sortMode,
      totalCount: totalCount ?? this.totalCount,
      hiddenCount: hiddenCount ?? this.hiddenCount,
      canViewHidden: canViewHidden ?? this.canViewHidden,
      showHidden: showHidden ?? this.showHidden,
      nextCursor: nextCursor == _sentinel
          ? this.nextCursor
          : nextCursor as CommentCursor?,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isPosting: isPosting ?? this.isPosting,
      hasLoadError: hasLoadError ?? this.hasLoadError,
      inlineError: inlineError == _sentinel
          ? this.inlineError
          : inlineError as String?,
      replyTarget: replyTarget == _sentinel
          ? this.replyTarget
          : replyTarget as CommentItem?,
    );
  }
}

class CommentsController extends Notifier<CommentsState> {
  final CommentTarget target;
  bool _hasStartedInitialLoad = false;

  CommentsController(this.target);

  CommentsRepository get _repo => ref.read(commentsRepositoryProvider);

  @override
  CommentsState build() {
    _hasStartedInitialLoad = false;
    Future.microtask(() {
      if (!_hasStartedInitialLoad) {
        loadInitial();
      }
    });
    return CommentsState(totalCount: target.initialCount, isLoading: true);
  }

  Future<void> loadInitial() async {
    _hasStartedInitialLoad = true;
    state = state.copyWith(
      isLoading: true,
      hasLoadError: false,
      inlineError: null,
    );
    try {
      final page = await _repo.fetchCommentsPage(
        target: target,
        sort: state.sortMode,
        includeHidden: state.showHidden,
      );
      state = state.copyWith(
        comments: page.comments,
        expandedRepliesByParent: const {},
        replyCursors: const {},
        totalCount: page.totalCommentCount,
        hiddenCount: page.hiddenCommentCount,
        canViewHidden: page.canViewHidden,
        nextCursor: page.nextCursor,
        isLoading: false,
        hasLoadError: false,
      );
    } catch (e) {
      debugPrint('[CommentsController] loadInitial error: $e');
      state = state.copyWith(isLoading: false, hasLoadError: true);
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || state.nextCursor == null) {
      return;
    }
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _repo.fetchCommentsPage(
        target: target,
        sort: state.sortMode,
        cursor: state.nextCursor,
        includeHidden: state.showHidden,
      );
      final existingIds = state.comments.map((c) => c.id).toSet();
      final merged = [
        ...state.comments,
        ...page.comments.where((c) => !existingIds.contains(c.id)),
      ];
      state = state.copyWith(
        comments: merged,
        totalCount: page.totalCommentCount,
        hiddenCount: page.hiddenCommentCount,
        nextCursor: page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<void> setSortMode(CommentSortMode mode) async {
    if (state.sortMode == mode) return;
    state = state.copyWith(sortMode: mode, nextCursor: null);
    await loadInitial();
  }

  Future<void> toggleShowHidden() async {
    if (!state.canViewHidden) return;
    state = state.copyWith(showHidden: !state.showHidden, nextCursor: null);
    await loadInitial();
  }

  void setReplyTarget(CommentItem? item) {
    state = state.copyWith(replyTarget: item, inlineError: null);
  }

  Future<void> loadMoreReplies(String parentId) async {
    if (state.loadingRepliesFor.contains(parentId)) return;
    final nextLoading = {...state.loadingRepliesFor, parentId};
    state = state.copyWith(loadingRepliesFor: nextLoading);

    try {
      final existing = state.expandedRepliesByParent[parentId] ?? const [];
      final cursor = state.replyCursors[parentId];
      final page = await _repo.fetchRepliesPage(
        parentId: parentId,
        cursor: cursor,
        includeHidden: state.showHidden,
      );
      final seen = existing.map((r) => r.id).toSet();
      final merged = [
        ...existing,
        ...page.replies.where((r) => !seen.contains(r.id)),
      ];
      state = state.copyWith(
        expandedRepliesByParent: {
          ...state.expandedRepliesByParent,
          parentId: merged,
        },
        replyCursors: {
          ...state.replyCursors,
          parentId: page.nextCursor,
        },
        loadingRepliesFor: {...state.loadingRepliesFor}..remove(parentId),
      );
    } catch (_) {
      state = state.copyWith(
        loadingRepliesFor: {...state.loadingRepliesFor}..remove(parentId),
        inlineError: 'Could not load replies. Please try again.',
      );
    }
  }

  void collapseReplies(String parentId) {
    final nextExpanded = Map<String, List<CommentItem>>.from(
      state.expandedRepliesByParent,
    )..remove(parentId);
    final nextCursors = Map<String, CommentCursor?>.from(state.replyCursors)
      ..remove(parentId);
    state = state.copyWith(
      expandedRepliesByParent: nextExpanded,
      replyCursors: nextCursors,
    );
  }

  /// Posts a top-level comment or 2nd-tier reply optimistically.
  /// Returns `true` on success, `false` on error (rolling back cleanly).
  Future<bool> postComment({
    required String rawText,
    required String currentUserId,
    required String currentUserName,
    String? currentUsername,
    String? currentAvatarUrl,
    ValueChanged<int>? onCountDelta,
  }) async {
    final body = rawText.trim();
    if (body.isEmpty || state.isPosting || target.isLocked) return false;

    final replyTarget = state.replyTarget;
    final parentId = replyTarget == null
        ? null
        : (replyTarget.parentId != null && replyTarget.parentId!.isNotEmpty
            ? replyTarget.parentId
            : replyTarget.id);
    final replyToUserId = replyTarget?.authorId;
    final replyToUsername = replyTarget?.authorUsername;
    final isViewerCreator = currentUserId == target.creatorId;
    final localId = 'local_${DateTime.now().microsecondsSinceEpoch}';

    final optimistic = CommentItem(
      id: localId,
      parentId: parentId,
      body: body,
      createdAt: DateTime.now().toUtc(),
      authorId: currentUserId,
      authorName: currentUserName,
      authorUsername: currentUsername,
      authorAvatarUrl: currentAvatarUrl,
      isAuthorCreator: isViewerCreator,
      replyToUserId: replyToUserId,
      replyToUsername: replyToUsername,
      canDelete: true,
      canPin: parentId == null && isViewerCreator,
      canHide: isViewerCreator,
    );

    final prevState = state;
    if (parentId == null) {
      // Keep pinned comment at index 0 if present
      final list = List<CommentItem>.from(state.comments);
      final insertIdx =
          list.isNotEmpty && list.first.isPinned ? 1 : 0;
      list.insert(insertIdx, optimistic);
      state = state.copyWith(
        comments: list,
        totalCount: state.totalCount + 1,
        isPosting: true,
        replyTarget: null,
        inlineError: null,
      );
    } else {
      final updatedComments = state.comments.map((c) {
        if (c.id != parentId) return c;
        return c.copyWith(
          replyCount: c.replyCount + 1,
          previewReplies: [...c.previewReplies, optimistic],
        );
      }).toList();
      final nextExpanded = Map<String, List<CommentItem>>.from(
        state.expandedRepliesByParent,
      );
      if (nextExpanded.containsKey(parentId)) {
        nextExpanded[parentId] = [...nextExpanded[parentId]!, optimistic];
      }
      state = state.copyWith(
        comments: updatedComments,
        expandedRepliesByParent: nextExpanded,
        totalCount: state.totalCount + 1,
        isPosting: true,
        replyTarget: null,
        inlineError: null,
      );
    }
    onCountDelta?.call(1);

    try {
      final serverId = await _repo.postComment(
        target: target,
        body: body,
        parentId: parentId,
        replyToUserId: replyToUserId,
        authorDisplayName: currentUsername != null && currentUsername.isNotEmpty
            ? '@$currentUsername'
            : currentUserName,
      );
      _replaceCommentId(localId, serverId);
      state = state.copyWith(isPosting: false);
      return true;
    } catch (e) {
      debugPrint('[CommentsController] postComment error: $e');
      onCountDelta?.call(-1);
      state = prevState.copyWith(
        isPosting: false,
        inlineError: 'Could not post comment. Check your connection.',
      );
      return false;
    }
  }

  void _replaceCommentId(String localId, String serverId) {
    final updatedComments = state.comments.map((c) {
      if (c.id == localId) return c.copyWith(id: serverId);
      if (c.previewReplies.any((r) => r.id == localId)) {
        return c.copyWith(
          previewReplies: c.previewReplies
              .map((r) => r.id == localId ? r.copyWith(id: serverId) : r)
              .toList(),
        );
      }
      return c;
    }).toList();

    final updatedExpanded = state.expandedRepliesByParent.map(
      (k, v) => MapEntry(
        k,
        v.map((r) => r.id == localId ? r.copyWith(id: serverId) : r).toList(),
      ),
    );

    state = state.copyWith(
      comments: updatedComments,
      expandedRepliesByParent: updatedExpanded,
    );
  }

  Future<void> toggleLike(
    CommentItem comment, {
    required String? currentUserId,
  }) async {
    if (currentUserId == null || currentUserId.isEmpty) {
      state = state.copyWith(inlineError: 'Sign in to like comments.');
      return;
    }
    final nextLiked = !comment.hasLiked;
    final isViewerCreator = currentUserId == target.creatorId;
    final prevState = state;

    CommentItem apply(CommentItem c) {
      if (c.id != comment.id) return c;
      final nextCount =
          nextLiked ? c.likeCount + 1 : (c.likeCount > 0 ? c.likeCount - 1 : 0);
      return c.copyWith(
        hasLiked: nextLiked,
        likeCount: nextCount,
        isCreatorLiked: isViewerCreator ? nextLiked : c.isCreatorLiked,
      );
    }

    _mapAllComments(apply);

    try {
      await _repo.setCommentLiked(commentId: comment.id, liked: nextLiked);
    } catch (_) {
      state = prevState.copyWith(
        inlineError: 'Could not update like. Please try again.',
      );
    }
  }

  Future<void> togglePin(CommentItem comment) async {
    if (comment.isReply || !comment.canPin) return;
    final nextPinned = !comment.isPinned;
    final prevState = state;

    final updated = state.comments.map((c) {
      if (c.id == comment.id) return c.copyWith(isPinned: nextPinned);
      if (nextPinned && c.isPinned) return c.copyWith(isPinned: false);
      return c;
    }).toList();

    if (nextPinned) {
      final pinnedIdx = updated.indexWhere((c) => c.id == comment.id);
      if (pinnedIdx > 0) {
        final item = updated.removeAt(pinnedIdx);
        updated.insert(0, item);
      }
    }

    state = state.copyWith(comments: updated, inlineError: null);

    try {
      await _repo.togglePin(comment.id);
    } catch (_) {
      state = prevState.copyWith(
        inlineError: 'Could not update pinned comment.',
      );
    }
  }

  Future<bool> setHidden(
    CommentItem comment, {
    required bool hidden,
    ValueChanged<int>? onCountDelta,
  }) async {
    final prevState = state;
    final countDelta = hidden ? -1 : 1;

    if (hidden && !state.showHidden) {
      _removeCommentLocally(comment, decrementParentBy: 1);
    } else {
      _mapAllComments((c) {
        if (c.id != comment.id) return c;
        return c.copyWith(
          status: hidden ? 'hidden' : 'published',
          isPinned: hidden ? false : c.isPinned,
        );
      });
    }

    state = state.copyWith(
      totalCount: (state.totalCount + countDelta).clamp(0, 1 << 30),
      hiddenCount: (state.hiddenCount - countDelta).clamp(0, 1 << 30),
      inlineError: null,
    );
    onCountDelta?.call(countDelta);

    try {
      await _repo.setHidden(commentId: comment.id, hidden: hidden);
      return true;
    } catch (_) {
      onCountDelta?.call(-countDelta);
      state = prevState.copyWith(
        inlineError: 'Could not update comment visibility.',
      );
      return false;
    }
  }

  Future<bool> deleteComment(
    CommentItem comment, {
    ValueChanged<int>? onCountDelta,
  }) async {
    final prevState = state;
    final removedCount = comment.isHidden
        ? 0
        : (comment.isReply ? 1 : 1 + comment.replyCount);

    _removeCommentLocally(comment, decrementParentBy: comment.isHidden ? 0 : 1);
    state = state.copyWith(
      totalCount: (state.totalCount - removedCount).clamp(0, 1 << 30),
      hiddenCount: comment.isHidden
          ? (state.hiddenCount - 1).clamp(0, 1 << 30)
          : state.hiddenCount,
      inlineError: null,
    );
    if (removedCount > 0) {
      onCountDelta?.call(-removedCount);
    }

    if (comment.id.startsWith('local_')) return true;

    try {
      await _repo.deleteComment(comment.id);
      return true;
    } catch (_) {
      if (removedCount > 0) {
        onCountDelta?.call(removedCount);
      }
      state = prevState.copyWith(
        inlineError: 'Could not delete comment. Please try again.',
      );
      return false;
    }
  }

  void _mapAllComments(CommentItem Function(CommentItem) mapper) {
    final updatedComments = state.comments.map((c) {
      final mapped = mapper(c);
      if (mapped.previewReplies.isEmpty) return mapped;
      return mapped.copyWith(
        previewReplies: mapped.previewReplies.map(mapper).toList(),
      );
    }).toList();

    final updatedExpanded = state.expandedRepliesByParent.map(
      (k, v) => MapEntry(k, v.map(mapper).toList()),
    );

    state = state.copyWith(
      comments: updatedComments,
      expandedRepliesByParent: updatedExpanded,
    );
  }

  void _removeCommentLocally(
    CommentItem targetComment, {
    required int decrementParentBy,
  }) {
    if (!targetComment.isReply) {
      final nextExpanded = Map<String, List<CommentItem>>.from(
        state.expandedRepliesByParent,
      )..remove(targetComment.id);
      state = state.copyWith(
        comments: state.comments.where((c) => c.id != targetComment.id).toList(),
        expandedRepliesByParent: nextExpanded,
      );
      return;
    }

    final parentId = targetComment.parentId!;
    final updatedComments = state.comments.map((c) {
      if (c.id != parentId) return c;
      return c.copyWith(
        replyCount: (c.replyCount - decrementParentBy).clamp(0, 1 << 30),
        previewReplies:
            c.previewReplies.where((r) => r.id != targetComment.id).toList(),
      );
    }).toList();

    final nextExpanded = Map<String, List<CommentItem>>.from(
      state.expandedRepliesByParent,
    );
    if (nextExpanded.containsKey(parentId)) {
      nextExpanded[parentId] = nextExpanded[parentId]!
          .where((r) => r.id != targetComment.id)
          .toList();
    }

    state = state.copyWith(
      comments: updatedComments,
      expandedRepliesByParent: nextExpanded,
    );
  }
}

final commentsControllerProvider = NotifierProvider.autoDispose
    .family<CommentsController, CommentsState, CommentTarget>(
  CommentsController.new,
);
