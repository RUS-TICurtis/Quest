part of '../chat_repository.dart';

extension _ChatDefaultRoomsPart on _ChatRepoBase {
  /// Ensures Cortex AI Guide and My Pocket are seeded locally, migrating any
  /// legacy `saved_messages` room and messages cleanly into `pocket`.
  void _ensureDefaultLocalRooms(String userId) {
    if (!_localDb.containsChatRoom('ai_coach')) {
      final now = DateTime.now();
      final welcomeTime = _ChatRepoBase._formatMessageTime(now.toIso8601String());
      _localDb.putChatRoom(
        LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: 'I am Cortex, your personal guide and coach.',
          lastMessageTime: welcomeTime,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      _localDb.putChatMessage(
        LocalChatMessage(
          messageId: 'cortex_welcome',
          roomId: 'ai_coach',
          text:
              'Greetings, Explorer. I am Cortex—your personal guide and high-performance coach within Quest. Whether you need strategy for conquering habits, designing your daily routine, analyzing challenges, or unlocking momentum, I am with you.',
          senderId: 'cortex',
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
    }

    if (_localDb.containsChatRoom('saved_messages')) {
      final savedRoom = _localDb.getChatRoom('saved_messages');
      if (savedRoom != null && !_localDb.containsChatRoom('pocket')) {
        _localDb.putChatRoom(
          LocalChatRoom(
            roomId: 'pocket',
            name: 'My Pocket',
            lastMessageText: savedRoom.lastMessageText,
            lastMessageTime: savedRoom.lastMessageTime,
            unreadCount: 0,
            isAiCoach: false,
            roomType: 'pocket',
          ),
        );
      }
      final legacyMsgs = _localDb.allChatMessages
          .where((m) => m.roomId == 'saved_messages')
          .toList();
      for (final m in legacyMsgs) {
        _localDb.putChatMessage(
          LocalChatMessage(
            messageId: m.messageId,
            clientId: m.clientId,
            roomId: 'pocket',
            text: m.text,
            senderId: m.senderId,
            createdAt: m.createdAt,
            type: m.type,
            isPending: false,
            mediaUrl: m.mediaUrl,
            localMediaPath: m.localMediaPath,
            fileName: m.fileName,
            fileSize: m.fileSize,
            linkTitle: m.linkTitle,
            linkSubtitle: m.linkSubtitle,
            linkTargetRoute: m.linkTargetRoute,
            metadataJson: m.metadataJson,
          ),
        );
      }
      _localDb.deleteChatRoom('saved_messages');
    }

    if (!_localDb.containsChatRoom('pocket')) {
      final now = DateTime.now();
      final savedTime = _ChatRepoBase._formatMessageTime(now.toIso8601String());
      _localDb.putChatRoom(
        LocalChatRoom(
          roomId: 'pocket',
          name: 'My Pocket',
          lastMessageText: 'Save notes, links, voice memos & drafts here',
          lastMessageTime: savedTime,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'pocket',
        ),
      );
      _localDb.putChatMessage(
        LocalChatMessage(
          messageId: 'pocket_welcome',
          roomId: 'pocket',
          text:
              'Welcome to My Pocket. Keep notes, links, voice memos, and drafts here.',
          senderId: userId,
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
    } else {
      final existingPocket = _localDb.getChatRoom('pocket');
      if (existingPocket != null && existingPocket.name == 'Pocket') {
        _localDb.putChatRoom(
          LocalChatRoom(
            roomId: 'pocket',
            name: 'My Pocket',
            avatarUrl: existingPocket.avatarUrl,
            lastMessageText: existingPocket.lastMessageText,
            lastMessageTime: existingPocket.lastMessageTime,
            unreadCount: existingPocket.unreadCount,
            isAiCoach: false,
            roomType: 'pocket',
          ),
        );
      }
    }
  }
}
