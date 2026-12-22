import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_history_sheet.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/data/models/scheduled_message.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';

enum MessageType {
  text,
  voice,
  voiceNote,
  linkPreview,
  image,
  video,
  gif,
  sticker,
  file,
  poll,
  roundVideo,
  location,
  profileCard,
  system,
}

class ChatMessage {
  final String id;
  final String? clientId;
  final String text;
  final bool isMe;
  final String time;
  final MessageType type;
  final int voiceDurationSeconds;
  final String? audioDuration;
  final List<double>? waveform;
  final String? linkTitle;
  final String? linkSubtitle;
  final String? linkTargetRoute;
  final DateTime? sentAt;
  final MessageStatus? status;
  final ReplyData? replyTo;
  final List<BubbleReaction> reactions;
  final String? mediaUrl;
  final String? fileName;
  final int? fileSize;
  final PollData? pollData;
  final bool isPinned;
  final String? senderName;
  final ChatMessageMetadata metadata;

  ChatMessage({
    required this.id,
    this.clientId,
    required this.text,
    required this.isMe,
    required this.time,
    this.type = MessageType.text,
    this.voiceDurationSeconds = 0,
    this.audioDuration,
    this.waveform,
    this.linkTitle,
    this.linkSubtitle,
    this.linkTargetRoute,
    this.sentAt,
    this.status,
    this.replyTo,
    this.reactions = const [],
    this.mediaUrl,
    this.fileName,
    this.fileSize,
    this.pollData,
    this.isPinned = false,
    this.senderName,
    this.metadata = ChatMessageMetadata.empty,
  });

  String get message => text;
  String? get linkDescription => linkSubtitle;
  String? get linkUrl => linkTargetRoute;

  ChatMessage copyWith({
    String? id,
    String? clientId,
    String? text,
    bool? isMe,
    String? time,
    MessageType? type,
    int? voiceDurationSeconds,
    String? audioDuration,
    List<double>? waveform,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    DateTime? sentAt,
    MessageStatus? status,
    ReplyData? replyTo,
    List<BubbleReaction>? reactions,
    String? mediaUrl,
    String? fileName,
    int? fileSize,
    PollData? pollData,
    bool? isPinned,
    String? senderName,
    ChatMessageMetadata? metadata,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      text: text ?? this.text,
      isMe: isMe ?? this.isMe,
      time: time ?? this.time,
      type: type ?? this.type,
      voiceDurationSeconds: voiceDurationSeconds ?? this.voiceDurationSeconds,
      audioDuration: audioDuration ?? this.audioDuration,
      waveform: waveform ?? this.waveform,
      linkTitle: linkTitle ?? this.linkTitle,
      linkSubtitle: linkSubtitle ?? this.linkSubtitle,
      linkTargetRoute: linkTargetRoute ?? this.linkTargetRoute,
      sentAt: sentAt ?? this.sentAt,
      status: status ?? this.status,
      replyTo: replyTo ?? this.replyTo,
      reactions: reactions ?? this.reactions,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      pollData: pollData ?? this.pollData,
      isPinned: isPinned ?? this.isPinned,
      senderName: senderName ?? this.senderName,
      metadata: metadata ?? this.metadata,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      text: json['text'] as String,
      isMe: json['isMe'] as bool,
      time: json['time'] as String,
      type: MessageType.values.firstWhere(
        (e) => e.toString() == 'MessageType.${json['type']}',
        orElse: () => MessageType.text,
      ),
      voiceDurationSeconds: json['voiceDurationSeconds'] as int? ?? 0,
      audioDuration: json['audioDuration'] as String?,
      waveform: (json['waveform'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
      linkTitle: json['linkTitle'] as String?,
      linkSubtitle: json['linkSubtitle'] as String?,
      linkTargetRoute: json['linkTargetRoute'] as String?,
      mediaUrl: json['mediaUrl'] as String?,
      fileName: json['fileName'] as String?,
      fileSize: json['fileSize'] as int?,
      isPinned: json['isPinned'] as bool? ?? false,
      senderName: json['senderName'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'isMe': isMe,
      'time': time,
      'type': type.toString().split('.').last,
      'voiceDurationSeconds': voiceDurationSeconds,
      'audioDuration': audioDuration,
      'waveform': waveform,
      'linkTitle': linkTitle,
      'linkSubtitle': linkSubtitle,
      'linkTargetRoute': linkTargetRoute,
      'mediaUrl': mediaUrl,
      'fileName': fileName,
      'fileSize': fileSize,
      'isPinned': isPinned,
      'senderName': senderName,
    };
  }
}

class ChatThread {
  final String id;
  final String title;
  final String subtitle;
  final String time;
  final int unread;
  final bool isAiCoach;
  final List<ChatMessage> messages;
  final List<String> aiSuggestions;
  final bool isMuted;
  final bool isPinned;
  final bool isChannel;
  final bool isGroup;
  final int? memberCount;
  final String? userHandle;
  final String? avatarUrl;
  final String? otherUserId;
  final bool isOnline;
  final bool isAway;
  final String? lastSeenText;
  final String? pinnedMessageText;
  final bool isArchived;
  final String? draftText;
  final String? currentUserRole;

  ChatThread({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.unread,
    this.isAiCoach = false,
    required this.messages,
    this.aiSuggestions = const [],
    this.isMuted = false,
    this.isPinned = false,
    this.isChannel = false,
    this.isGroup = false,
    this.memberCount,
    this.userHandle,
    this.avatarUrl,
    this.otherUserId,
    this.isOnline = false,
    this.isAway = false,
    this.lastSeenText,
    this.pinnedMessageText,
    this.isArchived = false,
    this.draftText,
    this.currentUserRole,
  });

  String get name => title;
  String get lastMessage => subtitle;
  int get unreadCount => unread;
  bool get isAiGuide => isAiCoach;

  /// Broadcast channels allow posting only for creators or admins (or legacy rooms where role is unset).
  bool get canSendMessages =>
      !isChannel ||
      currentUserRole == null ||
      currentUserRole == 'creator' ||
      currentUserRole == 'admin';

  ChatThread copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? time,
    int? unread,
    bool? isAiCoach,
    List<ChatMessage>? messages,
    List<String>? aiSuggestions,
    bool? isMuted,
    bool? isPinned,
    bool? isChannel,
    bool? isGroup,
    int? memberCount,
    String? userHandle,
    String? avatarUrl,
    String? otherUserId,
    bool? isOnline,
    bool? isAway,
    String? lastSeenText,
    String? pinnedMessageText,
    bool? isArchived,
    String? draftText,
    String? currentUserRole,
  }) {
    return ChatThread(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      time: time ?? this.time,
      unread: unread ?? this.unread,
      isAiCoach: isAiCoach ?? this.isAiCoach,
      messages: messages ?? this.messages,
      aiSuggestions: aiSuggestions ?? this.aiSuggestions,
      isMuted: isMuted ?? this.isMuted,
      isPinned: isPinned ?? this.isPinned,
      isChannel: isChannel ?? this.isChannel,
      isGroup: isGroup ?? this.isGroup,
      memberCount: memberCount ?? this.memberCount,
      userHandle: userHandle ?? this.userHandle,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      otherUserId: otherUserId ?? this.otherUserId,
      isOnline: isOnline ?? this.isOnline,
      isAway: isAway ?? this.isAway,
      lastSeenText: lastSeenText ?? this.lastSeenText,
      pinnedMessageText: pinnedMessageText ?? this.pinnedMessageText,
      isArchived: isArchived ?? this.isArchived,
      draftText: draftText ?? this.draftText,
      currentUserRole: currentUserRole ?? this.currentUserRole,
    );
  }

  factory ChatThread.fromJson(Map<String, dynamic> json) {
    return ChatThread(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      time: json['time'] as String,
      unread: json['unread'] as int? ?? 0,
      isAiCoach: json['isAiCoach'] as bool? ?? false,
      messages:
          (json['messages'] as List<dynamic>?)
              ?.map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      aiSuggestions:
          (json['aiSuggestions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
      isMuted: json['isMuted'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      isChannel: json['isChannel'] as bool? ?? false,
      isGroup: json['isGroup'] as bool? ?? false,
      memberCount: json['memberCount'] as int?,
      userHandle: json['userHandle'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      otherUserId: json['otherUserId'] as String?,
      isOnline: json['isOnline'] as bool? ?? false,
      isAway: json['isAway'] as bool? ?? false,
      lastSeenText: json['lastSeenText'] as String?,
      pinnedMessageText: json['pinnedMessageText'] as String?,
      isArchived: json['isArchived'] as bool? ?? false,
      draftText: json['draftText'] as String?,
      currentUserRole: json['currentUserRole'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'time': time,
      'unread': unread,
      'isAiCoach': isAiCoach,
      'messages': messages.map((e) => e.toJson()).toList(),
      'aiSuggestions': aiSuggestions,
      'isMuted': isMuted,
      'isPinned': isPinned,
      'isChannel': isChannel,
      'isGroup': isGroup,
      'memberCount': memberCount,
      'userHandle': userHandle,
      'avatarUrl': avatarUrl,
      'otherUserId': otherUserId,
      'isOnline': isOnline,
      'isAway': isAway,
      'lastSeenText': lastSeenText,
      'pinnedMessageText': pinnedMessageText,
      'isArchived': isArchived,
      'draftText': draftText,
      'currentUserRole': currentUserRole,
    };
  }
}

class ChatState {
  final List<ChatThread> threads;

  ChatState({required this.threads});

  ChatThread? getThreadById(String id) {
    if (id.isEmpty) return null;
    try {
      final cleanId = id.replaceAll(RegExp(r'^t'), '');
      return threads.firstWhere(
        (t) => t.id == id || t.id == cleanId || 't${t.id}' == id,
      );
    } catch (_) {
      return null;
    }
  }

  ChatState copyWith({List<ChatThread>? threads}) {
    return ChatState(threads: threads ?? this.threads);
  }
}

class ChatNotifier extends StreamNotifier<ChatState> {
  late final ChatRepository _repository;

  @override
  Stream<ChatState> build() {
    _repository = ref.watch(chatRepositoryProvider);
    return _repository.getThreadsStream().map(
      (threads) => ChatState(threads: threads),
    );
  }

  ChatThread? getThreadById(String id) {
    return state.value?.getThreadById(id);
  }

  void recordPresenceActivity() => _repository.recordPresenceActivity();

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
    String? fileName,
    int? fileSize,
    PollData? pollData,
    String? replyToSender,
    String? replyToText,
    ChatMessageMetadata? metadata,
  }) async {
    await _repository.sendMessage(
      threadId: threadId,
      text: text,
      type: type,
      voiceDurationSeconds: voiceDurationSeconds,
      audioDuration: audioDuration,
      waveform: waveform,
      linkTitle: linkTitle,
      linkSubtitle: linkSubtitle,
      linkTargetRoute: linkTargetRoute,
      replyTo: replyTo,
      mediaUrl: mediaUrl,
      fileName: fileName,
      fileSize: fileSize,
      pollData: pollData,
      metadata: metadata,
    );
  }

  Future<String> getOrCreateRoomForUser(String otherUserId) async {
    return await _repository.getOrCreateRoomForUser(otherUserId);
  }

  Future<String> getOrCreateContextRoom({
    required String contextId,
    required String title,
    required String roomType,
  }) async {
    return await _repository.getOrCreateContextRoom(
      contextId: contextId,
      title: title,
      roomType: roomType,
    );
  }

  Future<String> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatarUrl,
  }) async {
    return await _repository.createGroupChat(
      name: name,
      memberUserIds: memberUserIds,
      avatarUrl: avatarUrl,
    );
  }

  Future<String> createChannel({
    required String name,
    required String handle,
    String? description,
    String? avatarUrl,
  }) async {
    return await _repository.createChannel(
      name: name,
      handle: handle,
      description: description,
      avatarUrl: avatarUrl,
    );
  }

  Future<bool> checkHandleAvailability(String handle) async {
    return await _repository.checkHandleAvailability(handle);
  }

  Future<String> createContainer(ContainerCreationConfig config) async {
    return await _repository.createContainer(config);
  }

  Future<void> sendVoiceNote(
    String threadId, {
    int durationSeconds = 5,
    String? filePath,
    List<double>? waveform,
  }) async {
    await _repository.sendVoiceNote(
      threadId,
      durationSeconds: durationSeconds,
      filePath: filePath,
      waveform: waveform,
    );
  }

  Future<void> sendLocationPin(
    String threadId, {
    required double lat,
    required double lng,
    required String label,
  }) async {
    await _repository.sendMessage(
      threadId: threadId,
      text: '📍 $label',
      type: MessageType.location,
      metadata: ChatMessageMetadata(
        latitude: lat,
        longitude: lng,
        locationLabel: label,
      ),
    );
  }

  Future<void> sendProfileCard(
    String threadId, {
    required String userId,
    required String name,
    String? avatarUrl,
  }) async {
    await _repository.sendMessage(
      threadId: threadId,
      text: '👤 $name',
      type: MessageType.profileCard,
      metadata: ChatMessageMetadata(
        sharedProfileId: userId,
        sharedProfileName: name,
        sharedProfileAvatar: avatarUrl,
      ),
    );
  }

  Future<void> markThreadRead(String threadId) async {
    await _repository.markThreadRead(threadId);
  }

  Future<void> markThreadUnread(String threadId) async {
    await _repository.markThreadUnread(threadId);
  }

  Future<void> togglePinThread(String threadId) async {
    await _repository.togglePinThread(threadId);
  }

  Future<void> toggleMuteThread(String threadId) async {
    await _repository.toggleMuteThread(threadId);
  }

  Future<void> toggleArchiveThread(String threadId) async {
    await _repository.toggleArchiveThread(threadId);
  }

  Future<void> saveDraft(String threadId, String text) async {
    await _repository.saveDraft(threadId, text);
  }

  Future<void> retryMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _repository.retryMessage(threadId: threadId, messageId: messageId);
  }

  Future<void> deleteThread(String threadId) async {
    await _repository.deleteThread(threadId);
  }

  Future<void> clearHistory(String threadId) async {
    await _repository.clearHistory(threadId);
  }

  Future<void> editMessage({
    required String threadId,
    required String messageId,
    required String newText,
  }) async {
    await _repository.editMessage(
      threadId: threadId,
      messageId: messageId,
      newText: newText,
    );
  }

  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    await _repository.toggleReaction(
      threadId: threadId,
      messageId: messageId,
      emoji: emoji,
    );
  }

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
    ref.invalidate(scheduledMessagesProvider(threadId));
    return res;
  }

  Future<void> cancelScheduledMessage(String threadId, String scheduledId) async {
    await _repository.cancelScheduledMessage(scheduledId);
    ref.invalidate(scheduledMessagesProvider(threadId));
  }

  Future<void> sendScheduledNow(String threadId, String scheduledId) async {
    await _repository.sendScheduledNow(scheduledId);
    ref.invalidate(scheduledMessagesProvider(threadId));
  }

  List<CortexSessionSummary> getCortexSessions() =>
      _repository.getCortexSessions();

  Future<void> startNewCortexSession() => _repository.startNewCortexSession();

  Future<void> resumeCortexSession(String sessionId) =>
      _repository.resumeCortexSession(sessionId);

  Future<void> deleteCortexSession(String sessionId) =>
      _repository.deleteCortexSession(sessionId);
}

final chatProvider = StreamNotifierProvider<ChatNotifier, ChatState>(() {
  return ChatNotifier();
});

final isPeerTypingProvider = StreamProvider.family<bool, String>((ref, roomId) {
  return ref.watch(chatRepositoryProvider).isPeerTypingStream(roomId);
});

final roomParticipantsProvider =
    FutureProvider.family.autoDispose<List<RoomParticipant>, String>(
  (ref, roomId) =>
      ref.watch(chatRepositoryProvider).getRoomParticipants(roomId),
);

final scheduledMessagesProvider =
    FutureProvider.family.autoDispose<List<ScheduledMessage>, String>(
  (ref, roomId) =>
      ref.watch(chatRepositoryProvider).getScheduledMessages(roomId),
);
