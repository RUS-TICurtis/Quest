import 'dart:convert';

import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Applies TDLib-inspired incremental Postgres Realtime deltas directly to
/// Drift (`queststore.db`) without triggering full inbox N+1 re-syncs.
class ChatDeltaHandler {
  final LocalDatabaseService localDb;
  final LocalStorageService localStorage;
  final void Function(String userId) notifyLocalChange;
  final Future<void> Function(String roomId, String userId) hydrateMissingRoom;
  final void Function(Map<String, dynamic> record, {required String currentUserId})
      onIncomingMessageNotification;
  final String? Function() getActiveRoomId;

  ChatDeltaHandler({
    required this.localDb,
    required this.localStorage,
    required this.notifyLocalChange,
    required this.hydrateMissingRoom,
    required this.onIncomingMessageNotification,
    required this.getActiveRoomId,
  });

  /// Handles `chat_messages` INSERT / UPDATE / DELETE deltas in-place.
  Future<void> applyMessageDelta(
    PostgresChangePayload payload, {
    required String currentUserId,
  }) async {
    if (payload.eventType == PostgresChangeEvent.delete) {
      final deletedId = payload.oldRecord['id']?.toString();
      if (deletedId != null) {
        await localDb.deleteChatMessage(deletedId);
        notifyLocalChange(currentUserId);
      }
      return;
    }

    final m = payload.newRecord;
    final serverId = m['id']?.toString();
    final roomId = m['roomId']?.toString();
    if (serverId == null || roomId == null || roomId.isEmpty) return;

    final existingRoom = localDb.getChatRoom(roomId);
    final clientId = m['client_id']?.toString();
    LocalChatMessage? existingLocal;
    if (clientId != null && clientId.isNotEmpty) {
      existingLocal = localDb.getChatMessage(clientId);
    }
    existingLocal ??= localDb.getChatMessage(serverId);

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
      isFailed: false,
      mediaUrl: m['media_url'] as String?,
      localMediaPath: existingLocal?.localMediaPath,
      mediaSha256: existingLocal?.mediaSha256,
      transferStatus: existingLocal?.transferStatus ?? 0,
      fileName: m['file_name'] as String?,
      fileSize: (m['file_size'] as num?)?.toInt(),
      linkTitle: m['linkTitle'] as String?,
      linkSubtitle: m['linkSubtitle'] as String?,
      linkTargetRoute: m['linkTargetRoute'] as String?,
      metadataJson:
          meta is Map ? jsonEncode(meta) : (meta is String ? meta : null),
    );
    if (clientId != null && clientId.isNotEmpty && clientId != serverId) {
      await localDb.replaceChatMessage(
        oldMessageId: clientId,
        newMessage: localMsg,
      );
    } else {
      await localDb.putChatMessage(localMsg);
    }

    if (payload.eventType == PostgresChangeEvent.insert) {
      onIncomingMessageNotification(m, currentUserId: currentUserId);
    }

    if (existingRoom == null) {
      await hydrateMissingRoom(roomId, currentUserId);
      notifyLocalChange(currentUserId);
      return;
    }

    final isActiveRoom = getActiveRoomId() == roomId;
    final shouldIncrementUnread =
        payload.eventType == PostgresChangeEvent.insert &&
            !isActiveRoom &&
            localMsg.senderId != currentUserId;

    // Telegram archive rule: unmuted archived chats pop back to the main list
    // when a new incoming message arrives; muted chats stay archived.
    final isMuted = localStorage.getMutedThreadIds().contains(roomId);
    var nextArchived = existingRoom.isArchived;
    if (nextArchived && shouldIncrementUnread && !isMuted) {
      nextArchived = false;
      await localStorage.setThreadArchived(roomId, false);
    }

    await localDb.putChatRoom(
      LocalChatRoom(
        roomId: existingRoom.roomId,
        name: existingRoom.name,
        lastMessageText: localMsg.text.isNotEmpty
            ? localMsg.text
            : existingRoom.lastMessageText,
        lastMessageTime: localMsg.createdAt.isNotEmpty
            ? localMsg.createdAt
            : existingRoom.lastMessageTime,
        unreadCount: isActiveRoom
            ? 0
            : existingRoom.unreadCount + (shouldIncrementUnread ? 1 : 0),
        isAiCoach: existingRoom.isAiCoach,
        roomType: existingRoom.roomType,
        avatarUrl: existingRoom.avatarUrl,
        userHandle: existingRoom.userHandle,
        otherUserId: existingRoom.otherUserId,
        memberCount: existingRoom.memberCount,
        isArchived: nextArchived,
        draftText: existingRoom.draftText,
        currentUserRole: existingRoom.currentUserRole,
      ),
    );
    notifyLocalChange(currentUserId);
  }

  /// Handles `chat_rooms` UPDATE deltas (`updateChatTitle`, `updateChatPhoto`, `updateChatLastMessage`).
  Future<void> applyRoomDelta(
    PostgresChangePayload payload, {
    required String currentUserId,
  }) async {
    if (payload.eventType == PostgresChangeEvent.delete) {
      final roomId = payload.oldRecord['id']?.toString();
      if (roomId != null) {
        await localDb.deleteChatRoom(roomId);
        notifyLocalChange(currentUserId);
      }
      return;
    }

    final row = payload.newRecord;
    final roomId = row['id']?.toString();
    if (roomId == null || roomId.isEmpty) return;

    final existing = localDb.getChatRoom(roomId);
    if (existing == null) return;

    final isDm = existing.roomType == 'dm';
    final updatedName = isDm
        ? existing.name
        : ((row['name'] as String?)?.trim().isNotEmpty == true
            ? (row['name'] as String).trim()
            : existing.name);
    final updatedAvatar = isDm
        ? existing.avatarUrl
        : ((row['avatarUrl'] ?? row['avatar_url']) as String? ??
            existing.avatarUrl);

    await localDb.putChatRoom(
      LocalChatRoom(
        roomId: existing.roomId,
        name: updatedName,
        lastMessageText:
            (row['lastMessageText'] as String?) ?? existing.lastMessageText,
        lastMessageTime:
            (row['lastMessageTime'] as String?) ?? existing.lastMessageTime,
        unreadCount: existing.unreadCount,
        isAiCoach: existing.isAiCoach,
        roomType: (row['room_type'] as String?) ?? existing.roomType,
        avatarUrl: updatedAvatar,
        userHandle: (row['handle'] as String?) ?? existing.userHandle,
        otherUserId: existing.otherUserId,
        memberCount: existing.memberCount,
        isArchived: existing.isArchived,
        draftText: existing.draftText,
        currentUserRole: existing.currentUserRole,
      ),
    );
    notifyLocalChange(currentUserId);
  }

  /// Handles `chat_participants` deltas for the current user (`updateChatReadInbox`, archive, role).
  Future<void> applyParticipantDelta(
    PostgresChangePayload payload, {
    required String currentUserId,
  }) async {
    if (payload.eventType == PostgresChangeEvent.delete) {
      final roomId = payload.oldRecord['roomId']?.toString();
      if (roomId != null) {
        await localDb.deleteChatRoom(roomId);
        notifyLocalChange(currentUserId);
      }
      return;
    }

    final row = payload.newRecord;
    final roomId = row['roomId']?.toString();
    if (roomId == null || roomId.isEmpty) return;

    final existing = localDb.getChatRoom(roomId);
    if (existing == null) {
      await hydrateMissingRoom(roomId, currentUserId);
      notifyLocalChange(currentUserId);
      return;
    }

    final isArchived = row.containsKey('is_archived')
        ? (row['is_archived'] == true)
        : existing.isArchived;
    if (row.containsKey('is_archived')) {
      await localStorage.setThreadArchived(roomId, isArchived);
    }

    final rawUnread = (row['unread_count'] as num?)?.toInt();
    final effectiveUnread = getActiveRoomId() == roomId
        ? 0
        : (rawUnread ?? existing.unreadCount);

    await localDb.putChatRoom(
      LocalChatRoom(
        roomId: existing.roomId,
        name: existing.name,
        lastMessageText: existing.lastMessageText,
        lastMessageTime: existing.lastMessageTime,
        unreadCount: effectiveUnread,
        isAiCoach: existing.isAiCoach,
        roomType: existing.roomType,
        avatarUrl: existing.avatarUrl,
        userHandle: existing.userHandle,
        otherUserId: existing.otherUserId,
        memberCount: existing.memberCount,
        isArchived: isArchived,
        draftText: existing.draftText,
        currentUserRole: (row['role'] as String?) ?? existing.currentUserRole,
      ),
    );
    notifyLocalChange(currentUserId);
  }
}
