part of '../chat_repository.dart';

mixin _ChatRoomSessionPart on _ChatRepoBase {
  @override
  Future<void> openRoom(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return;

    _activeRoomId = roomId;
    AppNotificationService.activeRoomId = roomId;
    await markThreadRead(roomId);
    unawaited(AppNotificationService().cancelChatNotification(roomId));

    _roomChannel?.unsubscribe();
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) return;

    try {
      final peerRows = await _supabase
          .from('chat_participants')
          .select('userId, lastReadAt')
          .eq('roomId', roomId)
          .neq('userId', userId)
          .order('lastReadAt', ascending: false)
          .limit(1);
      final peerPart = peerRows.isNotEmpty
          ? peerRows.first
          : null;
      final rawLastRead = peerPart?['lastReadAt'] as String?;
      if (rawLastRead != null) {
        final parsed = DateTime.tryParse(rawLastRead);
        if (parsed != null) {
          _peerLastReadByRoom[roomId] = parsed;
          _notifyLocalChange(userId);
        }
      }
    } catch (_) {}

    // Fetch latest messages for this room immediately on open so any messages
    // sent before Realtime subscribed appear without restarting the app.
    unawaited(_fetchLatestRoomMessages(roomId, userId));

    final channel = _supabase.channel('room_live_$roomId');
    _roomChannel = channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) async {
            if (payload.eventType == PostgresChangeEvent.delete) {
              final deletedId = payload.oldRecord['id']?.toString();
              if (deletedId != null) {
                await _localDb.deleteChatMessage(deletedId);
                _notifyLocalChange(userId);
              }
              return;
            }

            final m = payload.newRecord;
            final serverId = m['id']?.toString();
            if (serverId == null) return;
            final clientId = m['client_id']?.toString();
            LocalChatMessage? existingLocal;
            if (clientId != null && clientId.isNotEmpty) {
              existingLocal = _localDb.getChatMessage(clientId);
            }
            existingLocal ??= _localDb.getChatMessage(serverId);

            final meta = m['metadata'];
            final localMsg = LocalChatMessage(
              messageId: serverId,
              clientId: (clientId != null && clientId.isNotEmpty)
                  ? clientId
                  : existingLocal?.clientId,
              roomId: roomId,
              text: (m['text'] ?? '') as String,
              senderId: (m['senderId'] ?? '') as String,
              createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
              type: (m['type'] ?? 'text') as String,
              isPending: false,
              mediaUrl: m['media_url'] as String?,
              localMediaPath: existingLocal?.localMediaPath,
              mediaSha256: existingLocal?.mediaSha256,
              transferStatus: existingLocal?.transferStatus ?? 0,
              fileName: m['file_name'] as String?,
              fileSize: (m['file_size'] as num?)?.toInt(),
              linkTitle: m['linkTitle'] as String?,
              linkSubtitle: m['linkSubtitle'] as String?,
              linkTargetRoute: m['linkTargetRoute'] as String?,
              metadataJson: meta is Map
                  ? jsonEncode(meta)
                  : (meta is String ? meta : null),
            );
            if (clientId != null &&
                clientId.isNotEmpty &&
                clientId != serverId) {
              await _localDb.replaceChatMessage(
                oldMessageId: clientId,
                newMessage: localMsg,
              );
            } else {
              await _localDb.putChatMessage(localMsg);
            }
            final existingRoom = _localDb.getChatRoom(roomId);
            if (existingRoom != null) {
              await _localDb.putChatRoom(_copyRoomWith(
                  existingRoom,
                  lastMessageText: localMsg.text,
                  lastMessageTime: localMsg.createdAt,
                  unreadCount: _activeRoomId == roomId
                      ? 0
                      : existingRoom.unreadCount +
                          (localMsg.senderId != userId ? 1 : 0),
                ),
              );
            }
            if (localMsg.senderId != userId && _activeRoomId == roomId) {
              unawaited(markThreadRead(roomId));
            }
            _notifyLocalChange(userId);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'chat_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row['userId'] == userId) return;
            final rawLastRead = row['lastReadAt'] as String?;
            if (rawLastRead != null) {
              final parsed = DateTime.tryParse(rawLastRead);
              if (parsed != null) {
                _peerLastReadByRoom[roomId] = parsed;
                _notifyLocalChange(userId);
              }
            }
          },
        )
        .onPresenceSync((_) {
          final state = channel.presenceState();
          bool peerPresent = false;
          final typingIds = <String>{};
          for (final entry in state) {
            for (final presence in entry.presences) {
              final uid = presence.payload['user_id']?.toString();
              if (uid != null && uid != userId) {
                peerPresent = true;
                if (presence.payload['typing'] == true) {
                  typingIds.add(uid);
                }
              }
            }
          }
          _peerPresentByRoom[roomId] = peerPresent;
          _typingUsersByRoom[roomId] = typingIds;
          if (!_typingController.isClosed) {
            _typingController.add({roomId: typingIds.isNotEmpty});
          }
          _notifyLocalChange(userId);
        })
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(
              channel.track({
                'user_id': userId,
                'status': 'viewing',
                'typing': false,
              }),
            );
          }
        });
  }

  Future<void> _fetchLatestRoomMessages(String roomId, String userId) async {
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final clientId = m['client_id'] as String?;
        if (clientId != null && clientId.isNotEmpty) {
          await _localDb.deleteChatMessage(clientId);
        }
        final meta = m['metadata'];
        await _localDb.putChatMessage(LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
    } catch (e) {
      debugPrint('[ChatRepository] _fetchLatestRoomMessages error: $e');
    }
  }

  @override
  Future<void> closeRoom(String roomId) async {
    if (_activeRoomId == roomId) {
      _activeRoomId = null;
      if (AppNotificationService.activeRoomId == roomId) {
        AppNotificationService.activeRoomId = null;
      }
    }
    _typingUsersByRoom.remove(roomId);
    await _roomChannel?.unsubscribe();
    _roomChannel = null;
  }

  @override
  Future<bool> loadOlderMessages(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return false;

    final existing = _localDb.allChatMessages
        .where((m) => m.roomId == roomId)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (existing.isEmpty) return false;

    final oldestIso = existing.first.createdAt;
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .lt('createdAt', oldestIso)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final meta = m['metadata'];
        await _localDb.putChatMessage(LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
      return rows.length >= 50;
    } catch (e) {
      debugPrint('[ChatRepository] loadOlderMessages error: $e');
      return false;
    }
  }

  @override
  Future<void> setTyping(String roomId, bool isTyping) async {
    final userId = _supabase.auth.currentUser?.id;
    final channel = _roomChannel;
    if (userId == null || channel == null || _activeRoomId != roomId) return;
    try {
      await channel.track({
        'user_id': userId,
        'status': 'viewing',
        'typing': isTyping,
      });
    } catch (_) {}
  }

  @override
  Stream<bool> isPeerTypingStream(String roomId) async* {
    yield _typingUsersByRoom[roomId]?.isNotEmpty ?? false;
    await for (final map in _typingController.stream) {
      if (map.containsKey(roomId)) {
        yield map[roomId]!;
      }
    }
  }

  @override
  Future<List<RoomParticipant>> getRoomParticipants(String roomId) async {
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) return const [];

    try {
      List<dynamic> rows;
      try {
        rows = await _supabase
            .from('chat_participants')
            .select('userId, role, custom_title, admin_title')
            .eq('roomId', roomId);
      } catch (_) {
        try {
          rows = await _supabase
              .from('chat_participants')
              .select('userId, role')
              .eq('roomId', roomId);
        } catch (_) {
          rows = await _supabase
              .from('chat_participants')
              .select('userId')
              .eq('roomId', roomId);
        }
      }

      final participantRows = rows.cast<Map<String, dynamic>>();
      final userIds = participantRows
          .map((r) => r['userId']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      if (userIds.isEmpty) return const [];

      final profiles = await _supabase
          .from('profiles')
          .select('id, name, username, avatar_url')
          .inFilter('id', userIds);

      final profileMap = <String, Map<String, dynamic>>{
        for (final p in (profiles as List).cast<Map<String, dynamic>>())
          if (p['id'] != null) p['id'].toString(): p,
      };

      final result = <RoomParticipant>[];
      for (final row in participantRows) {
        final uid = row['userId']?.toString() ?? '';
        if (uid.isEmpty) continue;
        final profile = profileMap[uid];
        final rawName = profile?['name'] as String?;
        final rawUsername = profile?['username'] as String?;
        final displayName = (rawName != null && rawName.trim().isNotEmpty)
            ? rawName.trim()
            : ((rawUsername != null && rawUsername.trim().isNotEmpty)
                ? rawUsername.trim()
                : 'Explorer');

        final avatarUrl = profile?['avatar_url'] as String?;
        result.add(
          RoomParticipant(
            userId: uid,
            name: displayName,
            username: rawUsername?.trim(),
            avatarUrl: avatarUrl,
            role: row['role'] as String?,
            customTitle: row['custom_title'] as String?,
            adminAssignedTitle: row['admin_title'] as String?,
          ),
        );

        if (profile != null) {
          try {
            final existingProfile = _localDb.getCachedProfile(uid);
            await _localDb.cacheProfile(
              CachedMemberProfile(
                userId: uid,
                name: displayName,
                username: rawUsername?.trim(),
                avatarUrl: avatarUrl,
                bio: existingProfile?.bio,
                initials: existingProfile?.initials ??
                    (displayName.isNotEmpty
                        ? displayName[0].toUpperCase()
                        : 'Q'),
                level: existingProfile?.level ?? 1,
                currentXp: existingProfile?.currentXp ?? 0,
                xpToNextLevel: existingProfile?.xpToNextLevel ?? 100,
                streak: existingProfile?.streak ?? 0,
                archetypesJson: existingProfile?.archetypesJson ?? '[]',
                badgesJson: existingProfile?.badgesJson ?? '[]',
                cachedAt: DateTime.now(),
              ),
            );
          } catch (e) {
            debugPrint('[ChatRepository] participant profile cache error: $e');
          }
        }
      }
      return result;
    } catch (e) {
      debugPrint('[ChatRepository] getRoomParticipants error: $e');
      return const [];
    }
  }
}
