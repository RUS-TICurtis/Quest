part of '../chat_repository.dart';

mixin _ChatScheduledCortexPart on _ChatRepoBase {
  @override
  Future<void> _handleCortexInteraction(
    String userPrompt,
    String userId, {
    String? audioFilePath,
  }) async {
    _typingController.add({'ai_coach': true});
    try {
      final history = _localDb.allChatMessages
          .where((m) => m.roomId == 'ai_coach')
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final now = DateTime.now();
      final replyId = 'cortex_${now.millisecondsSinceEpoch}';
      final createdAtIso = now.toIso8601String();

      final res = await _cortexService.generateResponse(
        history: history,
        userPrompt: userPrompt,
        coachingStyle: _localStorage.getCortexCoachingStyle(),
        audioFilePath: audioFilePath,
        onStreamChunk: (partial) {
          if (partial.isEmpty) return;
          _typingController.add({'ai_coach': false});
          _localDb.putChatMessage(LocalChatMessage(
              messageId: replyId,
              roomId: 'ai_coach',
              text: partial,
              senderId: 'cortex',
              createdAt: createdAtIso,
              type: 'text',
              isPending: true,
            ),
          );
          _notifyLocalChange(userId);
        },
      );

      final cortexMsg = LocalChatMessage(
        messageId: replyId,
        roomId: 'ai_coach',
        text: res.reply,
        senderId: 'cortex',
        createdAt: createdAtIso,
        type: 'text',
        isPending: false,
      );

      await _localDb.putChatMessage(cortexMsg);

      final timeStr = _ChatRepoBase._formatMessageTime(now.toIso8601String());
      await _localDb.putChatRoom(LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex - AI Guide',
          lastMessageText: res.reply,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );

      if (res.suggestions.isNotEmpty) {
        _cortexSuggestions.clear();
        _cortexSuggestions.addAll(res.suggestions);
      }

      _notifyLocalChange(userId);
    } catch (e) {
      debugPrint('[ChatRepository] Cortex interaction error: $e');
    } finally {
      _typingController.add({'ai_coach': false});
    }
  }

  @override
  Future<ScheduledMessage> scheduleMessage({
    required String threadId,
    required String text,
    required DateTime scheduledAt,
    ReplyData? replyTo,
  }) async {
    final userId = _resolveUserId();
    final metadata = <String, dynamic>{};
    if (replyTo != null) {
      metadata['replyTo'] = replyTo.toJson();
    }

    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        final row = await _supabase
            .from('scheduled_messages')
            .insert({
              'room_id': threadId,
              'sender_id': userId,
              'text': text,
              'type': 'text',
              'metadata': metadata,
              'scheduled_at': scheduledAt.toUtc().toIso8601String(),
              'status': 'pending',
            })
            .select()
            .single();
        return ScheduledMessage.fromJson(row);
      } catch (e) {
        debugPrint('[ChatRepository] scheduleMessage fallback: $e');
      }
    }

    final local = ScheduledMessage(
      id: 'sched_${DateTime.now().microsecondsSinceEpoch}_${_localScheduledFallback.length}',
      roomId: threadId,
      text: text,
      scheduledAt: scheduledAt,
      status: 'pending',
    );
    _localScheduledFallback.add(local);
    return local;
  }

  @override
  Future<List<ScheduledMessage>> getScheduledMessages(String threadId) async {
    final userId = _resolveUserId();
    if (userId != 'me' && threadId != 'ai_coach') {
      try {
        final rows = await _supabase
            .from('scheduled_messages')
            .select()
            .eq('room_id', threadId)
            .eq('sender_id', userId)
            .eq('status', 'pending')
            .order('scheduled_at', ascending: true);
        return (rows as List)
            .cast<Map<String, dynamic>>()
            .map(ScheduledMessage.fromJson)
            .toList();
      } catch (_) {}
    }
    return _localScheduledFallback
        .where((m) => m.roomId == threadId && m.status == 'pending')
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  }

  @override
  Future<void> cancelScheduledMessage(String scheduledId) async {
    _localScheduledFallback.removeWhere((m) => m.id == scheduledId);
    final userId = _resolveUserId();
    if (userId != 'me' && !scheduledId.startsWith('sched_')) {
      try {
        await _supabase
            .from('scheduled_messages')
            .update({'status': 'cancelled'})
            .eq('id', scheduledId)
            .eq('sender_id', userId);
      } catch (_) {}
    }
  }

  @override
  List<CortexSessionSummary> getCortexSessions() {
    final histRooms = _localDb.allChatRooms
        .where((r) => r.roomId.startsWith('ai_coach_hist_'))
        .toList()
      ..sort((a, b) => b.roomId.compareTo(a.roomId));

    return histRooms.map((r) {
      final msgs = _localDb.allChatMessages
          .where((m) => m.roomId == r.roomId)
          .toList();
      return CortexSessionSummary(
        sessionId: r.roomId,
        title: r.name,
        preview: r.lastMessageText,
        timeLabel: r.lastMessageTime,
        messageCount: msgs.length,
      );
    }).toList();
  }

  @override
  Future<void> startNewCortexSession() async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final currentMsgs = _localDb.allChatMessages
        .where((m) => m.roomId == 'ai_coach' && m.messageId != 'cortex_welcome')
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (currentMsgs.isNotEmpty) {
      final now = DateTime.now();
      final archiveId = 'ai_coach_hist_${now.millisecondsSinceEpoch}';
      final firstUser = currentMsgs.firstWhere(
        (m) => m.senderId != 'cortex' && m.senderId != 'cortex_bot',
        orElse: () => currentMsgs.first,
      );
      final title = firstUser.text.trim().length > 36
          ? '${firstUser.text.trim().substring(0, 36)}…'
          : (firstUser.text.trim().isNotEmpty
              ? firstUser.text.trim()
              : 'Cortex Session');
      final last = currentMsgs.last;

      await _localDb.putChatRoom(
        LocalChatRoom(
          roomId: archiveId,
          name: title,
          lastMessageText: last.text,
          lastMessageTime: _ChatRepoBase._formatMessageTime(last.createdAt),
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      for (final m in currentMsgs) {
        await _localDb.putChatMessage(
          LocalChatMessage(
            messageId: '${archiveId}_${m.messageId}',
            roomId: archiveId,
            text: m.text,
            senderId: m.senderId,
            createdAt: m.createdAt,
            type: m.type,
            isPending: false,
            mediaUrl: m.mediaUrl,
            localMediaPath: m.localMediaPath,
            metadataJson: m.metadataJson,
          ),
        );
      }
    }

    await clearHistory('ai_coach');
    _notifyLocalChange(userId);
  }

  @override
  Future<void> resumeCortexSession(String sessionId) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    final archivedMsgs = _localDb.allChatMessages
        .where((m) => m.roomId == sessionId)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (archivedMsgs.isEmpty) return;

    // Archive current active Cortex session before swapping
    await startNewCortexSession();

    // Clear welcome & restore archived messages into active `ai_coach`
    for (final existing in _localDb.allChatMessages
        .where((e) => e.roomId == 'ai_coach')
        .toList()) {
      await _localDb.deleteChatMessage(existing.messageId);
    }
    for (final m in archivedMsgs) {
      await _localDb.putChatMessage(
        LocalChatMessage(
          messageId: m.messageId.replaceFirst('${sessionId}_', ''),
          roomId: 'ai_coach',
          text: m.text,
          senderId: m.senderId,
          createdAt: m.createdAt,
          type: m.type,
          isPending: false,
          mediaUrl: m.mediaUrl,
          localMediaPath: m.localMediaPath,
          metadataJson: m.metadataJson,
        ),
      );
    }

    final last = archivedMsgs.last;
    await _localDb.putChatRoom(
      LocalChatRoom(
        roomId: 'ai_coach',
        name: 'Cortex - AI Guide',
        lastMessageText: last.text,
        lastMessageTime: _ChatRepoBase._formatMessageTime(last.createdAt),
        unreadCount: 0,
        isAiCoach: true,
      ),
    );
    await deleteCortexSession(sessionId);
    _notifyLocalChange(userId);
  }

  @override
  Future<void> deleteCortexSession(String sessionId) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    for (final existing in _localDb.allChatMessages
        .where((e) => e.roomId == sessionId)
        .toList()) {
      await _localDb.deleteChatMessage(existing.messageId);
    }
    await _localDb.deleteChatRoom(sessionId);
    _notifyLocalChange(userId);
  }

  @override
  Future<void> sendScheduledNow(String scheduledId) async {
    final localIdx =
        _localScheduledFallback.indexWhere((m) => m.id == scheduledId);
    if (localIdx != -1) {
      final msg = _localScheduledFallback.removeAt(localIdx);
      await sendMessage(threadId: msg.roomId, text: msg.text);
      return;
    }
    final userId = _resolveUserId();
    if (userId == 'me') return;
    try {
      final row = await _supabase
          .from('scheduled_messages')
          .select()
          .eq('id', scheduledId)
          .eq('sender_id', userId)
          .maybeSingle();
      if (row == null) return;
      final msg = ScheduledMessage.fromJson(row);
      await sendMessage(threadId: msg.roomId, text: msg.text);
      await _supabase
          .from('scheduled_messages')
          .update({'status': 'sent'})
          .eq('id', scheduledId)
          .eq('sender_id', userId);
    } catch (e) {
      debugPrint('[ChatRepository] sendScheduledNow error: $e');
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final networkInfo = ref.watch(networkInfoProvider);
  final localDb = ref.watch(localDatabaseProvider);
  final localStorage = ref.watch(localStorageServiceProvider);
  return SupabaseChatRepository(
    Supabase.instance.client,
    networkInfo,
    localDb,
    localStorage,
  );
});
