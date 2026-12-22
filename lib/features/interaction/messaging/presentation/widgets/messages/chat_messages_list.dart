import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/wave_typing_indicator.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_typing_bubble.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/chat_message_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/swipe_to_reply_wrapper.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/container_empty_state.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/first_time_chat_welcome.dart';

class ChatMessagesList extends ConsumerWidget {
  final ChatThread thread;
  final String threadId;
  final ScrollController scrollController;
  final String recipientName;
  final String searchQuery;
  final bool isSelectionMode;
  final ValueChanged<String> onSendGreeting;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onBubbleTap;
  final ValueChanged<ChatMessage> onRetryMessage;
  final ValueChanged<ChatMessage> onEnterSelection;
  final void Function(ChatMessage message, Rect? anchorRect) onShowContextMenu;
  final void Function(
    ChatMessage message,
    String imageUrl,
    QuestMediaCategory category,
  )
  onOpenImage;
  final ValueChanged<ChatMessage> onOpenVideo;

  const ChatMessagesList({
    super.key,
    required this.thread,
    required this.threadId,
    required this.scrollController,
    required this.recipientName,
    required this.searchQuery,
    required this.isSelectionMode,
    required this.onSendGreeting,
    required this.onReply,
    required this.onBubbleTap,
    required this.onRetryMessage,
    required this.onEnterSelection,
    required this.onShowContextMenu,
    required this.onOpenImage,
    required this.onOpenVideo,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = thread.messages;
    final groupingInfos = messages.map((message) {
      return MessageGroupingInfo(
        senderId: message.isMe ? 'me' : (message.senderName ?? 'peer'),
        sentAt: message.sentAt ?? DateTime.now(),
      );
    }).toList();
    final positions = MessageGrouping.resolve(
      groupingInfos,
      timeThreshold: const Duration(minutes: 2),
    );
    final isPeerTyping =
        ref.watch(isPeerTypingProvider(threadId)).value ?? false;

    if (messages.isEmpty && !isPeerTyping) {
      if (thread.isGroup || thread.isChannel) {
        return ContainerEmptyState(
          roomId: threadId,
          title: thread.name,
          avatarUrl: thread.avatarUrl,
          handle: thread.userHandle,
          isChannel: thread.isChannel,
          memberCount: thread.memberCount ?? 1,
        );
      }
      return FirstTimeChatWelcome(
        peerName: thread.name,
        isAiGuide: thread.isAiGuide,
        onSendGreeting: onSendGreeting,
      );
    }

    return ListView.builder(
      controller: scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      itemCount: messages.length + (isPeerTyping ? 1 : 0),
      itemBuilder: (context, index) {
        if (isPeerTyping && index == 0) {
          if (thread.isAiGuide) {
            return const CortexTypingBubble();
          }
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(left: 4, top: 4, bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: WaveTypingIndicator(
                label: 'Typing',
                dotColor: context.colors.questBlue,
                style: TextStyle(
                  color: context.colors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          );
        }

        final messageIndex = isPeerTyping ? index - 1 : index;
        final messageListIndex = messages.length - 1 - messageIndex;
        final message = messages[messageListIndex];
        final groupPosition = positions[messageListIndex];
        final previousDate = messageListIndex > 0
            ? messages[messageListIndex - 1].sentAt
            : null;
        final currentDate = message.sentAt;
        final showDateChip =
            messageListIndex == 0 ||
            (previousDate != null &&
                currentDate != null &&
                (previousDate.year != currentDate.year ||
                    previousDate.month != currentDate.month ||
                    previousDate.day != currentDate.day));

        return Column(
          key: ValueKey(message.clientId ?? message.id),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDateChip) DateSeparatorChip(text: _dateLabel(currentDate)),
            SwipeToReplyWrapper(
              enabled: !isSelectionMode,
              onReply: () => onReply(message),
              child: Builder(
                builder: (bubbleContext) => GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onLongPress: () => onEnterSelection(message),
                  onTap: () => _handleTap(bubbleContext, message),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: message.isMe
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      ChatMessageBubble(
                        msg: message,
                        groupPos: groupPosition,
                        isAi: thread.isAiGuide,
                        threadId: threadId,
                        recipientName: recipientName,
                        searchQuery: searchQuery,
                        isSelectionMode: isSelectionMode,
                        onTapMessage: () => onBubbleTap(message),
                        onEnterSelection: () => onEnterSelection(message),
                        onOpenImage: (url, category) =>
                            onOpenImage(message, url, category),
                        onOpenVideo: () => onOpenVideo(message),
                      ),
                      if (message.isMe && message.status == MessageStatus.error)
                        Padding(
                          padding: const EdgeInsets.only(right: 12, bottom: 4),
                          child: Text(
                            'Failed to send • Tap to retry',
                            style: TextStyle(
                              color: context.colors.crimson,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _handleTap(BuildContext context, ChatMessage message) {
    if (isSelectionMode) {
      onBubbleTap(message);
      return;
    }
    if (message.isMe && message.status == MessageStatus.error) {
      HapticFeedback.lightImpact();
      onRetryMessage(message);
      return;
    }

    final box = context.findRenderObject() as RenderBox?;
    final anchorRect = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    onShowContextMenu(message, anchorRect);
  }

  String _dateLabel(DateTime? date) {
    if (date == null) return 'Today';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDay = DateTime(date.year, date.month, date.day);
    final difference = today.difference(messageDay).inDays;
    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';
    return '${date.month}/${date.day}/${date.year}';
  }
}
