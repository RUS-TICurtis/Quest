import 'package:drift/drift.dart';

/// Relational Drift table for local chat rooms (DMs, groups, channels, communities, events).
class ChatRooms extends Table {
  TextColumn get roomId => text()();
  TextColumn get name => text()();
  TextColumn get lastMessageText => text().withDefault(const Constant(''))();
  TextColumn get lastMessageTime => text().withDefault(const Constant(''))();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isAiCoach => boolean().withDefault(const Constant(false))();
  TextColumn get roomType => text().withDefault(const Constant('dm'))();
  TextColumn get avatarUrl => text().nullable()();
  TextColumn get userHandle => text().nullable()();
  TextColumn get otherUserId => text().nullable()();
  IntColumn get memberCount => integer().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get draftText => text().nullable()();
  TextColumn get currentUserRole => text().nullable()();

  @override
  Set<Column> get primaryKey => {roomId};
}

/// Relational Drift table for local chat messages with indexed pagination and FTS5 sync.
@TableIndex(name: 'idx_chat_messages_room_created', columns: {#roomId, #createdAt})
@TableIndex(name: 'idx_chat_messages_pending', columns: {#isPending})
class ChatMessages extends Table {
  TextColumn get messageId => text()();
  TextColumn get clientId => text().nullable()();
  TextColumn get roomId => text()();
  TextColumn get textContent => text().withDefault(const Constant(''))();
  TextColumn get senderId => text()();
  TextColumn get createdAt => text()();
  TextColumn get type => text().withDefault(const Constant('text'))();
  BoolColumn get isPending => boolean().withDefault(const Constant(false))();
  TextColumn get mediaUrl => text().nullable()();
  TextColumn get localMediaPath => text().nullable()();
  TextColumn get mediaSha256 => text().nullable()();
  IntColumn get transferStatus => integer().withDefault(const Constant(0))();
  TextColumn get fileName => text().nullable()();
  IntColumn get fileSize => integer().nullable()();
  TextColumn get linkTitle => text().nullable()();
  TextColumn get linkSubtitle => text().nullable()();
  TextColumn get linkTargetRoute => text().nullable()();
  TextColumn get metadataJson => text().nullable()();
  BoolColumn get isFailed => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {messageId};
}
