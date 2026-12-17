/// Plain Dart model for a cached chat room (persisted in Drift `chat_rooms`).
class LocalChatRoom {
  String roomId;
  String name;
  String lastMessageText;
  String lastMessageTime;
  int unreadCount;
  bool isAiCoach;
  String roomType; // 'dm', 'group', 'channel', 'community', 'event'
  String? avatarUrl;
  String? userHandle;
  String? otherUserId;
  int? memberCount;
  bool isArchived;
  String? draftText;
  String? currentUserRole;

  LocalChatRoom({
    required this.roomId,
    required this.name,
    required this.lastMessageText,
    required this.lastMessageTime,
    required this.unreadCount,
    required this.isAiCoach,
    this.roomType = 'dm',
    this.avatarUrl,
    this.userHandle,
    this.otherUserId,
    this.memberCount,
    this.isArchived = false,
    this.draftText,
    this.currentUserRole,
  });
}
