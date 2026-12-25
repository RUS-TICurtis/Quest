part of '../chat_provider.dart';

extension ChatNotifierRoomActionsPart on ChatNotifier {
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  }) async {
    await _repository.votePoll(
      threadId: threadId,
      messageId: messageId,
      optionId: optionId,
    );
  }

  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _repository.pinMessage(threadId: threadId, messageId: messageId);
  }

  Future<void> deleteMessage({
    required String threadId,
    required String messageId,
    bool forEveryone = false,
  }) async {
    await _repository.deleteMessage(
      threadId: threadId,
      messageId: messageId,
      forEveryone: forEveryone,
    );
  }

  Future<void> openRoom(String roomId) async {
    await _repository.openRoom(roomId);
  }

  Future<void> closeRoom(String roomId) async {
    await _repository.closeRoom(roomId);
  }

  Future<bool> loadOlderMessages(String roomId) async {
    return await _repository.loadOlderMessages(roomId);
  }

  Future<void> setTyping(String roomId, bool isTyping) async {
    await _repository.setTyping(roomId, isTyping);
  }

  Future<ScheduledMessage> scheduleMessage({
    required String threadId,
    required String text,
    required DateTime scheduledAt,
    ReplyData? replyTo,
  }) async {
    final res = await _repository.scheduleMessage(
      threadId: threadId,
      text: text,
      scheduledAt: scheduledAt,
      replyTo: replyTo,
    );
    _invalidateScheduled(threadId);
    return res;
  }

  Future<void> cancelScheduledMessage(
    String threadId,
    String scheduledId,
  ) async {
    await _repository.cancelScheduledMessage(scheduledId);
    _invalidateScheduled(threadId);
  }

  Future<void> sendScheduledNow(String threadId, String scheduledId) async {
    await _repository.sendScheduledNow(scheduledId);
    _invalidateScheduled(threadId);
  }

  List<CortexSessionSummary> getCortexSessions() =>
      _repository.getCortexSessions();

  Future<void> startNewCortexSession() => _repository.startNewCortexSession();

  Future<void> resumeCortexSession(String sessionId) =>
      _repository.resumeCortexSession(sessionId);

  Future<void> deleteCortexSession(String sessionId) =>
      _repository.deleteCortexSession(sessionId);
}
