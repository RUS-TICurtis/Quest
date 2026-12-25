part of '../chat_repository.dart';

mixin _ChatRoomManagementPart on _ChatRepoBase {
  @override
  Future<String> getOrCreateRoomForUser(String otherUserId) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null || otherUserId.isEmpty || otherUserId == 'ai_coach') {
      return otherUserId;
    }

    try {
      final rpcRoomId = await _supabase.rpc(
        'create_chat_with_participants',
        params: {'p_other_user_id': otherUserId},
      );
      if (rpcRoomId is String && rpcRoomId.isNotEmpty) {
        return rpcRoomId;
      }
    } catch (e) {
      debugPrint('[ChatRepository] create_chat_with_participants RPC fallback: $e');
    }

    try {
      // 1. Query target user details for the room name/handle/avatar
      String otherName = 'Direct Chat';
      String? otherUsername;
      String? otherAvatar;
      final cachedProfile = _localDb.getCachedProfile(otherUserId);
      if (cachedProfile != null) {
        if (cachedProfile.name.trim().isNotEmpty) {
          otherName = cachedProfile.name.trim();
        } else if (cachedProfile.username != null &&
            cachedProfile.username!.trim().isNotEmpty) {
          otherName = cachedProfile.username!.trim();
        }
        otherUsername = cachedProfile.username?.trim();
        otherAvatar = cachedProfile.avatarUrl?.trim();
      }
      try {
        final profile = await _supabase
            .from('profiles')
            .select('name, username, avatar_url')
            .eq('id', otherUserId)
            .maybeSingle();
        if (profile != null) {
          final pName = (profile['name'] as String?)?.trim();
          final pUser = (profile['username'] as String?)?.trim();
          final pAvatar = (profile['avatar_url'] as String?)?.trim();
          if (pName != null && pName.isNotEmpty) {
            otherName = pName;
          } else if (pUser != null && pUser.isNotEmpty) {
            otherName = pUser;
          }
          if (pUser != null && pUser.isNotEmpty) {
            otherUsername = pUser;
          }
          if (pAvatar != null && pAvatar.isNotEmpty) {
            otherAvatar = pAvatar;
          }
        }
      } catch (e) {
        debugPrint('[ChatRepository] getOrCreateRoomForUser profile error: $e');
      }

      // 2. Check if 1:1 room already exists between both users
      final myRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', currentUserId);

      final myRoomIds = (myRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final otherRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', otherUserId);

      final otherRoomIds = (otherRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final sharedCandidates = myRoomIds.intersection(otherRoomIds).toList();
      if (sharedCandidates.isNotEmpty) {
        final dmRoom = await _supabase
            .from('chat_rooms')
            .select('id, lastMessageText, lastMessageTime')
            .inFilter('id', sharedCandidates)
            .eq('isGroup', false)
            .limit(1)
            .maybeSingle();
        if (dmRoom != null && dmRoom['id'] != null) {
          final existingId = dmRoom['id'] as String;
          final existingLocal = _localDb.getChatRoom(existingId);
          await _localDb.putChatRoom(LocalChatRoom(
              roomId: existingId,
              name: otherName,
              lastMessageText: existingLocal?.lastMessageText ??
                  (dmRoom['lastMessageText'] as String?) ??
                  '',
              lastMessageTime: existingLocal?.lastMessageTime ??
                  (dmRoom['lastMessageTime'] as String?) ??
                  'Now',
              unreadCount: existingLocal?.unreadCount ?? 0,
              isAiCoach: false,
              roomType: 'dm',
              avatarUrl: otherAvatar,
              userHandle: otherUsername,
              otherUserId: otherUserId,
            ),
          );
          _notifyLocalChange(currentUserId);
          return existingId;
        }
      }

      // 3. Create new 1:1 room
      final roomInsert = await _supabase
          .from('chat_rooms')
          .insert({
            'name': otherName,
            'avatarUrl': otherAvatar,
            'isGroup': false,
            'room_type': 'dm',
          })
          .select()
          .single();

      final newRoomId = roomInsert['id'] as String;

      // 4. Add both participants
      await _supabase.from('chat_participants').insert([
        {'roomId': newRoomId, 'userId': currentUserId},
        {'roomId': newRoomId, 'userId': otherUserId},
      ]);

      // 5. Cache locally in Hive with full DM metadata
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: otherName,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'dm',
          avatarUrl: otherAvatar,
          userHandle: otherUsername,
          otherUserId: otherUserId,
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateRoomForUser error: $e');
      return otherUserId;
    }
  }

  @override
  Future<String> getOrCreateContextRoom({
    required String contextId,
    required String title,
    required String roomType,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final localRoomId = '${roomType}_$contextId';

    if (!_localDb.containsChatRoom(localRoomId)) {
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: localRoomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );
    }

    if (currentUserId == null) return localRoomId;

    try {
      final existing = await _supabase
          .from('chat_rooms')
          .select('id')
          .eq('handle', localRoomId)
          .maybeSingle();

      final String roomId;
      if (existing != null && existing['id'] != null) {
        roomId = existing['id'] as String;
      } else {
        final created = await _supabase
            .from('chat_rooms')
            .insert({
              'name': title,
              'isGroup': true,
              'room_type': roomType,
              'handle': localRoomId,
              'lastMessageText': '',
              'lastMessageTime': DateTime.now().toIso8601String(),
            })
            .select('id')
            .single();
        roomId = created['id'] as String;
      }

      await _supabase.from('chat_participants').upsert(
        {'roomId': roomId, 'userId': currentUserId},
        onConflict: 'roomId,userId',
      );

      await _localDb.deleteChatRoom(localRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: roomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );

      return roomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateContextRoom notice: $e');
      return localRoomId;
    }
  }

  @override
  Future<String> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatarUrl,
  }) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'grp_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Drift so group appears with its avatar & no fake chat message
    await _localDb.putChatRoom(LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        avatarUrl: avatarUrl,
        lastMessageText: '',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
        roomType: 'group',
        memberCount: memberUserIds.length + 1,
        currentUserRole: 'creator',
      ),
    );

    try {
      // 2. Insert into chat_rooms (with minimal-column fallback if schema differs)
      Map<String, dynamic> roomData;
      try {
        roomData = await _supabase
            .from('chat_rooms')
            .insert({
              'name': name,
              if (avatarUrl != null && avatarUrl.isNotEmpty)
                'avatarUrl': avatarUrl,
              'isGroup': true,
              'lastMessageText': 'Group created',
              'lastMessageTime': now.toIso8601String(),
            })
            .select()
            .single();
      } catch (_) {
        roomData = await _supabase
            .from('chat_rooms')
            .insert({'name': name, 'isGroup': true})
            .select()
            .single();
      }

      final newRoomId = roomData['id'] as String;

      // 3. Add creator FIRST so RLS is_chat_participant(roomId) passes when
      // inserting the remaining members in a separate statement.
      final allMembers = {currentUserId, ...memberUserIds};
      final otherMembers = allMembers.where((uid) => uid != currentUserId).toList();

      try {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
          'role': 'creator',
        });
      } catch (_) {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
        });
      }

      if (otherMembers.isNotEmpty) {
        final otherRowsWithRole = otherMembers
            .map((uid) => {
                  'roomId': newRoomId,
                  'userId': uid,
                  'role': 'member',
                })
            .toList();
        try {
          await _supabase.from('chat_participants').insert(otherRowsWithRole);
        } catch (_) {
          final fallbackRows = otherMembers
              .map((uid) => {'roomId': newRoomId, 'userId': uid})
              .toList();
          await _supabase.from('chat_participants').insert(fallbackRows);
        }
      }

      // 4. Update local Drift DB with real UUID & avatarUrl, then notify UI
      await _localDb.deleteChatRoom(tempRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: name,
          avatarUrl: avatarUrl,
          lastMessageText: '',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'group',
          memberCount: allMembers.length,
          currentUserRole: 'creator',
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createGroupChat remote notice: $e');
      await _localDb.deleteChatRoom(tempRoomId);
      _notifyLocalChange(currentUserId);
      rethrow;
    }
  }

  @override
  Future<String> createChannel({
    required String name,
    required String handle,
    String? description,
    String? avatarUrl,
  }) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'chn_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Drift with avatarUrl
    await _localDb.putChatRoom(LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        avatarUrl: avatarUrl,
        lastMessageText: '',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
        roomType: 'channel',
        userHandle: handle,
        currentUserRole: 'creator',
      ),
    );

    try {
      final roomData = await _supabase
          .from('chat_rooms')
          .insert({
            'name': name,
            'avatarUrl': avatarUrl,
            'isGroup': false,
            'room_type': 'channel',
            'handle': handle,
            'description': description,
            'lastMessageText': 'Channel created',
            'lastMessageTime': now.toIso8601String(),
          })
          .select()
          .single();

      final newRoomId = roomData['id'] as String;

      try {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
          'role': 'creator',
        });
      } catch (_) {
        await _supabase.from('chat_participants').insert({
          'roomId': newRoomId,
          'userId': currentUserId,
        });
      }

      await _localDb.deleteChatRoom(tempRoomId);
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: newRoomId,
          name: name,
          avatarUrl: avatarUrl,
          lastMessageText: '',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'channel',
          userHandle: handle,
          memberCount: 1,
          currentUserRole: 'creator',
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createChannel remote notice: $e');
      await _localDb.deleteChatRoom(tempRoomId);
      _notifyLocalChange(currentUserId);
      rethrow;
    }
  }

  @override
  Future<bool> checkHandleAvailability(String handle) async {
    final cleaned = ChatLinkConfig.normalizeHandle(handle);
    if (!ChatLinkConfig.isValidHandle(cleaned)) return false;

    try {
      final res = await _supabase.rpc(
        'is_chat_handle_available',
        params: {'p_handle': cleaned},
      );
      return res == true;
    } catch (e) {
      debugPrint('[ChatRepository] RPC handle check fallback: $e');
      try {
        final existing = await _supabase
            .from('chat_rooms')
            .select('id')
            .ilike('handle', cleaned)
            .maybeSingle();
        return existing == null;
      } catch (err) {
        debugPrint('[ChatRepository] Handle check error: $err');
        return false;
      }
    }
  }

  @override
  Future<String?> uploadContainerAvatar(String localPath) async {
    final imageFile = XFile(localPath);
    final Uint8List bytes;
    try {
      bytes = await imageFile.readAsBytes();
    } catch (e) {
      debugPrint('[ChatRepository] Could not read container avatar: $e');
      return null;
    }
    if (bytes.isEmpty) return null;

    // 1. Prefer Quest's signed Cloudinary uploader (avoids Supabase Storage RLS issues).
    try {
      final cloudUrl = await CloudinaryService(supabase: _supabase)
          .uploadMediaBytes(bytes, filename: imageFile.name);
      if (cloudUrl != null && cloudUrl.isNotEmpty) {
        return cloudUrl;
      }
    } catch (e) {
      debugPrint('[ChatRepository] Cloudinary avatar upload fallback: $e');
    }

    // 2. Fallback to Supabase Storage 'gallery' bucket.
    try {
      final userId = _supabase.auth.currentUser?.id ?? 'anon';
      final ext = imageFile.name.split('.').last.toLowerCase();
      final safeExt = ext == 'png' || ext == 'webp' ? ext : 'jpg';
      final objectPath =
          'chat_avatars/${userId}_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await _supabase.storage.from('gallery').uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              contentType: safeExt == 'png'
                  ? 'image/png'
                  : (safeExt == 'webp' ? 'image/webp' : 'image/jpeg'),
              upsert: true,
            ),
          );
      return _supabase.storage.from('gallery').getPublicUrl(objectPath);
    } catch (e) {
      debugPrint('[ChatRepository] uploadContainerAvatar error: $e');
      return null;
    }
  }

  @override
  Future<String> createContainer(ContainerCreationConfig config) async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      throw const ChatAuthenticationException();
    }
    final currentUserId = currentUser.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    String? uploadedAvatarUrl = config.avatarUrl;
    if (uploadedAvatarUrl == null &&
        config.avatarLocalPath != null &&
        config.avatarLocalPath!.isNotEmpty) {
      uploadedAvatarUrl = await uploadContainerAvatar(config.avatarLocalPath!);
      if (uploadedAvatarUrl == null || uploadedAvatarUrl.isEmpty) {
        throw const ChatAvatarUploadException();
      }
    }

    try {
      final rpcRes = await _supabase.rpc(
        'create_chat_container',
        params: config.toRpcParams(uploadedAvatarUrl: uploadedAvatarUrl),
      );
      final map = Map<String, dynamic>.from(rpcRes as Map);
      final newRoomId = map['room_id'] as String;
      final memberCount =
          (map['member_count'] as num?)?.toInt() ?? (config.initialMemberIds.length + 1);
      final createdLabel = config.type == ContainerType.channel
          ? 'Channel created'
          : (config.type == ContainerType.forum
              ? 'Forum created'
              : 'Group created');

      await _localDb.putChatRoom(
        LocalChatRoom(
          roomId: newRoomId,
          name: config.title.trim(),
          avatarUrl: uploadedAvatarUrl,
          lastMessageText: createdLabel,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: config.type.dbValue,
          userHandle: config.isPublic ? config.handle : null,
          memberCount: memberCount,
          currentUserRole: 'creator',
        ),
      );
      _notifyLocalChange(currentUserId);
      return newRoomId;
    } catch (e) {
      final errStr = e.toString();
      final isMissingRpc = errStr.contains('PGRST202') ||
          errStr.contains('42883') ||
          errStr.contains('Could not find the function');
      if (!isMissingRpc) {
        debugPrint('[ChatRepository] create_chat_container error: $e');
        rethrow;
      }
      debugPrint('[ChatRepository] create_chat_container RPC missing, using fallback: $e');
      if (config.type == ContainerType.channel) {
        return createChannel(
          name: config.title.trim(),
          handle: config.handle ??
              'channel_${now.millisecondsSinceEpoch.toString().substring(7)}',
          description: config.description,
          avatarUrl: uploadedAvatarUrl,
        );
      }
      return createGroupChat(
        name: config.title.trim(),
        memberUserIds: config.initialMemberIds,
        avatarUrl: uploadedAvatarUrl,
      );
    }
  }

  /// Elevates a room member to `'admin'` or demotes back to `'member'`.
  Future<bool> updateParticipantRole({
    required String roomId,
    required String targetUserId,
    required String role,
  }) async {
    try {
      await _supabase
          .from('chat_participants')
          .update({'role': role})
          .eq('roomId', roomId)
          .eq('userId', targetUserId);
      return true;
    } catch (e) {
      debugPrint('[ChatRepository] updateParticipantRole error: $e');
      return false;
    }
  }

  /// Sets a participant's title in a group/channel.
  /// When [asAdmin] is `true`, writes `admin_title` (which overrides the
  /// member's own `custom_title`); otherwise updates the member's `custom_title`.
  Future<bool> updateParticipantTitle({
    required String roomId,
    required String targetUserId,
    required String? title,
    required bool asAdmin,
  }) async {
    try {
      final trimmed = title?.trim();
      final column = asAdmin ? 'admin_title' : 'custom_title';
      await _supabase
          .from('chat_participants')
          .update({column: (trimmed == null || trimmed.isEmpty) ? null : trimmed})
          .eq('roomId', roomId)
          .eq('userId', targetUserId);
      return true;
    } catch (e) {
      debugPrint('[ChatRepository] updateParticipantTitle error: $e');
      return false;
    }
  }
}
