import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/stories/data/nimble_story_adapter.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';

void main() {
  group('NimbleStoryAdapter', () {
    test('groups StoryItems by author and marks own stories accurately', () {
      final now = DateTime.now();
      final items = [
        StoryItem(
          id: 's1',
          authorId: 'u_me',
          authorName: 'Curtis',
          communityName: 'Quest',
          caption: 'Morning run',
          createdAt: now.subtract(const Duration(minutes: 30)),
          content: 'https://example.com/1.jpg',
          mediaType: StoryMediaType.image,
          isMe: true,
        ),
        StoryItem(
          id: 's2',
          authorId: 'u_ama',
          authorName: 'Ama',
          communityName: 'Quest',
          caption: 'Coffee break',
          createdAt: now.subtract(const Duration(minutes: 10)),
          content: 'https://example.com/2.jpg',
          mediaType: StoryMediaType.image,
          isSeen: false,
        ),
      ];

      final groups = NimbleStoryAdapter.toStoryGroups(
        items,
        ownUserId: 'u_me',
      );
      expect(groups.length, 2);
      final meGroup = groups.firstWhere((g) => g.userId == 'u_me');
      expect(meGroup.isOwn, isTrue);
      expect(meGroup.stories.length, 1);

      final amaGroup = groups.firstWhere((g) => g.userId == 'u_ama');
      expect(amaGroup.isOwn, isFalse);
      expect(amaGroup.hasUnviewed, isTrue);
    });
  });
}
