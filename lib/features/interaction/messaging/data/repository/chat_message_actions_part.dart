part of '../chat_repository.dart';

mixin _ChatMessageActionsPart on _ChatRepoBase {
  Future<void> _updateMessageMetadata(
    String messageId,
    Map<String, dynamic> Function(Map<String, dynamic> current) updater,
  ) async {
    final existing = _localDb.getChatMessage(messageId);
    if (existing == null) return;
    Map<String, dynamic> currentMeta = {};
    if (existing.metadataJson != null && existing.metadataJson!.isNotEmpty) {
      try {
        currentMeta = Map<String, dynamic>.from(
          jsonDecode(existing.metadataJson!) as Map,
        );
      } catch (_) {}
    }
    final nextMeta = updater(currentMeta);
    final encoded = jsonEncode(nextMeta);
    await _localDb.putChatMessage(LocalChatMessage(
        messageId: existing.messageId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: existing.isPending,
        mediaUrl: existing.mediaUrl,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: encoded,
      ),
    );
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .update({'metadata': nextMeta})
            .eq('id', messageId);
      } catch (_) {}
    }
  }

  @override
  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id ?? 'me';
    await _updateMessageMetadata(messageId, (meta) {
      final list = List<Map<String, dynamic>>.from(
        (meta['reactions'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final idx = list.indexWhere((r) => r['emoji'] == emoji);
      if (idx == -1) {
        list.add({
          'emoji': emoji,
          'userIds': [currentUserId],
          'count': 1,
          'isReactedByMe': true,
        });
      } else {
        final userIds = List<String>.from(
          (list[idx]['userIds'] as List<dynamic>? ?? const [])
              .map((e) => e.toString()),
        );
        final reacted = userIds.contains(currentUserId) ||
            list[idx]['isReactedByMe'] == true;
        if (reacted) {
          userIds.remove(currentUserId);
          final nextCount =
              userIds.isNotEmpty ? userIds.length : ((list[idx]['count'] as num?)?.toInt() ?? 1) - 1;
          if (nextCount <= 0) {
            list.removeAt(idx);
          } else {
            list[idx] = {
              'emoji': emoji,
              'userIds': userIds,
              'count': nextCount,
              'isReactedByMe': false,
            };
          }
        } else {
          if (!userIds.contains(currentUserId)) userIds.add(currentUserId);
          final nextCount = userIds.length > ((list[idx]['count'] as num?)?.toInt() ?? 0)
              ? userIds.length
              : ((list[idx]['count'] as num?)?.toInt() ?? 0) + 1;
          list[idx] = {
            'emoji': emoji,
            'userIds': userIds,
            'count': nextCount,
            'isReactedByMe': true,
          };
        }
      }
      return {...meta, 'reactions': list};
    });
  }

  @override
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final rawPoll = meta['pollData'];
      if (rawPoll is! Map) return meta;
      final poll = Map<String, dynamic>.from(rawPoll);
      final options = List<Map<String, dynamic>>.from(
        (poll['options'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      for (var i = 0; i < options.length; i++) {
        final opt = options[i];
        final isTarget = opt['id'] == optionId;
        final wasVoted = opt['isVotedByMe'] == true;
        final votes = (opt['votes'] as num?)?.toInt() ?? 0;
        if (isTarget && !wasVoted) {
          options[i] = {...opt, 'votes': votes + 1, 'isVotedByMe': true};
        } else if (!isTarget && wasVoted && poll['isMultipleChoice'] != true) {
          options[i] = {
            ...opt,
            'votes': votes > 0 ? votes - 1 : 0,
            'isVotedByMe': false,
          };
        }
      }
      poll['options'] = options;
      return {...meta, 'pollData': poll};
    });
  }

  @override
  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final currentlyPinned = meta['isPinned'] == true;
      return {...meta, 'isPinned': !currentlyPinned};
    });
  }

  @override
  Future<void> deleteMessage({
    required String threadId,
    required String messageId,
    bool forEveryone = false,
  }) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final room = _localDb.getChatRoom(threadId);
    final isChannel = room?.roomType == 'channel';

    if (isChannel) {
      await _localDb.deleteChatMessage(messageId);
      if (!forEveryone) {
        await _localStorage.addHiddenMessageId(messageId);
      }
      _notifyLocalChange(userId);
      if (forEveryone && userId != 'me') {
        try {
          await _supabase.from('chat_messages').delete().eq('id', messageId);
        } catch (_) {}
      }
      return;
    }

    // For 1:1 chats, groups, and communities: leave a "Message deleted" tombstone
    // so both the chat thread and the chat list preview reflect the deletion.
    final existing = _localDb
        .getMessagesForRoom(threadId)
        .where((m) => m.messageId == messageId)
        .firstOrNull;
    final createdAt = existing?.createdAt ?? DateTime.now().toIso8601String();
    final senderId = existing?.senderId ?? userId;

    await _localDb.putChatMessage(
      LocalChatMessage(
        messageId: messageId,
        clientId: existing?.clientId,
        roomId: threadId,
        text: 'Message deleted',
        senderId: senderId,
        createdAt: createdAt,
        type: 'text',
        isPending: false,
        metadataJson: '{"isDeleted":true}',
      ),
    );
    if (room != null) {
      final roomMessages = _localDb.getMessagesForRoom(threadId);
      if (roomMessages.isEmpty || roomMessages.last.messageId == messageId) {
        room.lastMessageText = 'Message deleted';
        await _localDb.putChatRoom(room);
      }
    }
    _notifyLocalChange(userId);

    if (forEveryone && userId != 'me') {
      try {
        await _supabase.from('chat_messages').update({
          'text': 'Message deleted',
          'type': 'text',
          'media_url': null,
        }).eq('id', messageId);
      } catch (_) {}
    }
  }
  @override
  void _notifyIncomingChatIfNeeded(
    Map<String, dynamic> row, {
    required String currentUserId,
  }) {
    final roomId = (row['roomId'] ?? row['room_id'])?.toString();
    final senderId = (row['senderId'] ?? row['sender_id'])?.toString();
    if (roomId == null || senderId == null || senderId == currentUserId) {
      return;
    }
    if (roomId == _activeRoomId) return;

    final mutedIds = _localStorage.getMutedThreadIds();
    if (mutedIds.contains(roomId)) return;

    final room = _localDb.getChatRoom(roomId);
    final profile = _localDb.getCachedProfile(senderId);
    final senderName = (profile != null && profile.name.trim().isNotEmpty)
        ? profile.name.trim()
        : (room != null && room.name.trim().isNotEmpty
            ? room.name.trim()
            : 'New Message');

    final type = row['type']?.toString() ?? 'text';
    final rawText = (row['text']?.toString() ?? '').trim();
    final preview = rawText.isNotEmpty
        ? rawText
        : (type == 'image'
            ? 'Sent a photo'
            : type == 'video'
                ? 'Sent a video'
                : type == 'voiceNote' || type == 'voice'
                    ? 'Sent a voice note'
                    : type == 'poll'
                        ? 'Created a poll'
                        : 'Sent a message');

    final senderAvatarUrl = (profile?.avatarUrl != null &&
            profile!.avatarUrl!.trim().isNotEmpty)
        ? profile.avatarUrl!.trim()
        : room?.avatarUrl;

    unawaited(
      AppNotificationService().showChatMessage(
        roomId: roomId,
        senderName: senderName,
        preview: preview,
        roomTitle: room?.name,
        roomType: room?.roomType ?? 'dm',
        senderAvatarUrl: senderAvatarUrl,
      ),
    );
  }
}
