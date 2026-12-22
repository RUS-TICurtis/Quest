import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/app_emoji_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_image_viewer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_video_player.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/chat_message_context_menu.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/delete_message_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';

class ChatMessageActions {
  final BuildContext context;
  final WidgetRef ref;
  final String threadId;
  final String recipientName;
  final bool isSelectionMode;
  final Set<String> selectedMessageIds;
  final ValueChanged<bool> onSelectionChanged;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onEdit;
  final TextEditingController textController;
  final FocusNode focusNode;

  const ChatMessageActions({
    required this.context,
    required this.ref,
    required this.threadId,
    required this.recipientName,
    required this.isSelectionMode,
    required this.selectedMessageIds,
    required this.onSelectionChanged,
    required this.onReply,
    required this.onEdit,
    required this.textController,
    required this.focusNode,
  });

  void onBubbleTap(ChatMessage message) {
    if (isSelectionMode) {
      if (selectedMessageIds.contains(message.id)) {
        selectedMessageIds.remove(message.id);
      } else {
        selectedMessageIds.add(message.id);
      }
      onSelectionChanged(selectedMessageIds.isNotEmpty);
      return;
    }
    if (message.isMe && message.status == MessageStatus.error) {
      HapticFeedback.lightImpact();
      ref
          .read(chatProvider.notifier)
          .retryMessage(threadId: threadId, messageId: message.id);
      return;
    }
    final route = message.linkTargetRoute;
    if (route == null || route.isEmpty) return;
    HapticFeedback.lightImpact();
    if (route.startsWith('/feed') || route.contains('qwst.run/experience/')) {
      context.go('/feed');
    } else if (route.startsWith('/')) {
      context.push(route);
    }
  }

  void openImageViewer(
    ChatMessage message, {
    required String imageUrl,
    QuestMediaCategory category = QuestMediaCategory.images,
  }) {
    HapticFeedback.lightImpact();
    FullscreenImageViewer.open(
      context,
      imageUrl: imageUrl,
      heroTag: 'media_${message.id}',
      caption: message.type == MessageType.image && message.text.isNotEmpty
          ? message.text
          : null,
      roomId: threadId,
      category: category,
      onShare: () => ForwardTargetSheet.show(context, messages: [message]),
      onReply: (replyText) => _sendMediaReply(message, replyText),
    );
  }

  void openVideoViewer(ChatMessage message) {
    final url = message.mediaUrl;
    if (url == null || url.isEmpty) return;
    HapticFeedback.lightImpact();
    FullscreenVideoPlayer.open(
      context,
      videoUrl: url,
      caption: message.text.isNotEmpty ? message.text : null,
      roomId: threadId,
      onShare: () => ForwardTargetSheet.show(context, messages: [message]),
      onReply: (replyText) => _sendMediaReply(message, replyText),
    );
  }

  void enterSelectionMode(ChatMessage message) {
    HapticFeedback.mediumImpact();
    selectMessage(message);
  }

  void selectMessage(ChatMessage message) {
    selectedMessageIds.add(message.id);
    onSelectionChanged(true);
  }

  void showContextMenu(ChatMessage message, {Rect? anchorRect}) {
    final storage = ref.read(localStorageServiceProvider);
    ChatMessageContextMenu.show(
      context: context,
      msg: message,
      anchorRect: anchorRect,
      recentReactions: storage.getRecentReactionEmojis(),
      defaultReaction: storage.getDefaultReactionEmoji(),
      onReaction: (emoji) {
        ref
            .read(chatProvider.notifier)
            .toggleReaction(
              threadId: threadId,
              messageId: message.id,
              emoji: emoji,
            );
      },
      onSetDefaultReaction: (emoji) async {
        await storage.setDefaultReactionEmoji(emoji);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Default quick reaction set to $emoji')),
        );
      },
      onReply: () => onReply(message),
      onEdit:
          message.isMe &&
              (message.type == MessageType.text ||
                  message.type == MessageType.image ||
                  message.type == MessageType.video)
          ? () {
              textController.text = message.text;
              onEdit(message);
              focusNode.requestFocus();
            }
          : null,
      onRetry: message.isMe && message.status == MessageStatus.error
          ? () => ref
                .read(chatProvider.notifier)
                .retryMessage(threadId: threadId, messageId: message.id)
          : null,
      onForward: () => ForwardTargetSheet.show(context, messages: [message]),
      onMoreReactions: () {
        showModalBottomSheet<void>(
          context: context,
          backgroundColor: context.colors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (sheetContext) => SafeArea(
            top: false,
            child: AppEmojiPicker(
              height: 300,
              onEmojiSelected: (emoji) {
                Navigator.of(sheetContext).pop();
                unawaited(
                  ref
                      .read(localStorageServiceProvider)
                      .addRecentReactionEmoji(emoji),
                );
                ref
                    .read(chatProvider.notifier)
                    .toggleReaction(
                      threadId: threadId,
                      messageId: message.id,
                      emoji: emoji,
                    );
              },
            ),
          ),
        );
      },
      onCopy: () {
        Clipboard.setData(ClipboardData(text: message.text));
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
      },
      onPin: () {
        ref
            .read(chatProvider.notifier)
            .pinMessage(threadId: threadId, messageId: message.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              message.isPinned
                  ? 'Message unpinned'
                  : 'Message pinned to header',
            ),
          ),
        );
      },
      onSelect: () => selectMessage(message),
      onDelete: () async {
        final choice = await DeleteMessageDialog.show(
          context,
          count: 1,
          canDeleteForEveryone: message.isMe,
          peerName: recipientName,
        );
        if (choice == DeleteMessageChoice.cancel || !context.mounted) return;
        await ref
            .read(chatProvider.notifier)
            .deleteMessage(
              threadId: threadId,
              messageId: message.id,
              forEveryone: choice == DeleteMessageChoice.deleteForEveryone,
            );
      },
    );
  }

  Future<void> _sendMediaReply(
    ChatMessage targetMessage,
    String replyText,
  ) async {
    final trimmed = replyText.trim();
    if (trimmed.isEmpty) return;
    final preview = targetMessage.text.isNotEmpty
        ? targetMessage.text
        : (targetMessage.type == MessageType.video ? '🎥 Video' : '📷 Photo');
    await ref
        .read(chatProvider.notifier)
        .sendMessage(
          threadId: threadId,
          text: trimmed,
          replyTo: ReplyData(
            originalMessageId: targetMessage.id,
            senderId: targetMessage.isMe
                ? 'me'
                : (targetMessage.senderName ?? 'user'),
            senderName: targetMessage.isMe
                ? 'You'
                : (targetMessage.senderName ?? 'User'),
            previewText: preview,
          ),
        );
  }
}
