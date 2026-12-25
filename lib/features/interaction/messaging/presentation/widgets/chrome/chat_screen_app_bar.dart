import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_history_sheet.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_type_sheet.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_app_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/delete_message_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';

class ChatScreenAppBar extends ConsumerWidget implements PreferredSizeWidget {
  final ChatThread thread;
  final String threadId;
  final bool isAi;
  final bool embedded;
  final bool isSearching;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCloseSearch;
  final bool isSelectionMode;
  final Set<String> selectedMessageIds;
  final VoidCallback onCloseSelection;
  final VoidCallback onSearchPressed;
  final VoidCallback onClearHistoryPressed;
  final VoidCallback onDeleteChatPressed;

  const ChatScreenAppBar({
    super.key,
    required this.thread,
    required this.threadId,
    required this.isAi,
    required this.embedded,
    required this.isSearching,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onCloseSearch,
    required this.isSelectionMode,
    required this.selectedMessageIds,
    required this.onCloseSelection,
    required this.onSearchPressed,
    required this.onClearHistoryPressed,
    required this.onDeleteChatPressed,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPeerTyping =
        ref.watch(isPeerTypingProvider(threadId)).value ?? false;
    final isPocket = threadId == 'pocket' || threadId == 'saved_messages';
    final selfAvatarUrl =
        isPocket ? ref.watch(userProvider).value?.avatarUrl : null;
    final effectiveThread = (isPocket &&
            (selfAvatarUrl != null && selfAvatarUrl.isNotEmpty) &&
            thread.avatarUrl != selfAvatarUrl)
        ? thread.copyWith(avatarUrl: selfAvatarUrl)
        : thread;
    return ChatAppBar(
      thread: effectiveThread,
      isAi: isAi,
      isPeerTyping: isPeerTyping,
      embedded: embedded,
      onCortexHistoryPressed: isAi
          ? () {
              final chatNotifier = ref.read(chatProvider.notifier);
              final sessions = chatNotifier.getCortexSessions();
              CortexHistorySheet.show(
                context: context,
                sessions: sessions,
                onStartNewChat: () async {
                  await chatNotifier.startNewCortexSession();
                },
                onSelectSession: (sessionId) async {
                  await chatNotifier.resumeCortexSession(sessionId);
                },
                onDeleteSession: (sessionId) async {
                  await chatNotifier.deleteCortexSession(sessionId);
                },
              );
            }
          : null,
      onCortexNewChatPressed: isAi
          ? () async {
              final chatNotifier = ref.read(chatProvider.notifier);
              final messenger = ScaffoldMessenger.maybeOf(context);
              await chatNotifier.startNewCortexSession();
              messenger?.showSnackBar(
                const SnackBar(
                  content: Text('Started a fresh Cortex chat'),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          : null,
      isSearching: isSearching,
      searchController: searchController,
      searchQuery: searchQuery,
      onSearchChanged: onSearchChanged,
      onCloseSearch: onCloseSearch,
      isSelectionMode: isSelectionMode,
      selectedMessageIds: selectedMessageIds,
      onCloseSelection: onCloseSelection,
      onForwardSelected: () => _forwardSelected(context),
      onDeleteSelected: () => _deleteSelected(context, ref),
      onSearchPressed: onSearchPressed,
      onCallPressed: () => _startCall(context, ref),
      onMutePressed: () =>
          ref.read(chatProvider.notifier).toggleMuteThread(threadId),
      onClearHistoryPressed: onClearHistoryPressed,
      onDeleteChatPressed: onDeleteChatPressed,
      onInfoPressed: () async {
        final route = isAi
            ? '/connect/ai_coach/profile?fromChat=true'
            : '/connect/room/$threadId/info';
        final result = await context.push<String>(route);
        if (result == 'search' && context.mounted) onSearchPressed();
      },
    );
  }

  void _forwardSelected(BuildContext context) {
    final selectedMessages = thread.messages
        .where((message) => selectedMessageIds.contains(message.id))
        .toList();
    if (selectedMessages.isEmpty) return;
    ForwardTargetSheet.show(
      context,
      messages: selectedMessages,
      onForwarded: onCloseSelection,
    );
  }

  Future<void> _deleteSelected(BuildContext context, WidgetRef ref) async {
    final selectedMessages = thread.messages
        .where((message) => selectedMessageIds.contains(message.id))
        .toList();
    if (selectedMessages.isEmpty) return;

    final choice = await DeleteMessageDialog.show(
      context,
      count: selectedMessages.length,
      canDeleteForEveryone: selectedMessages.every((message) => message.isMe),
      peerName: thread.name,
    );
    if (choice == DeleteMessageChoice.cancel || !context.mounted) return;

    final forEveryone = choice == DeleteMessageChoice.deleteForEveryone;
    for (final message in selectedMessages) {
      await ref
          .read(chatProvider.notifier)
          .deleteMessage(
            threadId: threadId,
            messageId: message.id,
            forEveryone: forEveryone,
          );
    }
    if (context.mounted) onCloseSelection();
  }

  void _startCall(BuildContext context, WidgetRef ref) {
    final calleeId = thread.otherUserId;
    if (thread.isGroup ||
        thread.isChannel ||
        calleeId == null ||
        calleeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('1:1 calls are available in direct messages'),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CallTypeSheet(
        peerName: thread.name,
        onSelect: (callType) async {
          final router = GoRouter.of(context);
          final messenger = ScaffoldMessenger.of(context);
          try {
            final session = await ref
                .read(callControllerProvider.notifier)
                .startCall(
                  calleeId: calleeId,
                  callType: callType,
                  roomId: threadId,
                );
            if (context.mounted) router.push('/call/${session.id}');
          } catch (error) {
            if (context.mounted) {
              messenger.showSnackBar(
                SnackBar(content: Text('Could not start call: $error')),
              );
            }
          }
        },
      ),
    );
  }
}
