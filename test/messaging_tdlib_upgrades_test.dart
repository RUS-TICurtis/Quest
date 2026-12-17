import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/domain/text_entity_parser.dart';

void main() {
  group('TextEntityParser', () {
    test('parses bold, italic, strikethrough, code, mention, and URL', () {
      const input =
          'Hey @curtis_dev, check **Quest** _now_ ~~later~~ `dart test` at https://quest.app/docs.';
      final entities = TextEntityParser.parse(input);

      expect(
        entities.any(
          (e) => e.type == TextEntityType.mention && e.value == 'curtis_dev',
        ),
        isTrue,
      );
      expect(
        entities.any(
          (e) => e.type == TextEntityType.bold && e.text == 'Quest',
        ),
        isTrue,
      );
      expect(
        entities.any(
          (e) => e.type == TextEntityType.italic && e.text == 'now',
        ),
        isTrue,
      );
      expect(
        entities.any(
          (e) => e.type == TextEntityType.strikethrough && e.text == 'later',
        ),
        isTrue,
      );
      expect(
        entities.any(
          (e) => e.type == TextEntityType.code && e.text == 'dart test',
        ),
        isTrue,
      );
      expect(
        entities.any(
          (e) =>
              e.type == TextEntityType.url &&
              e.value == 'https://quest.app/docs',
        ),
        isTrue,
      );
      // Trailing period preserved as plain text outside URL
      expect(entities.last, const TextEntity(type: TextEntityType.plain, text: '.'));
    });

    test('does not treat snake_case_identifiers as italic', () {
      const input = 'call get_user_chat_threads now';
      final entities = TextEntityParser.parse(input);
      expect(entities, const [
        TextEntity(type: TextEntityType.plain, text: 'call get_user_chat_threads now'),
      ]);
    });
  });

  group('Drift persistence round-trips', () {
    late LocalDatabaseService service;

    setUp(() async {
      service = LocalDatabaseService(
        database: QuestDatabase(NativeDatabase.memory()),
      );
      await service.init();
    });

    tearDown(() async {
      await service.dispose();
    });

    test('LocalChatRoom persists isArchived, draftText, and currentUserRole', () async {
      await service.putChatRoom(
        LocalChatRoom(
          roomId: 'r_chan',
          name: 'Announcements',
          lastMessageText: 'Launch',
          lastMessageTime: '2026-12-12T10:00:00Z',
          unreadCount: 2,
          isAiCoach: false,
          roomType: 'channel',
          memberCount: 42,
          isArchived: true,
          draftText: 'Draft reply',
          currentUserRole: 'member',
        ),
      );

      // Re-hydrate from SQLite to verify durable persistence
      await service.init();
      final loaded = service.getChatRoom('r_chan')!;
      expect(loaded.roomType, 'channel');
      expect(loaded.memberCount, 42);
      expect(loaded.isArchived, isTrue);
      expect(loaded.draftText, 'Draft reply');
      expect(loaded.currentUserRole, 'member');
    });

    test('LocalChatMessage persists isFailed', () async {
      await service.putChatMessage(
        LocalChatMessage(
          messageId: 'm_1',
          roomId: 'r_1',
          text: 'Hello',
          senderId: 'u_1',
          createdAt: '2026-12-12T10:00:00Z',
          type: 'text',
          isPending: false,
          isFailed: true,
        ),
      );

      await service.init();
      final loaded = service.getChatMessage('m_1')!;
      expect(loaded.isFailed, isTrue);
      expect(loaded.isPending, isFalse);
    });
  });

  group('ChatThread permissions and sorting', () {
    test('canSendMessages enforces broadcast channel roles', () {
      ChatThread makeChannel(String? role) => ChatThread(
            id: 'c1',
            title: 'Updates',
            subtitle: '',
            time: 'Now',
            unread: 0,
            isChannel: true,
            currentUserRole: role,
            messages: const [],
          );

      expect(makeChannel('creator').canSendMessages, isTrue);
      expect(makeChannel('admin').canSendMessages, isTrue);
      expect(makeChannel(null).canSendMessages, isTrue);
      expect(makeChannel('member').canSendMessages, isFalse);

      final group = ChatThread(
        id: 'g1',
        title: 'Builders',
        subtitle: '',
        time: 'Now',
        unread: 0,
        isGroup: true,
        currentUserRole: 'member',
        messages: const [],
      );
      expect(group.canSendMessages, isTrue);
    });
  });
}
