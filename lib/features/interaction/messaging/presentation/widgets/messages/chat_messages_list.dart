import 'dart:async';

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

class ChatMessagesList extends ConsumerStatefulWidget {
  final ChatThread thread;
  final String threadId;
  final ScrollController scrollController;
  final String recipientName;
  final String searchQuery;
  final bool isSelectionMode;
  final String? highlightedMessageId;
  final Map<String, GlobalKey>? itemKeys;
  final ValueChanged<String> onSendGreeting;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onBubbleTap;
  final ValueChanged<ChatMessage>? onDoubleTapReact;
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
    this.highlightedMessageId,
    this.itemKeys,
    required this.onSendGreeting,
    required this.onReply,
    required this.onBubbleTap,
    this.onDoubleTapReact,
    required this.onRetryMessage,
    required this.onEnterSelection,
    required this.onShowContextMenu,
    required this.onOpenImage,
    required this.onOpenVideo,
  });

  @override
  ConsumerState<ChatMessagesList> createState() => _ChatMessagesListState();
}

class _ChatMessagesListState extends ConsumerState<ChatMessagesList> {
  final ValueNotifier<({bool show, String label})> _datePillNotifier =
      ValueNotifier((show: false, label: 'Today'));
  Timer? _dateHideTimer;

  @override
  void dispose() {
    _dateHideTimer?.cancel();
    _datePillNotifier.dispose();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification &&
        widget.thread.messages.isNotEmpty) {
      final msgs = widget.thread.messages;
      final maxExtent = notification.metrics.maxScrollExtent;
      final ratio = maxExtent > 0
          ? (notification.metrics.pixels / maxExtent).clamp(0.0, 1.0)
          : 0.0;
      // ListView is reversed (pixels == 0 is newest message, maxExtent is oldest).
      final approxIndex = ((1.0 - ratio) * (msgs.length - 1)).round().clamp(
        0,
        msgs.length - 1,
      );
      final label = _dateLabel(msgs[approxIndex].sentAt);
      final cur = _datePillNotifier.value;
      if (!cur.show || cur.label != label) {
        _datePillNotifier.value = (show: true, label: label);
      }
      _dateHideTimer?.cancel();
      _dateHideTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) {
          _datePillNotifier.value = (
            show: false,
            label: _datePillNotifier.value.label,
          );
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final thread = widget.thread;
    final threadId = widget.threadId;
    final scrollController = widget.scrollController;
    final recipientName = widget.recipientName;
    final searchQuery = widget.searchQuery;
    final isSelectionMode = widget.isSelectionMode;
    final onSendGreeting = widget.onSendGreeting;
    final onReply = widget.onReply;
    final onBubbleTap = widget.onBubbleTap;
    final onDoubleTapReact = widget.onDoubleTapReact;
    final onRetryMessage = widget.onRetryMessage;
    final onEnterSelection = widget.onEnterSelection;
    final onShowContextMenu = widget.onShowContextMenu;
    final onOpenImage = widget.onOpenImage;
    final onOpenVideo = widget.onOpenVideo;
    // Deduplicate by message ID so streaming/session transitions never mount
    // two widgets sharing the same GlobalKey.
    final seenIds = <String>{};
    final uniqueMessages = <ChatMessage>[];
    for (final m in thread.messages) {
      if (seenIds.add(m.id)) {
        uniqueMessages.add(m);
      }
    }
    final messages = uniqueMessages;
    final groupingInfos = messages.map((message) {
      final senderKey = message.isMe
          ? 'me'
          : ((message.senderId?.trim().isNotEmpty ?? false)
              ? message.senderId!.trim()
              : (message.senderName?.trim().isNotEmpty ?? false)
                  ? message.senderName!.trim()
                  : 'peer');
      return MessageGroupingInfo(
        senderId: senderKey,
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
        isSelfPocket: threadId == 'pocket' || threadId == 'saved_messages',
        onSendGreeting: onSendGreeting,
      );
    }

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: ListView.builder(
            controller: scrollController,
            primary: false,
            reverse: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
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
              final isHighlighted =
                  widget.highlightedMessageId == message.id;

              return AnimatedContainer(
                key: ValueKey(message.clientId ?? message.id),
                duration: const Duration(milliseconds: 280),
                color: isHighlighted
                    ? context.colors.questBlue.withValues(alpha: 0.16)
                    : Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showDateChip)
                      DateSeparatorChip(text: _dateLabel(currentDate)),
                    SwipeToReplyWrapper(
                      enabled: !isSelectionMode,
                      onReply: () => onReply(message),
                      child: Builder(
                        builder: (bubbleContext) => GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onLongPress: () => onEnterSelection(message),
                          onSecondaryTapUp: (_) => _handleTap(
                            bubbleContext,
                            message,
                            isSelectionMode: false,
                            onBubbleTap: onBubbleTap,
                            onRetryMessage: onRetryMessage,
                            onShowContextMenu: onShowContextMenu,
                          ),
                          onDoubleTap: !isSelectionMode && onDoubleTapReact != null
                              ? () {
                                  HapticFeedback.lightImpact();
                                  onDoubleTapReact(message);
                                }
                              : null,
                          onTap: () => _handleTap(
                            bubbleContext,
                            message,
                            isSelectionMode: isSelectionMode,
                            onBubbleTap: onBubbleTap,
                            onRetryMessage: onRetryMessage,
                            onShowContextMenu: onShowContextMenu,
                          ),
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
                                onEnterSelection: () =>
                                    onEnterSelection(message),
                                onOpenImage: (url, category) =>
                                    onOpenImage(message, url, category),
                                onOpenVideo: () => onOpenVideo(message),
                              ),
                              if (message.isMe &&
                                  message.status == MessageStatus.error)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    right: 12,
                                    bottom: 4,
                                  ),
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
                ),
              );
            },
          ),
        ),
        Positioned(
          top: 10,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: ValueListenableBuilder<({bool show, String label})>(
                valueListenable: _datePillNotifier,
                builder: (_, pill, _) => AnimatedOpacity(
                  opacity: pill.show ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: DateSeparatorChip(text: pill.label),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _handleTap(
    BuildContext context,
    ChatMessage message, {
    required bool isSelectionMode,
    required ValueChanged<ChatMessage> onBubbleTap,
    required ValueChanged<ChatMessage> onRetryMessage,
    required void Function(ChatMessage message, Rect? anchorRect)
    onShowContextMenu,
  }) {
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
