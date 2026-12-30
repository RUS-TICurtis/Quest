import 'dart:async';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_history_sheet.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/data/models/scheduled_message.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';
import 'chat_provider.dart';

class ChatAvatarUploadException implements Exception {
  const ChatAvatarUploadException();
}

class ChatAuthenticationException implements Exception {
  const ChatAuthenticationException();
}

abstract class ChatRepository {
  Stream<List<ChatThread>> getThreadsStream();
  void recordPresenceActivity();
  Future<void> sendMessage({
    required String threadId,
    required String text,
    MessageType type = MessageType.text,
    int voiceDurationSeconds = 0,
    String? audioDuration,
    List<double>? waveform,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    ReplyData? replyTo,
    String? mediaUrl,
    String? localMediaPath,
    String? fileName,
    int? fileSize,
    PollData? pollData,
    ChatMessageMetadata? metadata,
  });
  Future<String> getOrCreateRoomForUser(String otherUserId);
  Future<String> getOrCreateContextRoom({
    required String contextId,
    required String title,
    required String roomType,
  });
  Future<String> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatarUrl,
  });
  Future<String> createChannel({
    required String name,
    required String handle,
    String? description,
    String? avatarUrl,
  });
  Future<bool> checkHandleAvailability(String handle);
  Future<String?> uploadContainerAvatar(String localPath);
  Future<String> createContainer(ContainerCreationConfig config);
  Future<void> sendVoiceNote(
    String threadId, {
    int durationSeconds = 5,
    String? filePath,
    List<double>? waveform,
  });
  Future<void> markThreadRead(String threadId);
  Future<void> markThreadUnread(String threadId);
  Future<void> togglePinThread(String threadId);
  Future<void> toggleMuteThread(String threadId);
  Future<void> toggleArchiveThread(String threadId);
  Future<void> saveDraft(String threadId, String text);
  Future<void> retryMessage({
    required String threadId,
    required String messageId,
  });
  Future<void> cancelPendingUpload({
    required String threadId,
    required String messageId,
  });
  Future<void> deleteThread(String threadId, {bool deleteForBoth = false});
  Future<void> clearHistory(String threadId);
  Future<void> editMessage({
    required String threadId,
    required String messageId,
    required String newText,
  });
  Future<void> createChatRoom(String otherUserId);
  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  });
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  });
  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  });
  Future<void> deleteMessage({
    required String threadId,
    required String messageId,
    bool forEveryone = false,
  });
  Future<void> openRoom(String roomId);
  Future<void> closeRoom(String roomId);
  List<CortexSessionSummary> getCortexSessions();
  Future<void> startNewCortexSession();
  Future<void> resumeCortexSession(String sessionId);
  Future<void> deleteCortexSession(String sessionId);
  Future<bool> loadOlderMessages(String roomId);
  Future<void> setTyping(String roomId, bool isTyping);
  Stream<bool> isPeerTypingStream(String roomId);
  Future<List<RoomParticipant>> getRoomParticipants(String roomId);
  Future<ScheduledMessage> scheduleMessage({
    required String threadId,
    required String text,
    required DateTime scheduledAt,
    ReplyData? replyTo,
  });
  Future<List<ScheduledMessage>> getScheduledMessages(String threadId);
  Future<void> cancelScheduledMessage(String scheduledId);
  Future<void> sendScheduledNow(String scheduledId);
}
