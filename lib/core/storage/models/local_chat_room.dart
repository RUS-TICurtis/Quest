import 'package:hive/hive.dart';

class LocalChatRoom extends HiveObject {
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

class LocalChatRoomAdapter extends TypeAdapter<LocalChatRoom> {
  @override
  final int typeId = 1;

  @override
  LocalChatRoom read(BinaryReader reader) {
    final roomId = reader.readString();
    final name = reader.readString();
    final lastMessageText = reader.readString();
    final lastMessageTime = reader.readString();
    final unreadCount = reader.readInt();
    final isAiCoach = reader.readBool();
    final roomType = reader.availableBytes > 0 ? reader.readString() : 'dm';
    final avatarUrl = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readString() : null)
        : null;
    final userHandle = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readString() : null)
        : null;
    final otherUserId = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readString() : null)
        : null;
    final memberCount = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readInt() : null)
        : null;
    final isArchived =
        reader.availableBytes > 0 ? reader.readBool() : false;
    final draftText = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readString() : null)
        : null;
    final currentUserRole = reader.availableBytes > 0
        ? (reader.readBool() ? reader.readString() : null)
        : null;
    return LocalChatRoom(
      roomId: roomId,
      name: name,
      lastMessageText: lastMessageText,
      lastMessageTime: lastMessageTime,
      unreadCount: unreadCount,
      isAiCoach: isAiCoach,
      roomType: roomType,
      avatarUrl: avatarUrl,
      userHandle: userHandle,
      otherUserId: otherUserId,
      memberCount: memberCount,
      isArchived: isArchived,
      draftText: draftText,
      currentUserRole: currentUserRole,
    );
  }

  @override
  void write(BinaryWriter writer, LocalChatRoom obj) {
    writer.writeString(obj.roomId);
    writer.writeString(obj.name);
    writer.writeString(obj.lastMessageText);
    writer.writeString(obj.lastMessageTime);
    writer.writeInt(obj.unreadCount);
    writer.writeBool(obj.isAiCoach);
    writer.writeString(obj.roomType);
    writer.writeBool(obj.avatarUrl != null);
    if (obj.avatarUrl != null) writer.writeString(obj.avatarUrl!);
    writer.writeBool(obj.userHandle != null);
    if (obj.userHandle != null) writer.writeString(obj.userHandle!);
    writer.writeBool(obj.otherUserId != null);
    if (obj.otherUserId != null) writer.writeString(obj.otherUserId!);
    writer.writeBool(obj.memberCount != null);
    if (obj.memberCount != null) writer.writeInt(obj.memberCount!);
    writer.writeBool(obj.isArchived);
    writer.writeBool(obj.draftText != null);
    if (obj.draftText != null) writer.writeString(obj.draftText!);
    writer.writeBool(obj.currentUserRole != null);
    if (obj.currentUserRole != null) writer.writeString(obj.currentUserRole!);
  }
}
