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
import 'package:quest/features/interaction/messaging/presentation/widgets/media/telegram_media_gallery_viewer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_reaction_overlay.dart';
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
      final expMatch = RegExp(
        r'(?:qwst\.run|questrun-one\.vercel\.app)/experience/([a-zA-Z0-9_-]+)',
      ).firstMatch(route);
      final target = expMatch != null
          ? '/feed?experience=${expMatch.group(1)}'
          : (route.startsWith('/feed') ? route : '/feed');
      context.push(target);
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
    final thread = ref
        .read(chatProvider)
        .value
        ?.threads
        .where((t) => t.id == threadId)
        .firstOrNull;
    final mediaMessages = (thread?.messages ?? const <ChatMessage>[])
        .where(
          (m) =>
              (m.type == MessageType.image || m.type == MessageType.video) &&
              m.mediaUrl != null &&
              m.mediaUrl!.trim().isNotEmpty,
        )
        .toList();

    if (mediaMessages.length > 1 && category == QuestMediaCategory.images) {
      final byId = {for (final m in mediaMessages) m.id: m};
      final entries = mediaMessages
          .map(
            (m) => SharedMediaEntry(
              id: m.id,
              url: m.mediaUrl!,
              isVideo: m.type == MessageType.video,
              caption: m.text.isNotEmpty ? m.text : null,
              senderName: m.isMe ? 'You' : (m.senderName ?? thread?.name),
              timestampLabel: m.time,
              category: m.type == MessageType.video
                  ? QuestMediaCategory.video
                  : QuestMediaCategory.images,
            ),
          )
          .toList();
      final startIdx = mediaMessages.indexWhere((m) => m.id == message.id);
      TelegramMediaGalleryViewer.open(
        context,
        items: entries,
        initialIndex: startIdx >= 0 ? startIdx : 0,
        roomId: threadId,
        onForward: (entry) {
          final target = byId[entry.id];
          if (target != null) {
            ForwardTargetSheet.show(context, messages: [target]);
          }
        },
        onReply: (entry, replyText) async {
          final target = byId[entry.id];
          if (target != null) {
            await _sendMediaReply(target, replyText);
          }
        },
      );
      return;
    }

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
    final canEdit =
        message.isMe &&
        (message.type == MessageType.text ||
            message.type == MessageType.image ||
            message.type == MessageType.video);
    ChatV2ReactionOverlay.show(
      context: context,
      message: message,
      canEdit: canEdit,
      canPin: true,
      onReact: (emoji) {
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
      onOpenEmojiPicker: () {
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
      onReply: () => onReply(message),
      onCopy: () {
        Clipboard.setData(ClipboardData(text: message.text));
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
      },
      onEdit: () {
        if (!canEdit) return;
        textController.text = message.text;
        onEdit(message);
        focusNode.requestFocus();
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
      onForward: () => ForwardTargetSheet.show(context, messages: [message]),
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
                : ((targetMessage.senderId?.trim().isNotEmpty ?? false)
                    ? targetMessage.senderId!.trim()
                    : (targetMessage.senderName ?? 'user')),
            senderName: targetMessage.isMe
                ? 'You'
                : (targetMessage.senderName ?? 'User'),
            previewText: preview,
          ),
        );
  }
}
