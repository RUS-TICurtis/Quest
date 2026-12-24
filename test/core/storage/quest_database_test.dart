import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:quest/core/storage/models/cached_story.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';

void main() {
  late QuestDatabase db;
  late LocalDatabaseService service;

  setUp(() async {
    db = QuestDatabase(NativeDatabase.memory());
    service = LocalDatabaseService(database: db);
    await service.init();
  });

  tearDown(() async {
    await service.dispose();
  });

  test('stores chat rooms & messages and supports SQLite FTS5 keyword search', () async {
    await service.putChatRoom(
      LocalChatRoom(
        roomId: 'room_accra',
        name: 'Accra Runners',
        lastMessageText: 'See you at Labadi Beach!',
        lastMessageTime: '2026-12-17T08:00:00Z',
        unreadCount: 1,
        isAiCoach: false,
      ),
    );

    await service.putChatMessage(
      LocalChatMessage(
        messageId: 'm1',
        roomId: 'room_accra',
        text: 'Meetup at Labadi Beach sunrise run tomorrow',
        senderId: 'user_1',
        createdAt: '2026-12-17T08:00:00Z',
        type: 'text',
        isPending: false,
      ),
    );
    await service.putChatMessage(
      LocalChatMessage(
        messageId: 'm2',
        roomId: 'room_accra',
        text: 'Bringing water bottles and trail shoes',
        senderId: 'user_2',
        createdAt: '2026-12-17T08:05:00Z',
        type: 'text',
        isPending: false,
      ),
    );

    expect(service.getChatRoom('room_accra')?.name, 'Accra Runners');
    expect(service.getMessagesForRoom('room_accra').length, 2);

    final hits = await service.searchMessagesFts('Labadi', roomId: 'room_accra');
    expect(hits.length, 1);
    expect(hits.first.messageId, 'm1');

    final page = await service.getMessagesPage('room_accra', limit: 1, offset: 0);
    expect(page.length, 1);
    expect(page.first.messageId, 'm2');

    // A fresh facade must still expose the complete synchronous chat cache
    // immediately after init, even when the rows were persisted previously.
    final rehydratedService = LocalDatabaseService(database: db);
    await rehydratedService.init();
    expect(
      rehydratedService.allChatMessages.map((message) => message.messageId),
      containsAll(['m1', 'm2']),
    );
    expect(rehydratedService.getMessagesForRoom('room_accra').length, 2);
  });

  test('enforces 100-entry cap on FeedVideos and prunes expired Stories', () async {
    final now = DateTime.now();
    final batch = List.generate(
      105,
      (i) => CachedFeedVideo(
        videoId: 'vid_$i',
        videoUrl: 'https://stream.mux.com/pb_$i.m3u8',
        muxPlaybackId: 'pb_$i',
        cachedAt: now.add(Duration(seconds: i)),
      ),
    );
    await service.cacheFeedVideos(batch);
    expect(service.getCachedFeedVideos(limit: 200).length, 100);

    await service.markVideoSeen('vid_104');
    expect(service.getSeenVideoIds(), contains('vid_104'));

    await service.cacheStories([
      CachedStory(
        storyId: 'expired_story',
        authorName: 'Old',
        createdAt: now.subtract(const Duration(hours: 30)),
        expiresAt: now.subtract(const Duration(hours: 6)),
        cachedAt: now,
      ),
      CachedStory(
        storyId: 'fresh_story',
        authorName: 'Fresh',
        createdAt: now,
        expiresAt: now.add(const Duration(hours: 24)),
        cachedAt: now,
      ),
    ]);

    final valid = service.getValidStories();
    expect(valid.length, 1);
    expect(valid.first.storyId, 'fresh_story');
  });
}
