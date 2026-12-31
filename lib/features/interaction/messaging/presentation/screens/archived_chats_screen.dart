import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/domain/chat_deletion_pipeline.dart';
import 'package:quest/features/interaction/messaging/presentation/actions/chat_list_gesture_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_list_selection_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_peek_preview_modal.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_chat_list_tile.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/undo_countdown_snackbar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/delete_chat_dialog.dart';

/// Displays archived conversations with full chat-list gesture parity:
/// smart swipe-right (read/pin), swipe-left to unarchive (with Undo),
/// long-press multi-select, and avatar peek preview with direct calls.
class ArchivedChatsScreen extends ConsumerStatefulWidget {
  const ArchivedChatsScreen({super.key});

  @override
  ConsumerState<ArchivedChatsScreen> createState() =>
      _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends ConsumerState<ArchivedChatsScreen> {
  final Set<String> _multiSelectedIds = <String>{};

  bool get _isMultiSelectMode => _multiSelectedIds.isNotEmpty;

  void _toggleMultiSelect(String threadId, {bool playHaptic = true}) {
    if (playHaptic) HapticFeedback.selectionClick();
    setState(() {
      if (!_multiSelectedIds.remove(threadId)) {
        _multiSelectedIds.add(threadId);
      }
    });
  }

  void _clearMultiSelect() {
    if (_multiSelectedIds.isEmpty) return;
    setState(_multiSelectedIds.clear);
  }

  Future<void> _handleAvatarPeek(
    ChatThread thread,
    String? currentUserAvatarUrl,
  ) async {
    if (_isMultiSelectMode) {
      _toggleMultiSelect(thread.id);
      return;
    }
    final action = await ChatPeekPreviewModal.show(
      context,
      thread: thread,
      avatarUrlOverride: thread.id == 'pocket' ? currentUserAvatarUrl : null,
    );
    if (action == null || !mounted) return;
    final notifier = ref.read(chatProvider.notifier);
    switch (action) {
      case ChatPeekAction.openChat:
        context.push('/connect/${thread.id}');
      case ChatPeekAction.voiceCall:
        await ChatListGestureActions.startDirectCall(
          context,
          ref,
          thread,
          CallType.audio,
        );
      case ChatPeekAction.videoCall:
        await ChatListGestureActions.startDirectCall(
          context,
          ref,
          thread,
          CallType.video,
        );
      case ChatPeekAction.toggleRead:
        if (thread.unreadCount > 0) {
          await notifier.markThreadRead(thread.id);
        } else {
          await notifier.markThreadUnread(thread.id);
        }
      case ChatPeekAction.togglePin:
        await notifier.togglePinThread(thread.id);
      case ChatPeekAction.toggleMute:
        await ChatListGestureActions.promptAndApplyMute(context, ref, [thread]);
      case ChatPeekAction.toggleArchive:
        await ChatListGestureActions.handleArchiveWithUndo(
          context,
          ref,
          thread,
        );
      case ChatPeekAction.deleteChat:
        await _promptAndScheduleDelete([thread], currentUserAvatarUrl);
    }
  }

  Future<void> _promptAndScheduleDelete(
    List<ChatThread> targets,
    String? currentUserAvatarUrl,
  ) async {
    if (targets.isEmpty) return;
    final decision = await DeleteChatDialog.show(
      context,
      threads: targets,
      currentUserAvatarUrl: currentUserAvatarUrl,
    );
    if (decision.action == DeleteChatActionType.cancel || !mounted) return;

    _clearMultiSelect();
    final ids = targets.map((t) => t.id).toList();
    final isClearOnly = decision.action == DeleteChatActionType.clearHistory;
    final pipeline = ref.read(chatDeletionPipelineProvider.notifier);
    pipeline.scheduleDeletion(
      chatIds: ids,
      deleteForBoth: decision.deleteForBoth,
      clearHistoryOnly: isClearOnly,
    );
    UndoCountdownSnackBar.show(
      context,
      message: isClearOnly
          ? 'History cleared'
          : (targets.length == 1
              ? 'Chat with ${targets.first.name} deleted'
              : '${targets.length} chats deleted'),
      onUndo: () => pipeline.undo(ids),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pendingDeleteIds = ref.watch(chatDeletionPipelineProvider);
    final currentUser = ref.watch(userProvider).value;
    final threads = ref.watch(chatProvider).value?.threads ?? const [];
    final archived = threads
        .where((t) => t.isArchived && !pendingDeleteIds.contains(t.id))
        .toList();
    final selectedThreads =
        archived.where((t) => _multiSelectedIds.contains(t.id)).toList();

    return PopScope(
      canPop: !_isMultiSelectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isMultiSelectMode) _clearMultiSelect();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: _isMultiSelectMode
            ? null
            : AppBar(
                backgroundColor: colors.surface,
                elevation: 0,
                title: Text(
                  'Archived Chats',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                leading: IconButton(
                  tooltip: 'Back',
                  icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/connect');
                    }
                  },
                ),
              ),
        body: Column(
          children: [
            if (_isMultiSelectMode)
              SafeArea(
                bottom: false,
                child: ChatListSelectionBar(
                  selectedCount: selectedThreads.length,
                  allPinned: selectedThreads.isNotEmpty &&
                      selectedThreads.every((t) => t.isPinned),
                  allMuted: selectedThreads.isNotEmpty &&
                      selectedThreads.every((t) => t.isMuted),
                  anyUnread: selectedThreads.any((t) => t.unreadCount > 0),
                  canArchive: true,
                  isArchivedContext: true,
                  onClearSelection: _clearMultiSelect,
                  onSelectAll: () {
                    setState(() {
                      if (selectedThreads.length == archived.length) {
                        _multiSelectedIds.clear();
                      } else {
                        _multiSelectedIds
                          ..clear()
                          ..addAll(archived.map((t) => t.id));
                      }
                    });
                  },
                  onBatchPin: () async {
                    final allPin = selectedThreads.every((t) => t.isPinned);
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (t.isPinned == allPin) {
                        await notifier.togglePinThread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchMute: () async {
                    await ChatListGestureActions.promptAndApplyMute(
                      context,
                      ref,
                      selectedThreads,
                    );
                    _clearMultiSelect();
                  },
                  onBatchToggleRead: () async {
                    final markRead =
                        selectedThreads.any((t) => t.unreadCount > 0);
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (markRead) {
                        await notifier.markThreadRead(t.id);
                      } else {
                        await notifier.markThreadUnread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchArchive: () async {
                    final notifier = ref.read(chatProvider.notifier);
                    for (final t in selectedThreads) {
                      if (t.isArchived) {
                        await notifier.toggleArchiveThread(t.id);
                      }
                    }
                    _clearMultiSelect();
                  },
                  onBatchDelete: () => _promptAndScheduleDelete(
                    selectedThreads,
                    currentUser?.avatarUrl,
                  ),
                ),
              ),
            Expanded(
              child: archived.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.archiveRestore,
                              size: 40,
                              color: colors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No Archived Chats',
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Swipe left on any chat to archive it.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: archived.length,
                      separatorBuilder: (_, _) => Divider(
                        color: colors.border.withValues(alpha: 0.45),
                        height: 0.5,
                        thickness: 0.5,
                        indent: 80,
                      ),
                      itemBuilder: (context, index) {
                        final thread = archived[index];
                        return TelegramChatListTile(
                          thread: thread,
                          avatarUrlOverride: thread.id == 'pocket'
                              ? currentUser?.avatarUrl
                              : null,
                          isMultiSelected:
                              _multiSelectedIds.contains(thread.id),
                          onTap: () {
                            if (_isMultiSelectMode) {
                              _toggleMultiSelect(thread.id);
                            } else {
                              context.push('/connect/${thread.id}');
                            }
                          },
                          onLongPress: () =>
                              _toggleMultiSelect(thread.id, playHaptic: false),
                          onAvatarLongPress: () => _handleAvatarPeek(
                            thread,
                            currentUser?.avatarUrl,
                          ),
                          onSwipeRightSmartAction: _isMultiSelectMode
                              ? null
                              : () => ChatListGestureActions
                                  .handleSmartSwipeRight(ref, thread),
                          onSwipeLeftArchive: _isMultiSelectMode
                              ? null
                              : () => ChatListGestureActions
                                  .handleArchiveWithUndo(context, ref, thread),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
