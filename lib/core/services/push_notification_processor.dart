import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';

/// Outcome of processing a [PushPayload] through [PushNotificationProcessor].
enum PushProcessOutcome {
  displayed,
  handledSilent,
  openedRoute,
  droppedUserMismatch,
  droppedDuplicateAnnouncement,
  ignoredEmpty,
}

/// Pure, testable processor for incoming Quest push notifications.
///
/// Enforces:
/// 1. Multi-account `userId` guard
/// 2. Silent service notification side-effects (`READ_HISTORY`,
///    `MESSAGE_DELETED`, `MESSAGE_MUTED`, `SESSION_REVOKE`)
/// 3. 7-day `MESSAGE_ANNOUNCEMENT` deduplication
/// 4. Visible notification display and tap route delegation
class PushNotificationProcessor {
  final LocalStorageService localStorage;
  final String? Function() getCurrentUserId;
  final Future<void> Function({
    required String senderName,
    required String preview,
    String? roomId,
    String? payload,
  })? showChatNotification;
  final Future<void> Function({
    required String title,
    required String body,
    String? payload,
  })? showGeneralNotification;
  final Future<void> Function({
    required String callId,
    required String callerName,
    required bool isVideo,
    String? callerAvatarUrl,
    String? callerId,
  })? showIncomingCallNotification;
  final Future<void> Function(String? callId)? cancelIncomingCallNotification;
  final Future<void> Function(String roomId)? cancelChatNotification;
  final Future<void> Function(String roomId, bool muted)? setThreadMutedLocally;
  final Future<void> Function(String roomId)? markRoomReadLocally;
  final Future<void> Function(String roomId, String? messageId)?
      deleteMessageLocally;
  final Future<void> Function()? onSessionRevoked;
  final void Function(String route)? onNavigateRoute;

  const PushNotificationProcessor({
    required this.localStorage,
    required this.getCurrentUserId,
    this.showChatNotification,
    this.showGeneralNotification,
    this.showIncomingCallNotification,
    this.cancelIncomingCallNotification,
    this.cancelChatNotification,
    this.setThreadMutedLocally,
    this.markRoomReadLocally,
    this.deleteMessageLocally,
    this.onSessionRevoked,
    this.onNavigateRoute,
  });

  Future<PushProcessOutcome> process(
    PushPayload payload, {
    bool fromTap = false,
    DateTime? now,
  }) async {
    // 1. Multi-account user_id guard
    final currentUserId = getCurrentUserId();
    if (payload.userId != null && payload.userId!.isNotEmpty) {
      if (currentUserId == null || currentUserId != payload.userId) {
        return PushProcessOutcome.droppedUserMismatch;
      }
    } else if (payload.type != PushNotificationType.messageAnnouncement) {
      if (currentUserId == null) {
        return PushProcessOutcome.droppedUserMismatch;
      }
    }

    // 2. Silent service notifications (never show visible banners/alerts)
    if (payload.isSilent) {
      return _handleSilentServiceNotification(payload);
    }

    // 3. Notification tap routing
    if (fromTap) {
      final route = payload.resolveRoute();
      if (route != null) {
        onNavigateRoute?.call(route);
        return PushProcessOutcome.openedRoute;
      }
      return PushProcessOutcome.ignoredEmpty;
    }

    // 4. 7-day MESSAGE_ANNOUNCEMENT deduplication
    if (payload.type == PushNotificationType.messageAnnouncement) {
      final dedupKey = PushTemplateFormatter.announcementDedupKey(payload);
      if (localStorage.hasSeenAnnouncement(dedupKey, now: now)) {
        return PushProcessOutcome.droppedDuplicateAnnouncement;
      }
      await localStorage.markAnnouncementSeen(dedupKey, now: now);
      final formatted = PushTemplateFormatter.format(payload);
      await showGeneralNotification?.call(
        title: formatted.title,
        body: formatted.body,
        payload: payload.resolveRoute() ?? '/notifications',
      );
      return PushProcessOutcome.displayed;
    }

    // 5. Visible message, call, or general alerts
    final formatted = PushTemplateFormatter.format(payload);
    if (payload.type == PushNotificationType.messageNew) {
      await showChatNotification?.call(
        senderName: formatted.title,
        preview: formatted.body,
        roomId: payload.roomId,
        payload: payload.resolveRoute(),
      );
      return PushProcessOutcome.displayed;
    }

    if (payload.type == PushNotificationType.phoneCallRequest) {
      final callId = payload.callId;
      if (callId != null &&
          callId.isNotEmpty &&
          showIncomingCallNotification != null) {
        await showIncomingCallNotification!(
          callId: callId,
          callerName: formatted.title,
          isVideo: payload.callType?.toLowerCase() == 'video',
          callerAvatarUrl: payload.senderAvatarUrl,
          callerId: payload.senderId,
        );
        return PushProcessOutcome.displayed;
      }
      await showGeneralNotification?.call(
        title: formatted.title,
        body: formatted.body,
        payload: payload.resolveRoute(),
      );
      return PushProcessOutcome.displayed;
    }

    final hasText = (payload.title != null && payload.title!.isNotEmpty) ||
        (payload.body != null && payload.body!.isNotEmpty) ||
        (payload.messagePreview != null && payload.messagePreview!.isNotEmpty);
    if (!hasText) {
      return PushProcessOutcome.ignoredEmpty;
    }

    await showGeneralNotification?.call(
      title: formatted.title,
      body: formatted.body,
      payload: payload.resolveRoute(),
    );
    return PushProcessOutcome.displayed;
  }

  Future<PushProcessOutcome> _handleSilentServiceNotification(
    PushPayload payload,
  ) async {
    final roomId = payload.roomId;
    switch (payload.type) {
      case PushNotificationType.readHistory:
        if (roomId != null && roomId.isNotEmpty) {
          await cancelChatNotification?.call(roomId);
          await markRoomReadLocally?.call(roomId);
        }
        return PushProcessOutcome.handledSilent;

      case PushNotificationType.messageDeleted:
        if (roomId != null && roomId.isNotEmpty) {
          await cancelChatNotification?.call(roomId);
          await deleteMessageLocally?.call(roomId, payload.messageId);
        }
        return PushProcessOutcome.handledSilent;

      case PushNotificationType.messageMuted:
        if (roomId != null && roomId.isNotEmpty) {
          if (setThreadMutedLocally != null) {
            await setThreadMutedLocally!(roomId, true);
          } else {
            await localStorage.setThreadMuted(roomId, true);
          }
          await cancelChatNotification?.call(roomId);
        }
        return PushProcessOutcome.handledSilent;

      case PushNotificationType.sessionRevoke:
        await onSessionRevoked?.call();
        return PushProcessOutcome.handledSilent;

      case PushNotificationType.phoneCallCancel:
      case PushNotificationType.phoneCallAnsweredElsewhere:
        await cancelIncomingCallNotification?.call(payload.callId);
        return PushProcessOutcome.handledSilent;

      case PushNotificationType.messageNew:
      case PushNotificationType.phoneCallRequest:
      case PushNotificationType.gameInvite:
      case PushNotificationType.messageAnnouncement:
      case PushNotificationType.unknown:
        return PushProcessOutcome.handledSilent;
    }
  }
}

final pushNotificationProcessorProvider = Provider<PushNotificationProcessor>(
  (ref) {
    final localStorage = ref.watch(localStorageServiceProvider);
    final notifications = AppNotificationService();
    bool disposed = false;
    ref.onDispose(() => disposed = true);

    LocalDatabaseService? tryReadLocalDb() {
      if (disposed) return null;
      try {
        return ref.read(localDatabaseProvider);
      } catch (_) {
        return null;
      }
    }

    return PushNotificationProcessor(
      localStorage: localStorage,
      getCurrentUserId: () {
        if (disposed) return null;
        try {
          return ref.read(authProvider).user?.id;
        } catch (_) {
          return null;
        }
      },
      showChatNotification: ({
        required String senderName,
        required String preview,
        String? roomId,
        String? payload,
      }) =>
          notifications.showChatMessage(
        senderName: senderName,
        preview: preview,
        roomId: roomId,
        payload: payload,
      ),
      showGeneralNotification: ({
        required String title,
        required String body,
        String? payload,
      }) =>
          notifications.showGeneral(
        title: title,
        body: body,
        payload: payload,
      ),
      showIncomingCallNotification: ({
        required String callId,
        required String callerName,
        required bool isVideo,
        String? callerAvatarUrl,
        String? callerId,
      }) =>
          notifications.showIncomingCallNotification(
        callId: callId,
        callerName: callerName,
        isVideo: isVideo,
      ),
      cancelIncomingCallNotification: (_) =>
          notifications.cancelCallNotification(),
      cancelChatNotification: notifications.cancelChatNotification,
      setThreadMutedLocally: (roomId, muted) =>
          localStorage.setThreadMuted(roomId, muted),
      markRoomReadLocally: (roomId) async {
        final db = tryReadLocalDb();
        if (db == null) return;
        final room = db.getChatRoom(roomId);
        if (room != null && room.unreadCount != 0) {
          room.unreadCount = 0;
          await db.putChatRoom(room);
        }
      },
      deleteMessageLocally: (roomId, messageId) async {
        if (messageId == null || messageId.isEmpty) return;
        final db = tryReadLocalDb();
        if (db == null) return;
        await db.deleteChatMessage(messageId);
      },
      onSessionRevoked: () async {
        if (disposed) return;
        try {
          await ref.read(authProvider.notifier).signOut();
        } catch (_) {}
      },
    );
  },
);
