import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';

void main() {
  group('CommentTarget', () {
    test('equality ignores initialCount and respects type/id/creator/locked', () {
      const a = CommentTarget.video(id: 'v1', creatorId: 'c1', initialCount: 1);
      const b = CommentTarget.video(id: 'v1', creatorId: 'c1', initialCount: 9);
      const c = CommentTarget.communityPost(
        id: 'v1',
        creatorId: 'c1',
        isLocked: true,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.type.dbValue, 'video');
      expect(c.type.dbValue, 'community_post');
    });
  });

  group('CommentPageResult.fromJson', () {
    test('parses nested preview_replies, cursor, and moderation flags', () {
      final result = CommentPageResult.fromJson({
        'total_comment_count': 42,
        'hidden_comment_count': 2,
        'can_view_hidden': true,
        'next_cursor': {
          'is_pinned': false,
          'like_count': 12,
          'created_at': '2026-12-17T10:00:00Z',
          'id': 'c-last',
        },
        'comments': [
          {
            'id': 'c1',
            'parent_id': null,
            'body': 'Amazing clip!',
            'status': 'published',
            'created_at': '2026-12-17T12:00:00Z',
            'author_id': 'u1',
            'author_name': 'Alice',
            'author_username': 'alice',
            'is_author_creator': true,
            'is_pinned': true,
            'is_creator_liked': false,
            'like_count': 15,
            'reply_count': 1,
            'has_liked': true,
            'can_delete': true,
            'can_pin': true,
            'can_hide': true,
            'preview_replies': [
              {
                'id': 'r1',
                'parent_id': 'c1',
                'body': 'Totally agree!',
                'status': 'published',
                'created_at': '2026-12-17T12:05:00Z',
                'author_id': 'u2',
                'author_name': 'Bob',
                'author_username': 'bob',
                'reply_to_user_id': 'u1',
                'reply_to_username': 'alice',
                'is_creator_liked': true,
                'like_count': 3,
              },
            ],
          },
        ],
      });

      expect(result.totalCommentCount, 42);
      expect(result.hiddenCommentCount, 2);
      expect(result.canViewHidden, isTrue);
      expect(result.nextCursor?.id, 'c-last');
      expect(result.nextCursor?.likeCount, 12);
      expect(result.comments, hasLength(1));

      final parent = result.comments.first;
      expect(parent.displayHandle, '@alice');
      expect(parent.isPinned, isTrue);
      expect(parent.isAuthorCreator, isTrue);
      expect(parent.previewReplies, hasLength(1));

      final reply = parent.previewReplies.first;
      expect(reply.isReply, isTrue);
      expect(reply.replyToUsername, 'alice');
      expect(reply.isCreatorLiked, isTrue);
    });
  });
}
