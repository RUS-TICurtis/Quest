part of '../chat_repository.dart';

mixin _ChatThreadActionsPart on _ChatRepoBase {
  @override
  Future<void> markThreadRead(String threadId) async {
    await _localStorage.setThreadUnread(threadId, false);
    final existingRoom = _localDb.getChatRoom(threadId);
    if (existingRoom != null && existingRoom.unreadCount > 0) {
      await _localDb.putChatRoom(_copyRoomWith(existingRoom, unreadCount: 0),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase.rpc('mark_chat_read', params: {'p_room_id': threadId});
      } catch (_) {
        try {
          await _supabase
              .from('chat_participants')
              .update({'lastReadAt': DateTime.now().toIso8601String()})
              .eq('roomId', threadId)
              .eq('userId', userId);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> markThreadUnread(String threadId) async {
    await _localStorage.setThreadUnread(threadId, true);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> togglePinThread(String threadId) async {
    final isPinned = _localStorage.getPinnedThreadIds().contains(threadId);
    await _localStorage.setThreadPinned(threadId, !isPinned);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> toggleMuteThread(String threadId) async {
    final nextMuted = !_localStorage.getMutedThreadIds().contains(threadId);
    await _localStorage.setThreadMuted(threadId, nextMuted);
    final userId =
        _currentUserIdOverride?.call() ?? _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        if (_remoteMuteSyncOverride != null) {
          await _remoteMuteSyncOverride(threadId, userId, nextMuted);
        } else {
          await _supabase
              .from('chat_participants')
              .update({'is_muted': nextMuted})
              .eq('roomId', threadId)
              .eq('userId', userId);
        }
      } catch (e) {
        debugPrint('[ChatRepository] toggleMuteThread remote sync deferred: $e');
      }
    }
  }

  @override
  Future<void> toggleArchiveThread(String threadId) async {
    final existing = _localDb.getChatRoom(threadId);
    final currentlyArchived = (existing?.isArchived ?? false) ||
        _localStorage.getArchivedThreadIds().contains(threadId);
    final nextArchived = !currentlyArchived;

    await _localStorage.setThreadArchived(threadId, nextArchived);
    if (existing != null) {
      await _localDb.putChatRoom(_copyRoomWith(existing, isArchived: nextArchived),
      );
    }

    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        await _supabase
            .from('chat_participants')
            .update({'is_archived': nextArchived})
            .eq('roomId', threadId)
            .eq('userId', userId);
      } catch (_) {}
    }
  }

  @override
  Future<void> saveDraft(String threadId, String text) async {
    if (threadId.isEmpty) return;
    final existing = _localDb.getChatRoom(threadId);
    if (existing == null) return;
    final trimmed = text.trim();
    final nextDraft = trimmed.isEmpty ? null : text;
    if (existing.draftText == nextDraft) return;
    await _localDb.putChatRoom(_copyRoomWith(
        existing,
        draftText: nextDraft,
        clearDraft: nextDraft == null,
      ),
    );
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  String _lastMessagePreview(
    MessageType type,
    String text,
    String? linkTitle,
  ) {
    if (text.isNotEmpty) return text;
    switch (type) {
      case MessageType.image:
        return '📷 Photo';
      case MessageType.video:
        return '🎥 Video';
      case MessageType.gif:
        return '🎬 GIF';
      case MessageType.sticker:
        return '✨ Sticker';
      case MessageType.linkPreview:
        return '🔗 ${linkTitle?.isNotEmpty == true ? linkTitle : 'Shared post'}';
      default:
        return 'Voice note';
    }
  }

  @override
  Future<void> cancelPendingUpload({
    required String threadId,
    required String messageId,
  }) async {
    _cancelledUploadIds.add(messageId);
    final existing = _localDb.getChatMessage(messageId);
    if (existing == null) return;
    final userId = _supabase.auth.currentUser?.id ?? 'me';

    await _localDb.putChatMessage(
      LocalChatMessage(
        messageId: existing.messageId,
        clientId: existing.clientId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: false,
        isFailed: true,
        mediaUrl: existing.mediaUrl,
        localMediaPath: existing.localMediaPath,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: existing.metadataJson,
      ),
    );
    _notifyLocalChange(userId);
  }

  @override
  Future<void> retryMessage({
    required String threadId,
    required String messageId,
  }) async {
    _cancelledUploadIds.remove(messageId);
    final existing = _localDb.getChatMessage(messageId);
    if (existing == null) return;
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    if (userId == 'me' || threadId == 'ai_coach') return;

    await _localDb.putChatMessage(LocalChatMessage(
        messageId: existing.messageId,
        clientId: existing.clientId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: true,
        isFailed: false,
        mediaUrl: existing.mediaUrl,
        localMediaPath: existing.localMediaPath,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: existing.metadataJson,
      ),
    );
    _notifyLocalChange(userId);

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    Map<String, dynamic> decodedMeta = const {};
    if (existing.metadataJson != null && existing.metadataJson!.isNotEmpty) {
      try {
        final raw = jsonDecode(existing.metadataJson!);
        if (raw is Map<String, dynamic>) decodedMeta = raw;
      } catch (_) {}
    }

    try {
      String? resolvedMediaUrl = existing.mediaUrl;
      if ((existing.type == MessageType.image.name ||
              existing.type == MessageType.video.name) &&
          (resolvedMediaUrl == null || resolvedMediaUrl.isEmpty) &&
          existing.localMediaPath != null &&
          existing.localMediaPath!.isNotEmpty) {
        resolvedMediaUrl = await _uploadLocalChatMedia(
          localPath: existing.localMediaPath!,
          typeStr: existing.type,
        );
        if (_cancelledUploadIds.remove(messageId)) return;
        if (resolvedMediaUrl == null || resolvedMediaUrl.isEmpty) {
          throw Exception('Media upload failed');
        }
      }

      if (_cancelledUploadIds.remove(messageId)) return;

      final serverId = await _sendPayloadToRemote(
        roomId: existing.roomId,
        senderId: userId,
        text: existing.text,
        timeIso: existing.createdAt,
        typeStr: existing.type,
        clientId: existing.messageId,
        mediaUrl: resolvedMediaUrl,
        localMediaPath: existing.localMediaPath,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadata: decodedMeta,
      );

      final resolvedId = serverId ?? existing.messageId;
      if (serverId != null && serverId != existing.messageId) {
        await _localDb.deleteChatMessage(existing.messageId);
      }
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: resolvedId,
          clientId: existing.clientId,
          roomId: existing.roomId,
          text: existing.text,
          senderId: userId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: false,
          isFailed: false,
          mediaUrl: resolvedMediaUrl,
          localMediaPath: existing.localMediaPath,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: existing.metadataJson,
        ),
      );
      _notifyLocalChange(userId);
    } catch (e) {
      debugPrint('[ChatRepository] retryMessage failed: $e');
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: existing.messageId,
          clientId: existing.clientId,
          roomId: existing.roomId,
          text: existing.text,
          senderId: existing.senderId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: false,
          isFailed: true,
          mediaUrl: existing.mediaUrl,
          localMediaPath: existing.localMediaPath,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: existing.metadataJson,
        ),
      );
      _notifyLocalChange(userId);
    }
  }

  Set<String> _collectOrphanedLocalMediaPaths(String threadId) {
    final allMsgs = _localDb.allChatMessages.toList();
    final targetPaths = <String>{};
    for (final m in allMsgs) {
      if (m.roomId != threadId) continue;
      final path = m.localMediaPath?.trim();
      if (path != null && path.isNotEmpty && !path.startsWith('http')) {
        targetPaths.add(path);
      }
    }
    if (targetPaths.isEmpty) return const <String>{};

    // Reference-count across all remaining rooms (e.g. My Pocket forwards)
    for (final m in allMsgs) {
      if (m.roomId == threadId) continue;
      final otherPath = m.localMediaPath?.trim();
      if (otherPath != null && targetPaths.contains(otherPath)) {
        targetPaths.remove(otherPath);
        if (targetPaths.isEmpty) break;
      }
    }
    return targetPaths;
  }

  Future<void> _evictAndUnlinkFiles(Iterable<String> orphanedPaths) async {
    if (kIsWeb) return;
    for (final path in orphanedPaths) {
      try {
        final file = File(path);
        if (await file.exists()) {
          PaintingBinding.instance.imageCache.evict(FileImage(file));
          await file.delete();
        }
      } catch (e) {
        debugPrint('[ChatRepository] Media GC unlink notice for $path: $e');
      }
    }
  }

  @override
  Future<void> deleteThread(
    String threadId, {
    bool deleteForBoth = false,
  }) async {
    if (threadId == 'ai_coach' || threadId == 'pocket') {
      await clearHistory(threadId);
      return;
    }

    final orphanedMedia = _collectOrphanedLocalMediaPaths(threadId);

    await _localDb.deleteChatRoom(threadId);
    final toDelete = _localDb.allChatMessages
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.deleteChatMessage(id);
    }
    await _localStorage.setThreadPinned(threadId, false);
    await _localStorage.setThreadMuted(threadId, false);
    await _localStorage.setThreadUnread(threadId, false);
    await _localStorage.setThreadArchived(threadId, false);

    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      var handledByRpc = false;
      try {
        final res = await _supabase.rpc(
          'delete_chat_history',
          params: {
            'p_room_id': threadId,
            'p_revoke_for_both': deleteForBoth,
          },
        );
        handledByRpc = res == true;
      } catch (_) {}

      if (!handledByRpc) {
        try {
          await _supabase
              .from('chat_participants')
              .delete()
              .eq('roomId', threadId)
              .eq('userId', userId);
        } catch (_) {}
      }
    }

    await _evictAndUnlinkFiles(orphanedMedia);
  }

  @override
  Future<void> clearHistory(String threadId) async {
    final orphanedMedia = _collectOrphanedLocalMediaPaths(threadId);
    final toDelete = _localDb.allChatMessages
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.deleteChatMessage(id);
    }
    await _evictAndUnlinkFiles(orphanedMedia);
    if (threadId == 'pocket') {
      final now = DateTime.now();
      final userId = _supabase.auth.currentUser?.id ?? 'me';
      final existing = _localDb.getChatRoom('pocket');
      await _localDb.putChatRoom(
        LocalChatRoom(
          roomId: 'pocket',
          name: 'My Pocket',
          avatarUrl: existing?.avatarUrl,
          lastMessageText: 'Save notes, links, voice memos & drafts here',
          lastMessageTime: _ChatRepoBase._formatMessageTime(
            now.toIso8601String(),
          ),
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'pocket',
        ),
      );
      await _localDb.putChatMessage(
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
      _notifyLocalChange(userId);
      return;
    }
    if (threadId == 'ai_coach') {
      final now = DateTime.now();
      final welcomeTime = _ChatRepoBase._formatMessageTime(now.toIso8601String());
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: 'I am Cortex, your personal guide and coach.',
          lastMessageTime: welcomeTime,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: 'cortex_welcome',
          roomId: 'ai_coach',
          text: 'Greetings, Explorer. I am Cortex—your personal guide and high-performance coach within Quest. Whether you need strategy for conquering habits, designing your daily routine, analyzing challenges, or unlocking momentum, I am with you.',
          senderId: 'cortex',
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
      _cortexSuggestions
        ..clear()
        ..addAll(const [
          'How do I set goals?',
          'What is Quest?',
          'Help with daily habits',
        ]);
    } else {
      final existingRoom = _localDb.getChatRoom(threadId);
      if (existingRoom != null) {
        await _localDb.putChatRoom(_copyRoomWith(
            existingRoom,
            lastMessageText: '',
            lastMessageTime: '',
            unreadCount: 0,
          ),
        );
      }
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> editMessage({
    required String threadId,
    required String messageId,
    required String newText,
  }) async {
    final existing = _localDb.getChatMessage(messageId);
    final updatedMeta = ChatMessageMetadata.fromDynamic(existing?.metadataJson)
        .copyWith(isEdited: true);
    if (existing != null) {
      await _localDb.putChatMessage(LocalChatMessage(
          messageId: existing.messageId,
          clientId: existing.clientId,
          roomId: existing.roomId,
          text: newText,
          senderId: existing.senderId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: existing.isPending,
          mediaUrl: existing.mediaUrl,
          localMediaPath: existing.localMediaPath,
          fileName: existing.fileName,
          fileSize: existing.fileSize,
          linkTitle: existing.linkTitle,
          linkSubtitle: existing.linkSubtitle,
          linkTargetRoute: existing.linkTargetRoute,
          metadataJson: updatedMeta.toJsonString(),
        ),
      );
    }
    final existingRoom = _localDb.getChatRoom(threadId);
    if (existingRoom != null) {
      final msgs = _localDb.getMessagesForRoom(threadId);
      if (msgs.isEmpty || msgs.last.messageId == messageId) {
        await _localDb.putChatRoom(
          _copyRoomWith(existingRoom, lastMessageText: newText),
        );
      }
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase.from('chat_messages').update({
          'text': newText,
          'metadata': updatedMeta.toJson(),
        }).eq('id', messageId);
      } catch (_) {
        try {
          await _supabase
              .from('chat_messages')
              .update({'text': newText})
              .eq('id', messageId);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> createChatRoom(String otherUserId) async {
    await getOrCreateRoomForUser(otherUserId);
  }
}
