import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

void main() {
  group('ChatState.getThreadById', () {
    test('returns null when thread ID is not found instead of threads.first', () {
      final state = ChatState(
        threads: [
          ChatThread(
            id: 'room_1',
            title: 'Alice',
            subtitle: 'Hi',
            time: '10:00 AM',
            unread: 0,
            messages: const [],
          ),
        ],
      );

      expect(state.getThreadById('room_1')?.title, 'Alice');
      expect(state.getThreadById('non_existent_room'), isNull);
    });
  });

  group('FeedVideoPool lifecycle', () {
    test('disposes cleanly with ProviderContainer without throwing', () {
      final container = ProviderContainer();
      final pool = container.read(feedVideoPoolProvider.notifier);

      expect(pool.getController(0), isNull);
      expect(pool.isInitialized(0), isFalse);
      expect(pool.isError(0), isFalse);

      // Empty URL list should not allocate controllers
      pool.setVideos(['']);
      expect(pool.getController(0), isNull);

      container.dispose();
    });
  });

  group('StoryItem model', () {
    test('preserves authorId and keeps caption separate from media content', () {
      final story = StoryItem(
        id: 'story_1',
        authorId: 'user_abc',
        authorName: 'Explorer',
        title: 'Daily Win',
        caption: 'Shipped the fix!',
        isMe: true,
      );

      expect(story.authorId, 'user_abc');
      expect(story.caption, 'Shipped the fix!');
      expect(story.content, isNull);
      expect(story.videoUrl, isNull);
    });

    test('fromJson extracts authorId from user_id', () {
      final story = StoryItem.fromJson({
        'id': 's_123',
        'user_id': 'u_42',
        'author_name': 'Sam',
        'caption': 'Hello world',
      });

      expect(story.id, 's_123');
      expect(story.authorId, 'u_42');
      expect(story.authorName, 'Sam');
      expect(story.caption, 'Hello world');
    });
  });

  group('Storage models', () {
    test('LocalChatRoom defaults roomType to dm', () {
      final room = LocalChatRoom(
        roomId: 'r_1',
        name: 'General',
        lastMessageText: 'Hi',
        lastMessageTime: '10:00 AM',
        unreadCount: 0,
        isAiCoach: false,
      );
      expect(room.roomType, 'dm');
    });

    test('CachedFeedVideo stores muxPlaybackId from json', () {
      final cached = CachedFeedVideo.fromJson({
        'id': 'v_1',
        'video_url': 'https://example.com/v.mp4',
        'mux_playback_id': 'pb_123',
      });
      expect(cached.muxPlaybackId, 'pb_123');
    });
  });
}
