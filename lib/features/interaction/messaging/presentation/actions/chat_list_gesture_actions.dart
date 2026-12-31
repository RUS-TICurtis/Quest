import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/undo_countdown_snackbar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/mute_duration_modal.dart';

/// Shared helper actions for chat list gestures, peek modals, and selection
/// bars across both `MessagesScreen` and `ArchivedChatsScreen`.
class ChatListGestureActions {
  const ChatListGestureActions._();

  static bool isSystemRoom(ChatThread thread) {
    return thread.id == 'pocket' ||
        thread.id == 'ai_coach' ||
        thread.isAiCoach;
  }

  static Future<void> handleSmartSwipeRight(
    WidgetRef ref,
    ChatThread thread,
  ) async {
    final notifier = ref.read(chatProvider.notifier);
    if (thread.unreadCount > 0) {
      await notifier.markThreadRead(thread.id);
    } else {
      await notifier.togglePinThread(thread.id);
    }
  }

  static Future<void> handleArchiveWithUndo(
    BuildContext context,
    WidgetRef ref,
    ChatThread thread,
  ) async {
    if (isSystemRoom(thread)) return;
    final wasArchived = thread.isArchived;
    final notifier = ref.read(chatProvider.notifier);
    await notifier.toggleArchiveThread(thread.id);
    if (!context.mounted) return;
    UndoCountdownSnackBar.show(
      context,
      message: wasArchived
          ? '${thread.name} unarchived'
          : '${thread.name} archived',
      onUndo: () => notifier.toggleArchiveThread(thread.id),
    );
  }

  static Future<void> promptAndApplyMute(
    BuildContext context,
    WidgetRef ref,
    List<ChatThread> targets,
  ) async {
    if (targets.isEmpty) return;
    final allMuted = targets.every((t) => t.isMuted);
    final title = targets.length == 1
        ? (allMuted ? 'Unmute ${targets.first.name}' : 'Mute ${targets.first.name}')
        : 'Mute ${targets.length} chats';
    final choice = await MuteDurationModal.show(
      context,
      title: title,
      isCurrentlyMuted: allMuted,
    );
    if (choice == null || !context.mounted) return;

    final storage = ref.read(localStorageServiceProvider);
    final notifier = ref.read(chatProvider.notifier);
    final expiresAt = choice.expiresAtEpochMs();

    for (final t in targets) {
      if (choice == MuteChoice.unmute) {
        await storage.setMutedUntilMs(t.id, null);
        if (t.isMuted) {
          await notifier.toggleMuteThread(t.id);
        }
      } else {
        await storage.setMutedUntilMs(t.id, expiresAt);
        if (!t.isMuted) {
          await notifier.toggleMuteThread(t.id);
        }
      }
    }
  }

  static Future<void> startDirectCall(
    BuildContext context,
    WidgetRef ref,
    ChatThread thread,
    CallType callType,
  ) async {
    final calleeId = thread.otherUserId;
    if (isSystemRoom(thread) ||
        thread.isGroup ||
        thread.isChannel ||
        calleeId == null ||
        calleeId.isEmpty) {
      return;
    }
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final session = await ref
          .read(callControllerProvider.notifier)
          .startCall(
            calleeId: calleeId,
            callType: callType,
            roomId: thread.id,
          );
      if (context.mounted) {
        router.push('/call/${session.id}');
      }
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not start call: $error')),
        );
      }
    }
  }
}
