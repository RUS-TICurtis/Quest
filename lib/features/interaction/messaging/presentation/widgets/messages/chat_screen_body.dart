import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/group/group_call_live_banner.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/actions/chat_media_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/actions/chat_message_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_pinned_banner.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/app_emoji_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/channel_read_only_footer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/chat_scroll_sync.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/expandable_emoji_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/mention_autocomplete_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/whatsapp_text_field.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/messages/chat_messages_list.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/scheduled_messages_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_banner_overlays.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_desktop_drop_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_wallpaper.dart';

class ChatScreenBody extends ConsumerWidget {
  final ChatThread thread;
  final String threadId;
  final String recipientName;
  final String searchQuery;
  final bool isDark;
  final bool isSelectionMode;
  final bool isScrolledUp;
  final bool isUploadingMedia;
  final bool showEmojiPicker;
  final bool showAiSuggestions;
  final int unreadCount;
  final int activePinnedIndex;
  final String? highlightedMessageId;
  final Map<String, GlobalKey>? itemKeys;
  final ScrollController scrollController;
  final TextEditingController textController;
  final FocusNode focusNode;
  final ChatMessage? replyingMessage;
  final ChatMessage? editingMessage;
  final ChatMessageActions messageActions;
  final VoidCallback onScrollToBottom;
  final VoidCallback onClearUnread;
  final ValueChanged<String>? onJumpToMessage;
  final ValueChanged<int>? onCyclePinned;
  final VoidCallback onToggleAiSuggestions;
  final VoidCallback onCancelReply;
  final VoidCallback onCancelEdit;
  final VoidCallback onSend;
  final VoidCallback onSendSilently;
  final VoidCallback onScheduleCurrentMessage;
  final VoidCallback onToggleEmojiPicker;
  final VoidCallback? onDismissEmojiPicker;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<int> onMessageCountChanged;
  final ValueChanged<bool> onUploadingChanged;

  const ChatScreenBody({
    super.key,
    required this.thread,
    required this.threadId,
    required this.recipientName,
    required this.searchQuery,
    required this.isDark,
    required this.isSelectionMode,
    required this.isScrolledUp,
    required this.isUploadingMedia,
    required this.showEmojiPicker,
    required this.showAiSuggestions,
    required this.unreadCount,
    this.activePinnedIndex = 0,
    this.highlightedMessageId,
    this.itemKeys,
    required this.scrollController,
    required this.textController,
    required this.focusNode,
    required this.replyingMessage,
    required this.editingMessage,
    required this.messageActions,
    required this.onScrollToBottom,
    required this.onClearUnread,
    this.onJumpToMessage,
    this.onCyclePinned,
    required this.onToggleAiSuggestions,
    required this.onCancelReply,
    required this.onCancelEdit,
    required this.onSend,
    required this.onSendSilently,
    required this.onScheduleCurrentMessage,
    required this.onToggleEmojiPicker,
    this.onDismissEmojiPicker,
    required this.onReply,
    required this.onMessageCountChanged,
    required this.onUploadingChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    KeyboardHeightTracker.record(context);
    final colors = context.colors;
    final mediaActions = ChatMediaActions(
      context: context,
      ref: ref,
      threadId: threadId,
      onUploadingChanged: onUploadingChanged,
      scrollToBottom: onScrollToBottom,
    );

    final pinnedMessages = thread.messages
        .where((m) => m.isPinned)
        .toList(growable: false);
    final isChannelReadOnly = thread.isChannel && !thread.canSendMessages;

    return ChatDesktopDropOverlay(
      enabled: !isChannelReadOnly,
      chatName: thread.name,
      onFilesDropped: (files, {required asFile}) =>
          mediaActions.sendDroppedFiles(files: files, asFile: asFile),
      child: TelegramWallpaper(
      isDark: isDark,
      child: Column(
        children: [
          if (thread.isGroup) GroupCallLiveBanner(chatRoomId: threadId),
          ChatV2PinnedBanner(
            pinnedMessages: pinnedMessages,
            activeIndex: activePinnedIndex,
            onTapJump: (m) => onJumpToMessage?.call(m.id),
            onCycle: () => onCyclePinned?.call(pinnedMessages.length),
            onUnpin: isChannelReadOnly
                ? null
                : (m) => ref
                      .read(chatProvider.notifier)
                      .pinMessage(threadId: threadId, messageId: m.id),
          ),
          Expanded(
            child: Builder(
              builder: (context) {
                onMessageCountChanged(thread.messages.length);
                return Stack(
                  children: [
                    ChatMessagesList(
                      thread: thread,
                      threadId: threadId,
                      scrollController: scrollController,
                      recipientName: recipientName,
                      searchQuery: searchQuery,
                      isSelectionMode: isSelectionMode,
                      highlightedMessageId: highlightedMessageId,
                      itemKeys: itemKeys,
                      onSendGreeting: (value) {
                        final isStickerUrl = value.startsWith('http://') ||
                            value.startsWith('https://');
                        ref.read(chatProvider.notifier).sendMessage(
                              threadId: threadId,
                              text: isStickerUrl ? '' : value,
                              type: isStickerUrl
                                  ? MessageType.sticker
                                  : MessageType.text,
                              mediaUrl: isStickerUrl ? value : null,
                            );
                      },
                      onReply: onReply,
                      onBubbleTap: messageActions.onBubbleTap,
                      onDoubleTapReact: (message) {
                        ref
                            .read(chatProvider.notifier)
                            .toggleReaction(
                              threadId: threadId,
                              messageId: message.id,
                              emoji: '❤️',
                            );
                      },
                      onRetryMessage: (message) {
                        ref
                            .read(chatProvider.notifier)
                            .retryMessage(
                              threadId: threadId,
                              messageId: message.id,
                            );
                      },
                      onEnterSelection: messageActions.enterSelectionMode,
                      onShowContextMenu: (message, anchorRect) => messageActions
                          .showContextMenu(message, anchorRect: anchorRect),
                      onOpenImage: (message, url, category) =>
                          messageActions.openImageViewer(
                            message,
                            imageUrl: url,
                            category: category,
                          ),
                      onOpenVideo: messageActions.openVideoViewer,
                    ),
                    if (isScrolledUp)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onClearUnread();
                            onScrollToBottom();
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: context.colors.surface,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: context.colors.border,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.25,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  LucideIcons.chevronDown,
                                  size: 20,
                                  color: context.colors.textPrimary,
                                ),
                              ),
                              if (unreadCount > 0)
                                Positioned(
                                  top: -6,
                                  right: -2,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.colors.questBlue,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      unreadCount > 99 ? '99+' : '$unreadCount',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (thread.isAiGuide && thread.aiSuggestions.isNotEmpty) ...[
            if (thread.messages.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 4),
                  child: GestureDetector(
                    onTap: onToggleAiSuggestions,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.sparkles,
                            size: 12,
                            color: context.colors.questBlue,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Suggestions',
                            style: TextStyle(
                              color: context.colors.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            showAiSuggestions
                                ? LucideIcons.chevronDown
                                : LucideIcons.chevronUp,
                            size: 13,
                            color: context.colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (thread.messages.isEmpty || showAiSuggestions)
              AiSuggestionsBar(
                suggestions: thread.aiSuggestions,
                onSuggestionSelected: (prompt) {
                  ref
                      .read(chatProvider.notifier)
                      .sendMessage(threadId: threadId, text: prompt);
                  onScrollToBottom();
                },
              ),
          ],
          if (replyingMessage != null)
            ReplyPreviewBanner(
              message: replyingMessage!,
              onCancel: onCancelReply,
            ),
          if (editingMessage != null)
            EditPreviewBanner(message: editingMessage!, onCancel: onCancelEdit),
          if (threadId.isNotEmpty && threadId != 'ai_coach')
            Consumer(
              builder: (context, ref, _) {
                final scheduled =
                    ref.watch(scheduledMessagesProvider(threadId)).value ??
                    const [];
                if (scheduled.isEmpty) return const SizedBox.shrink();
                return InkWell(
                  onTap: () =>
                      ScheduledMessagesSheet.show(context, threadId: threadId),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    color: colors.surface,
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.calendarClock,
                          size: 15,
                          color: colors.questBlue,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${scheduled.length} scheduled ${scheduled.length == 1 ? 'message' : 'messages'}',
                          style: TextStyle(
                            color: colors.questBlue,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 15,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (thread.isChannel && !thread.canSendMessages)
            ChannelReadOnlyFooter(
              isMuted: thread.isMuted,
              isMember: thread.currentUserRole != null,
              onToggleMute: () =>
                  ref.read(chatProvider.notifier).toggleMuteThread(threadId),
            )
          else ...[
            if (thread.isGroup)
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: textController,
                builder: (ctx, value, _) {
                  final match = RegExp(
                    r'(?:^|\s)@([a-zA-Z0-9_]*)$',
                  ).firstMatch(value.text);
                  if (match == null) return const SizedBox.shrink();
                  final participants =
                      ref.watch(roomParticipantsProvider(threadId)).value ??
                      const [];
                  if (participants.isEmpty) return const SizedBox.shrink();
                  return MentionAutocompleteOverlay(
                    participants: participants,
                    query: match.group(1) ?? '',
                    onSelect: (member) {
                      final handle = (member.username?.isNotEmpty ?? false)
                          ? member.username!
                          : member.name.split(' ').first;
                      final replaced = value.text.replaceRange(
                        match.start + (value.text[match.start] == '@' ? 0 : 1),
                        match.end,
                        '@$handle ',
                      );
                      textController.value = TextEditingValue(
                        text: replaced,
                        selection: TextSelection.collapsed(
                          offset: replaced.length,
                        ),
                      );
                      focusNode.requestFocus();
                    },
                  );
                },
              ),
            WhatsAppTextField(
              controller: textController,
              focusNode: focusNode,
              hintText: 'Message',
              onSend: onSend,
              onSendSilently: threadId == 'ai_coach' ? null : onSendSilently,
              onSchedulePressed: threadId == 'ai_coach'
                  ? null
                  : onScheduleCurrentMessage,
              onAttachmentPressed: mediaActions.openAttachmentSheet,
              onCameraPressed: mediaActions.captureFromCamera,
              onToggleEmoji: onToggleEmojiPicker,
              onRoundVideoPressed: threadId == 'ai_coach'
                  ? null
                  : mediaActions.recordAndSendRoundVideo,
              onVoiceNoteRecordedWithWaveform: (seconds, filePath, waveform) =>
                  ref
                      .read(chatProvider.notifier)
                      .sendVoiceNote(
                        threadId,
                        durationSeconds: seconds,
                        filePath: filePath,
                        waveform: waveform,
                      ),
              emojiPickerVisible: showEmojiPicker,
              isBusy: isUploadingMedia,
              maxLines: 6,
              minLines: 1,
              onSubmitted: (_) => onSend(),
            ),
            if (showEmojiPicker)
              ExpandableEmojiSheet(
                onDismiss: () {
                  ChatScrollSync.preservePositionOnHeightDelta(
                    scrollController,
                    -KeyboardHeightTracker.compactHeight,
                  );
                  (onDismissEmojiPicker ?? onToggleEmojiPicker)();
                },
                builder: (context, expandToFullView, gridPhysics) =>
                    AppEmojiPicker(
                  height: null,
                  onRequestExpand: expandToFullView,
                  gridPhysics: gridPhysics,
                  textEditingController: textController,
                  onEmojiSelected: (emoji) {},
                  onMediaSelected: (item) {
                    ref
                        .read(chatProvider.notifier)
                        .sendMessage(
                          threadId: threadId,
                          text: '',
                          type: item.isSticker
                              ? MessageType.sticker
                              : MessageType.gif,
                          mediaUrl: item.mediaUrl,
                        );
                  },
                ),
              ),
          ],
        ],
      ),
      ),
    );
  }
}
