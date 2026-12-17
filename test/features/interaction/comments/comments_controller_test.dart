import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/data/comments_controller.dart';
import 'package:quest/features/interaction/comments/data/comments_repository.dart';

class _FakeCommentsRepository implements CommentsRepository {
  CommentPageResult initialPage;
  bool shouldFailPost = false;
  bool shouldFailLike = false;
  String? lastPostedParentId;
  String? lastPostedReplyToUserId;
  int _idCounter = 100;

  _FakeCommentsRepository(this.initialPage);

  @override
  Future<CommentPageResult> fetchCommentsPage({
    required CommentTarget target,
    required CommentSortMode sort,
    CommentCursor? cursor,
    int limit = 20,
    bool includeHidden = false,
  }) async =>
      initialPage;

  @override
  Future<RepliesPageResult> fetchRepliesPage({
    required String parentId,
    CommentCursor? cursor,
    int limit = 15,
    bool includeHidden = false,
  }) async =>
      const RepliesPageResult(replies: []);

  @override
  Future<String> postComment({
    required CommentTarget target,
    required String body,
    String? parentId,
    String? replyToUserId,
    String? authorDisplayName,
  }) async {
    if (shouldFailPost) throw Exception('network error');
    lastPostedParentId = parentId;
    lastPostedReplyToUserId = replyToUserId;
    return 'srv_${_idCounter++}';
  }

  @override
  Future<void> deleteComment(String commentId) async {}

  @override
  Future<void> setCommentLiked({
    required String commentId,
    required bool liked,
  }) async {
    if (shouldFailLike) throw Exception('like error');
  }

  @override
  Future<bool> togglePin(String commentId) async => true;

  @override
  Future<void> setHidden({
    required String commentId,
    required bool hidden,
  }) async {}

  @override
  Future<String?> resolveUserIdByUsername(String username) async => null;
}

void main() {
  const target = CommentTarget.video(
    id: 'vid-1',
    creatorId: 'creator-1',
    initialCount: 2,
  );

  CommentItem makeParent({String id = 'p1', bool isPinned = false}) {
    return CommentItem(
      id: id,
      body: 'Parent comment',
      createdAt: DateTime.utc(2026, 12, 17, 10),
      authorId: 'u1',
      authorName: 'Alice',
      authorUsername: 'alice',
      isPinned: isPinned,
      replyCount: 1,
      canPin: true,
      canHide: true,
      canDelete: true,
      previewReplies: [
        CommentItem(
          id: 'r1',
          parentId: id,
          body: 'First reply',
          createdAt: DateTime.utc(2026, 12, 17, 10, 5),
          authorId: 'u2',
          authorName: 'Bob',
          authorUsername: 'bob',
        ),
      ],
    );
  }

  test('flattens reply-to-reply to 2nd tier and syncs count delta', () async {
    final repo = _FakeCommentsRepository(
      CommentPageResult(totalCommentCount: 2, comments: [makeParent()]),
    );
    final container = ProviderContainer(
      overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
    );
    final sub = container.listen(commentsControllerProvider(target), (_, _) {});
    addTearDown(() {
      sub.close();
      container.dispose();
    });

    final notifier = container.read(commentsControllerProvider(target).notifier);
    await notifier.loadInitial();

    // Reply to a 2nd-tier reply (r1) -> parentId must stay p1, replyToUserId = u2
    final r1 = container
        .read(commentsControllerProvider(target))
        .comments
        .first
        .previewReplies
        .first;
    notifier.setReplyTarget(r1);

    var delta = 0;
    final ok = await notifier.postComment(
      rawText: 'Replying to Bob',
      currentUserId: 'creator-1',
      currentUserName: 'Creator',
      currentUsername: 'creator',
      onCountDelta: (d) => delta += d,
    );

    expect(ok, isTrue);
    expect(repo.lastPostedParentId, 'p1');
    expect(repo.lastPostedReplyToUserId, 'u2');
    expect(delta, 1);

    final state = container.read(commentsControllerProvider(target));
    expect(state.totalCount, 3);
    expect(state.comments.first.replyCount, 2);
    expect(state.comments.first.previewReplies.last.id, 'srv_100');
  });

  test('creator like toggles isCreatorLiked and rolls back on failure', () async {
    final repo = _FakeCommentsRepository(
      CommentPageResult(totalCommentCount: 1, comments: [makeParent()]),
    );
    final container = ProviderContainer(
      overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
    );
    final sub = container.listen(commentsControllerProvider(target), (_, _) {});
    addTearDown(() {
      sub.close();
      container.dispose();
    });

    final notifier = container.read(commentsControllerProvider(target).notifier);
    await notifier.loadInitial();

    final parent = container.read(commentsControllerProvider(target)).comments.first;
    await notifier.toggleLike(parent, currentUserId: 'creator-1');

    var updated = container.read(commentsControllerProvider(target)).comments.first;
    expect(updated.hasLiked, isTrue);
    expect(updated.isCreatorLiked, isTrue);
    expect(updated.likeCount, 1);

    // Trigger failure and verify clean rollback
    repo.shouldFailLike = true;
    await notifier.toggleLike(updated, currentUserId: 'creator-1');
    updated = container.read(commentsControllerProvider(target)).comments.first;
    expect(updated.hasLiked, isTrue);
    expect(updated.likeCount, 1);
    expect(
      container.read(commentsControllerProvider(target)).inlineError,
      isNotNull,
    );
  });

  test('pinning a second comment unpins the first and moves it to index 0', () async {
    final repo = _FakeCommentsRepository(
      CommentPageResult(
        totalCommentCount: 2,
        comments: [
          makeParent(id: 'p1', isPinned: true),
          makeParent(id: 'p2', isPinned: false),
        ],
      ),
    );
    final container = ProviderContainer(
      overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
    );
    final sub = container.listen(commentsControllerProvider(target), (_, _) {});
    addTearDown(() {
      sub.close();
      container.dispose();
    });

    final notifier = container.read(commentsControllerProvider(target).notifier);
    await notifier.loadInitial();

    final p2 = container.read(commentsControllerProvider(target)).comments[1];
    await notifier.togglePin(p2);

    final comments = container.read(commentsControllerProvider(target)).comments;
    expect(comments.first.id, 'p2');
    expect(comments.first.isPinned, isTrue);
    expect(comments[1].id, 'p1');
    expect(comments[1].isPinned, isFalse);
  });

  test('cascade delete decrements totalCount by 1 + replyCount', () async {
    final repo = _FakeCommentsRepository(
      CommentPageResult(totalCommentCount: 2, comments: [makeParent()]),
    );
    final container = ProviderContainer(
      overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
    );
    final sub = container.listen(commentsControllerProvider(target), (_, _) {});
    addTearDown(() {
      sub.close();
      container.dispose();
    });

    final notifier = container.read(commentsControllerProvider(target).notifier);
    await notifier.loadInitial();

    var delta = 0;
    final parent = container.read(commentsControllerProvider(target)).comments.first;
    final ok = await notifier.deleteComment(parent, onCountDelta: (d) => delta += d);

    expect(ok, isTrue);
    expect(delta, -2);
    expect(container.read(commentsControllerProvider(target)).totalCount, 0);
    expect(container.read(commentsControllerProvider(target)).comments, isEmpty);
  });
}
