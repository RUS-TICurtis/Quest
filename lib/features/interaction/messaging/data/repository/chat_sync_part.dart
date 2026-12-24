part of '../chat_repository.dart';

mixin _ChatSyncPart on _ChatRepoBase {
  @override
  Future<void> _hydrateSingleRoom(String roomId, String userId) async {
    try {
      final pData = await _supabase
          .from('chat_participants')
          .select()
          .eq('roomId', roomId)
          .eq('userId', userId)
          .maybeSingle();
      if (pData == null) return;
      final roomData = await _supabase
          .from('chat_rooms')
          .select()
          .eq('id', roomId)
          .maybeSingle();
      if (roomData == null) return;
      await _upsertRoomAndMessages(roomData, pData, userId);
    } catch (e) {
      debugPrint('[ChatRepository] _hydrateSingleRoom notice: $e');
    }
  }

  Future<void> _upsertRoomAndMessages(
    Map<String, dynamic> roomData,
    Map<String, dynamic> pData,
    String userId,
  ) async {
    final roomId = roomData['id'] as String;
    final existing = _localDb.getChatRoom(roomId);

    String resolvedRoomName = roomData['name'] ?? 'Chat';
    String? resolvedAvatarUrl =
        (roomData['avatarUrl'] ?? roomData['avatar_url']) as String?;
    String? resolvedUserHandle = roomData['handle'] as String?;
    String? otherUserId;
    int? memberCount;
    final isGroup = roomData['isGroup'] == true;
    final String resolvedRoomType = (roomData['room_type'] as String?) ??
        (isGroup ? 'group' : 'dm');
    final isDm = resolvedRoomType == 'dm' && !isGroup;

    if (isDm) {
      try {
        final otherPart = await _supabase
            .from('chat_participants')
            .select('userId, lastReadAt')
            .eq('roomId', roomId)
            .neq('userId', userId)
            .maybeSingle();

        if (otherPart != null && otherPart['userId'] != null) {
          otherUserId = otherPart['userId'] as String;
          final rawLastRead = otherPart['lastReadAt'] as String?;
          if (rawLastRead != null) {
            final parsed = DateTime.tryParse(rawLastRead);
            if (parsed != null) _peerLastReadByRoom[roomId] = parsed;
          }
          final otherProfile = await _supabase
              .from('profiles')
              .select('name, username, avatar_url')
              .eq('id', otherUserId)
              .maybeSingle();

          if (otherProfile != null) {
            final String? pName = otherProfile['name'] as String?;
            final String? pUsername = otherProfile['username'] as String?;
            final String? pAvatar = otherProfile['avatar_url'] as String?;
            if (pName != null && pName.trim().isNotEmpty) {
              resolvedRoomName = pName.trim();
            } else if (pUsername != null && pUsername.trim().isNotEmpty) {
              resolvedRoomName = pUsername.trim();
            }
            if (pUsername != null && pUsername.trim().isNotEmpty) {
              resolvedUserHandle = pUsername.trim();
            }
            if (pAvatar != null && pAvatar.trim().isNotEmpty) {
              resolvedAvatarUrl = pAvatar.trim();
            }
          }
        }
      } catch (e) {
        debugPrint('[ChatRepository] _syncThreads DM profile lookup error: $e');
      }
    } else {
      try {
        final roomParts = await _supabase
            .from('chat_participants')
            .select('userId')
            .eq('roomId', roomId);
        memberCount = (roomParts as List).length;
      } catch (e) {
        debugPrint('[ChatRepository] _syncThreads participant count error: $e');
      }
    }

    final isArchived = pData.containsKey('is_archived')
        ? (pData['is_archived'] == true)
        : (existing?.isArchived ??
            _localStorage.getArchivedThreadIds().contains(roomId));
    if (pData.containsKey('is_archived')) {
      await _localStorage.setThreadArchived(roomId, isArchived);
    }
    if (pData.containsKey('is_muted')) {
      await _localStorage.setThreadMuted(roomId, pData['is_muted'] == true);
    }

    final rawUnread = (pData['unread_count'] as num?)?.toInt() ?? 0;
    final effectiveUnread = roomId == _activeRoomId ? 0 : rawUnread;
    final localRoom = LocalChatRoom(
      roomId: roomId,
      name: resolvedRoomName,
      lastMessageText: roomData['lastMessageText'] ?? '',
      lastMessageTime: roomData['lastMessageTime'] ?? '',
      unreadCount: effectiveUnread,
      isAiCoach: false,
      roomType: resolvedRoomType,
      avatarUrl: resolvedAvatarUrl,
      userHandle: resolvedUserHandle,
      otherUserId: otherUserId,
      memberCount: memberCount,
      isArchived: isArchived,
      draftText: existing?.draftText,
      currentUserRole:
          (pData['role'] as String?) ?? existing?.currentUserRole,
    );
    await _localDb.putChatRoom(localRoom);
    await _syncRecentMessagesForRoom(roomId);
  }

  Future<void> _syncRecentMessagesForRoom(String roomId) async {
    final messagesData = await _supabase
        .from('chat_messages')
        .select()
        .eq('roomId', roomId)
        .order('createdAt', ascending: false)
        .limit(50);

    for (var m in messagesData) {
      final meta = m['metadata'];
      final serverId = m['id'] as String;
      final clientId = m['client_id'] as String?;
      final senderId = (m['senderId'] ?? '') as String;
      final msgText = (m['text'] ?? '') as String;
      final msgTime = (m['createdAt'] ?? m['time'] ?? '') as String;

      if (clientId != null && clientId.isNotEmpty) {
        await _localDb.deleteChatMessage(clientId);
      }

      final staleTempIds = _localDb.allChatMessages
          .where((local) =>
              local.messageId.startsWith('msg_') &&
              local.roomId == roomId &&
              local.senderId == senderId &&
              local.text == msgText &&
              local.createdAt == msgTime)
          .map((local) => local.messageId)
          .toList();
      for (final staleId in staleTempIds) {
        await _localDb.deleteChatMessage(staleId);
      }

      final localMsg = LocalChatMessage(
        messageId: serverId,
        roomId: roomId,
        text: msgText,
        senderId: senderId,
        createdAt: msgTime,
        type: m['type'] ?? 'text',
        isPending: false,
        isFailed: false,
        mediaUrl: m['media_url'] as String?,
        fileName: m['file_name'] as String?,
        fileSize: (m['file_size'] as num?)?.toInt(),
        linkTitle: m['linkTitle'] as String?,
        linkSubtitle: m['linkSubtitle'] as String?,
        linkTargetRoute: m['linkTargetRoute'] as String?,
        metadataJson:
            meta is Map ? jsonEncode(meta) : (meta is String ? meta : null),
      );
      await _localDb.putChatMessage(localMsg);
    }
  }

  @override
  Future<void> _syncThreads(String userId, {bool flushOutbox = true}) async {
    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) {
      return;
    }

    try {
      // Fast path: single-query RPC (eliminates cold-boot N+1 storm)
      try {
        final rpcRows = await _supabase.rpc('get_user_chat_threads');
        if (rpcRows is List) {
          for (final raw in rpcRows.cast<Map<String, dynamic>>()) {
            final roomId = raw['room_id']?.toString();
            if (roomId == null || roomId.isEmpty) continue;
            final existing = _localDb.getChatRoom(roomId);
            final isGroup = raw['is_group'] == true;
            final roomType =
                (raw['room_type'] as String?) ?? (isGroup ? 'group' : 'dm');
            final isDm = roomType == 'dm' && !isGroup;

            String resolvedName = (raw['room_name'] as String?) ?? 'Chat';
            String? resolvedHandle = raw['handle'] as String?;
            String? resolvedAvatar = raw['avatar_url'] as String?;
            final otherUserId = raw['other_user_id']?.toString();

            if (isDm) {
              final pName = raw['other_user_name'] as String?;
              final pUser = raw['other_user_username'] as String?;
              final pAvatar = raw['other_user_avatar_url'] as String?;
              if (pName != null && pName.trim().isNotEmpty) {
                resolvedName = pName.trim();
              } else if (pUser != null && pUser.trim().isNotEmpty) {
                resolvedName = pUser.trim();
              }
              if (pUser != null && pUser.trim().isNotEmpty) {
                resolvedHandle = pUser.trim();
              }
              if (pAvatar != null && pAvatar.trim().isNotEmpty) {
                resolvedAvatar = pAvatar.trim();
              }
              final peerReadRaw = raw['peer_last_read_at'] as String?;
              if (peerReadRaw != null) {
                final parsed = DateTime.tryParse(peerReadRaw);
                if (parsed != null) _peerLastReadByRoom[roomId] = parsed;
              }
            }

            final isArchived = raw['is_archived'] == true;
            await _localStorage.setThreadArchived(roomId, isArchived);
            if (raw.containsKey('is_muted')) {
              await _localStorage.setThreadMuted(
                roomId,
                raw['is_muted'] == true,
              );
            }
            final rawUnread = (raw['unread_count'] as num?)?.toInt() ?? 0;

            await _localDb.putChatRoom(LocalChatRoom(
                roomId: roomId,
                name: resolvedName,
                lastMessageText: (raw['last_message_text'] as String?) ?? '',
                lastMessageTime: (raw['last_message_time'] as String?) ?? '',
                unreadCount: roomId == _activeRoomId ? 0 : rawUnread,
                isAiCoach: false,
                roomType: roomType,
                avatarUrl: resolvedAvatar,
                userHandle: resolvedHandle,
                otherUserId: otherUserId,
                memberCount: (raw['member_count'] as num?)?.toInt(),
                isArchived: isArchived,
                draftText: existing?.draftText,
                currentUserRole:
                    (raw['current_user_role'] as String?) ?? existing?.currentUserRole,
              ),
            );
            await _syncRecentMessagesForRoom(roomId);
          }
          if (flushOutbox) {
            await _syncOutbox(userId);
          }
          return;
        }
      } catch (e) {
        debugPrint('[ChatRepository] get_user_chat_threads fallback: $e');
      }

      // Fallback path when RPC is not yet deployed
      final participantsData = await _supabase
          .from('chat_participants')
          .select()
          .eq('userId', userId);

      for (var pData in participantsData) {
        final roomId = pData['roomId'];
        final roomData = await _supabase
            .from('chat_rooms')
            .select()
            .eq('id', roomId)
            .single();
        await _upsertRoomAndMessages(roomData, pData, userId);
      }

      if (flushOutbox) {
        await _syncOutbox(userId);
      }
    } catch (_) {
      // Silent sync fallback
    }
  }

  @override
  Future<String?> _sendPayloadToRemote({
    required String roomId,
    required String senderId,
    required String text,
    required String timeIso,
    required String typeStr,
    String? clientId,
    String? mediaUrl,
    String? localMediaPath,
    String? fileName,
    int? fileSize,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    Map<String, dynamic> metadata = const {},
  }) async {
    String targetRoomId = roomId;
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) {
      if (_localDb.getChatRoom(roomId) != null) {
        throw StateError('This conversation has not been created online');
      }
      targetRoomId = await getOrCreateRoomForUser(roomId);
    }

    try {
      final res = await _supabase.functions.invoke(
        'send-message',
        body: {
          'roomId': targetRoomId,
          'text': text,
          'time': timeIso,
          'type': typeStr,
          'client_id': ?clientId,
          'media_url': ?mediaUrl,
          'file_name': ?fileName,
          'file_size': ?fileSize,
          'linkTitle': ?linkTitle,
          'linkSubtitle': ?linkSubtitle,
          'linkTargetRoute': ?linkTargetRoute,
          if (metadata.isNotEmpty) 'metadata': metadata,
        },
      );
      final data = res.data;
      if (data is Map && data['id'] is String) {
        return data['id'] as String;
      }
      if (data is Map && data['message'] is Map && data['message']['id'] is String) {
        return data['message']['id'] as String;
      }
      return null;
    } catch (e) {
      debugPrint('[ChatRepository] send-message edge function failed, falling back to direct insert: $e');
      final inserted = await _supabase
          .from('chat_messages')
          .insert({
            'roomId': targetRoomId,
            'senderId': senderId,
            'text': text,
            'time': timeIso,
            'type': typeStr,
            'client_id': ?clientId,
            'media_url': ?mediaUrl,
            'file_name': ?fileName,
            'file_size': ?fileSize,
            'linkTitle': ?linkTitle,
            'linkSubtitle': ?linkSubtitle,
            'linkTargetRoute': ?linkTargetRoute,
            if (metadata.isNotEmpty) 'metadata': metadata,
          })
          .select('id')
          .maybeSingle();
      return inserted?['id'] as String?;
    }
  }

  @override
  Future<void> _syncOutbox(String userId) async {
    if (_isSyncingOutbox) return;
    // Clear any legacy local-only ai_coach messages mistakenly marked pending
    final staleAiCoach = _localDb.allChatMessages
        .where((m) => m.isPending && m.roomId == 'ai_coach')
        .toList();
    for (final m in staleAiCoach) {
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: m.messageId,
          roomId: m.roomId,
          text: m.text,
          senderId: m.senderId,
          createdAt: m.createdAt,
          type: m.type,
          isPending: false,
          mediaUrl: m.mediaUrl,
          fileName: m.fileName,
          fileSize: m.fileSize,
          linkTitle: m.linkTitle,
          linkSubtitle: m.linkSubtitle,
          linkTargetRoute: m.linkTargetRoute,
          metadataJson: m.metadataJson,
        ),
      );
    }

    final pendingMessages = _localDb.allChatMessages
        .where(
          (m) =>
              m.isPending &&
              m.senderId == userId &&
              m.roomId != 'ai_coach' &&
              m.roomId != 'saved_messages',
        )
        .toList();
    if (pendingMessages.isEmpty) return;

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    _isSyncingOutbox = true;
    var anySynced = false;
    try {
      for (final pendingMsg in pendingMessages) {
        try {
          Map<String, dynamic> decodedMeta = const {};
          if (pendingMsg.metadataJson != null && pendingMsg.metadataJson!.isNotEmpty) {
            try {
              final raw = jsonDecode(pendingMsg.metadataJson!);
              if (raw is Map<String, dynamic>) decodedMeta = raw;
            } catch (_) {}
          }

          await _sendPayloadToRemote(
            roomId: pendingMsg.roomId,
            senderId: pendingMsg.senderId,
            text: pendingMsg.text,
            timeIso: pendingMsg.createdAt,
            typeStr: pendingMsg.type,
            clientId: pendingMsg.messageId,
            mediaUrl: pendingMsg.mediaUrl,
            fileName: pendingMsg.fileName,
            fileSize: pendingMsg.fileSize,
            linkTitle: pendingMsg.linkTitle,
            linkSubtitle: pendingMsg.linkSubtitle,
            linkTargetRoute: pendingMsg.linkTargetRoute,
            metadata: decodedMeta,
          );
          await _localDb.deleteChatMessage(pendingMsg.messageId);
          anySynced = true;
        } catch (e) {
          debugPrint('[ChatRepository] outbox retry deferred: $e');
        }
      }
      if (anySynced) {
        await _syncThreads(userId, flushOutbox: false);
      }
    } finally {
      _isSyncingOutbox = false;
    }
  }
}
