import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/actions/chat_media_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_app_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_composer.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_message_list.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_pinned_banner.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_providers.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_reaction_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/app_emoji_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/channel_read_only_footer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/chat_scroll_sync.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/expandable_emoji_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/delete_message_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';

/// Parallel v2 Hybrid WhatsApp + Telegram In-Chat Screen (`/chat-v2/:threadId`).
class ChatV2Screen extends ConsumerStatefulWidget {
  final String threadId;

  const ChatV2Screen({super.key, required this.threadId});

  @override
  ConsumerState<ChatV2Screen> createState() => _ChatV2ScreenState();
}

class _ChatV2ScreenState extends ConsumerState<ChatV2Screen> {
  final TextEditingController _composerController = TextEditingController();
  final FocusNode _composerFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _itemKeys = {};

  bool _hasText = false;
  int _lastKnownMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _composerFocusNode.addListener(_onFocusChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final repo = ref.read(chatRepositoryProvider);
      unawaited(repo.openRoom(widget.threadId));
      unawaited(repo.markThreadRead(widget.threadId));
    });
  }

  void _onFocusChange() {
    if (_composerFocusNode.hasFocus) {
      ref.read(chatV2ControllerProvider(widget.threadId).notifier)
          .setShowEmojiPanel(false);
    }
  }

  @override
  void dispose() {
    final repo = ref.read(chatRepositoryProvider);
    unawaited(repo.closeRoom(widget.threadId));
    _composerFocusNode.removeListener(_onFocusChange);
    _composerController.dispose();
    _composerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _jumpToMessage(String messageId) {
    final ctrl = ref.read(chatV2ControllerProvider(widget.threadId).notifier);
    ctrl.flashHighlight(messageId);
    final targetContext = _itemKeys[messageId]?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        alignment: 0.4,
      );
    }
  }

  Future<void> _handleSend(ChatThread thread) async {
    final text = _composerController.text.trim();
    if (text.isEmpty) return;

    final uiState = ref.read(chatV2ControllerProvider(widget.threadId));
    final ctrl = ref.read(chatV2ControllerProvider(widget.threadId).notifier);
    final repo = ref.read(chatRepositoryProvider);

    _composerController.clear();
    setState(() => _hasText = false);
    ctrl.stopTypingBroadcast();

    if (uiState.editingMessage != null) {
      final target = uiState.editingMessage!;
      ctrl.setEditingMessage(null);
      await repo.editMessage(
        threadId: thread.id,
        messageId: target.id,
        newText: text,
      );
      return;
    }

    final reply = uiState.replyingTo;
    ctrl.setReplyingTo(null);
    await repo.sendMessage(
      threadId: thread.id,
      text: text,
      replyTo: reply == null
          ? null
          : ReplyData(
              originalMessageId: reply.id,
              senderId: reply.isMe ? 'me' : (thread.otherUserId ?? ''),
              senderName: reply.isMe ? 'You' : (reply.senderName ?? thread.title),
              previewText: reply.text,
            ),
    );
  }

  Future<void> _handleDeleteMessages(
    ChatThread thread,
    List<ChatMessage> targets,
  ) async {
    if (targets.isEmpty) return;
    final allMine = targets.every((m) => m.isMe);
    final choice = await DeleteMessageDialog.show(
      context,
      canDeleteForEveryone: allMine,
    );
    if (choice == DeleteMessageChoice.cancel || !mounted) return;
    final repo = ref.read(chatRepositoryProvider);
    for (final m in targets) {
      await repo.deleteMessage(
        threadId: thread.id,
        messageId: m.id,
        forEveryone: choice == DeleteMessageChoice.deleteForEveryone,
      );
    }
    ref.read(chatV2ControllerProvider(widget.threadId).notifier)
        .clearSelection();
  }

  Future<void> _startCall(ChatThread thread, CallType type) async {
    final peerId = thread.otherUserId;
    if (peerId == null || peerId.isEmpty) return;
    await ref.read(callControllerProvider.notifier).startCall(
          calleeId: peerId,
          callType: type,
        );
  }

  @override
  Widget build(BuildContext context) {
    KeyboardHeightTracker.record(context);
    final colors = context.colors;
    final chatAsync = ref.watch(chatProvider);
    final thread = chatAsync.asData?.value.getThreadById(widget.threadId);
    final uiState = ref.watch(chatV2ControllerProvider(widget.threadId));
    final ctrl = ref.read(chatV2ControllerProvider(widget.threadId).notifier);
    final isPeerTyping =
        ref.watch(isPeerTypingProvider(widget.threadId)).asData?.value ?? false;

    if (thread == null) {
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(backgroundColor: colors.surface, elevation: 0),
        body: Center(
          child: Text(
            'Chat not found',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }

    // Track unseen messages arriving while scrolled up
    final currentCount = thread.messages.length;
    if (_lastKnownMessageCount > 0 && currentCount > _lastKnownMessageCount) {
      final delta = currentCount - _lastKnownMessageCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ctrl.incrementUnseenWhileScrolledUp(delta);
      });
    }
    _lastKnownMessageCount = currentCount;

    final pinnedMessages =
        thread.messages.where((m) => m.isPinned).toList(growable: false);
    final selectedMessages = thread.messages
        .where((m) => uiState.selectedMessageIds.contains(m.id))
        .toList(growable: false);

    final isChannelReadOnly = thread.isChannel &&
        thread.currentUserRole != 'owner' &&
        thread.currentUserRole != 'admin';

    return Scaffold(
      backgroundColor: colors.background,
      appBar: ChatV2AppBar(
        thread: thread,
        isPeerTyping: isPeerTyping,
        selectedCount: selectedMessages.length,
        canReplySelected: selectedMessages.length == 1 && !isChannelReadOnly,
        canInfoSelected:
            selectedMessages.length == 1 && selectedMessages.first.isMe,
        onBack: () => context.pop(),
        onOpenInfo: () => context.push('/room-info/${thread.id}'),
        onVoiceCall: thread.otherUserId != null
            ? () => _startCall(thread, CallType.audio)
            : null,
        onVideoCall: thread.otherUserId != null
            ? () => _startCall(thread, CallType.video)
            : null,
        onSearch: () => context.push('/room-info/${thread.id}'),
        onToggleMute: () =>
            ref.read(chatRepositoryProvider).toggleMuteThread(thread.id),
        onClearChat: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: colors.surface,
              title: Text(
                'Clear chat?',
                style: TextStyle(color: colors.textPrimary),
              ),
              content: Text(
                'Clear messages on this device? Past messages may appear again.',
                style: TextStyle(color: colors.textSecondary),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('Clear', style: TextStyle(color: colors.crimson)),
                ),
              ],
            ),
          );
          if (confirmed == true) {
            await ref.read(chatRepositoryProvider).clearHistory(thread.id);
          }
        },
        onClearSelection: ctrl.clearSelection,
        onReplySelected: () {
          if (selectedMessages.length == 1) {
            ctrl.setReplyingTo(selectedMessages.first);
            ctrl.clearSelection();
            _composerFocusNode.requestFocus();
          }
        },
        onStarSelected: () {
          for (final m in selectedMessages) {
            ctrl.toggleStar(m.id);
          }
          ctrl.clearSelection();
        },
        onPinSelected: () {
          if (selectedMessages.length == 1) {
            final m = selectedMessages.first;
            ref.read(chatRepositoryProvider).pinMessage(
                  threadId: thread.id,
                  messageId: m.id,
                );
            ctrl.clearSelection();
          }
        },
        onCopySelected: () {
          final combined = selectedMessages
              .map((m) => m.text)
              .where((t) => t.isNotEmpty)
              .join('\n');
          if (combined.isNotEmpty) {
            Clipboard.setData(ClipboardData(text: combined));
          }
          ctrl.clearSelection();
        },
        onForwardSelected: () {
          if (selectedMessages.isNotEmpty) {
            ForwardTargetSheet.show(
              context,
              messages: selectedMessages,
            );
            ctrl.clearSelection();
          }
        },
        onDeleteSelected: () => _handleDeleteMessages(thread, selectedMessages),
        onInfoSelected: () {
          if (selectedMessages.length == 1) {
            final m = selectedMessages.first;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Sent ${m.time} • ${m.status?.name ?? 'sent'}'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          ctrl.clearSelection();
        },
      ),
      body: Column(
        children: [
          ChatV2PinnedBanner(
            pinnedMessages: pinnedMessages,
            activeIndex: uiState.activePinnedIndex,
            onTapJump: (m) => _jumpToMessage(m.id),
            onCycle: () => ctrl.cyclePinned(pinnedMessages.length),
            onUnpin: isChannelReadOnly
                ? null
                : (m) => ref.read(chatRepositoryProvider).pinMessage(
                      threadId: thread.id,
                      messageId: m.id,
                    ),
          ),
          Expanded(
            child: ChatV2MessageList(
              thread: thread,
              scrollController: _scrollController,
              isPeerTyping: isPeerTyping,
              selectedIds: uiState.selectedMessageIds,
              starredIds: uiState.starredMessageIds,
              highlightedMessageId: uiState.highlightedMessageId,
              isScrolledUp: uiState.isScrolledUp,
              unseenWhileScrolledUp: uiState.unseenWhileScrolledUp,
              onScrollStateChanged: (scrolledUp) =>
                  ctrl.updateScrollState(isScrolledUp: scrolledUp),
              onJumpToBottom: () {
                _scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                );
                ctrl.updateScrollState(isScrolledUp: false);
              },
              onReply: (m) {
                ctrl.setReplyingTo(m);
                ChatScrollSync.ensureReplyTargetVisible(
                  _itemKeys[m.id]?.currentContext,
                );
                _composerFocusNode.requestFocus();
              },
              onTapMessage: (m) {
                if (uiState.isSelectionMode) {
                  ctrl.toggleSelection(m.id);
                }
              },
              onDoubleTapMessage: (m) {
                ref.read(chatRepositoryProvider).toggleReaction(
                      threadId: thread.id,
                      messageId: m.id,
                      emoji: '❤️',
                    );
              },
              onLongPressMessage: (m) {
                if (uiState.isSelectionMode) {
                  ctrl.toggleSelection(m.id);
                  return;
                }
                ChatV2ReactionOverlay.show(
                  context: context,
                  message: m,
                  isStarred: uiState.starredMessageIds.contains(m.id),
                  canEdit: m.isMe && m.type == MessageType.text,
                  canPin: !isChannelReadOnly,
                  onReact: (emoji) =>
                      ref.read(chatRepositoryProvider).toggleReaction(
                            threadId: thread.id,
                            messageId: m.id,
                            emoji: emoji,
                          ),
                  onOpenEmojiPicker: () => ctrl.setShowEmojiPanel(true),
                  onReply: () {
                    ctrl.setReplyingTo(m);
                    _composerFocusNode.requestFocus();
                  },
                  onCopy: () => Clipboard.setData(ClipboardData(text: m.text)),
                  onEdit: () {
                    ctrl.setEditingMessage(m);
                    _composerController.text = m.text;
                    setState(() => _hasText = m.text.trim().isNotEmpty);
                    _composerFocusNode.requestFocus();
                  },
                  onPin: () => ref.read(chatRepositoryProvider).pinMessage(
                        threadId: thread.id,
                        messageId: m.id,
                      ),
                  onStar: () => ctrl.toggleStar(m.id),
                  onForward: () => ForwardTargetSheet.show(
                    context,
                    messages: [m],
                  ),
                  onSelect: () => ctrl.toggleSelection(m.id),
                  onDelete: () => _handleDeleteMessages(thread, [m]),
                );
              },
              onTapQuotedMessage: _jumpToMessage,
              onTapReaction: (m, emoji) =>
                  ref.read(chatRepositoryProvider).toggleReaction(
                        threadId: thread.id,
                        messageId: m.id,
                        emoji: emoji,
                      ),
              onTapFailedMessage: (m) =>
                  ref.read(chatRepositoryProvider).retryMessage(
                        threadId: thread.id,
                        messageId: m.id,
                      ),
              itemKeys: _itemKeys,
            ),
          ),
          if (isChannelReadOnly)
            ChannelReadOnlyFooter(
              isMuted: thread.isMuted,
              onToggleMute: () =>
                  ref.read(chatRepositoryProvider).toggleMuteThread(thread.id),
            )
          else
            ChatV2Composer(
              controller: _composerController,
              focusNode: _composerFocusNode,
              replyingTo: uiState.replyingTo,
              editingMessage: uiState.editingMessage,
              showEmojiPanel: uiState.showEmojiPanel,
              isVideoNoteMode: uiState.isVideoNoteMode,
              hasText: _hasText,
              onChanged: (val) {
                final nextHasText = val.trim().isNotEmpty;
                if (nextHasText != _hasText) {
                  setState(() => _hasText = nextHasText);
                }
                ctrl.onComposerTextChanged(val);
              },
              onSend: () => _handleSend(thread),
              onToggleEmoji: () {
                if (uiState.showEmojiPanel) {
                  ChatScrollSync.preservePositionOnHeightDelta(
                    _scrollController,
                    -KeyboardHeightTracker.compactHeight,
                  );
                  ctrl.setShowEmojiPanel(false);
                  _composerFocusNode.requestFocus();
                } else {
                  _composerFocusNode.unfocus();
                  ChatScrollSync.preservePositionOnHeightDelta(
                    _scrollController,
                    KeyboardHeightTracker.compactHeight,
                  );
                  ctrl.setShowEmojiPanel(true);
                }
              },
              onOpenAttachmentSheet: () {
                ChatMediaActions(
                  context: context,
                  ref: ref,
                  threadId: thread.id,
                  onUploadingChanged: (_) {},
                  scrollToBottom: () {
                    if (_scrollController.hasClients) {
                      _scrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                ).openAttachmentSheet();
              },
              onOpenCamera: () {
                ChatMediaActions(
                  context: context,
                  ref: ref,
                  threadId: thread.id,
                  onUploadingChanged: (_) {},
                  scrollToBottom: () {},
                ).captureFromCamera();
              },
              onToggleMicVideoMode: ctrl.toggleVideoNoteMode,
              onStartVoiceRecording: () {
                if (uiState.isVideoNoteMode) {
                  ChatMediaActions(
                    context: context,
                    ref: ref,
                    threadId: thread.id,
                    onUploadingChanged: (_) {},
                    scrollToBottom: () {},
                  ).recordAndSendRoundVideo();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Recording voice note…'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
              onCancelReplyOrEdit: () {
                ctrl.setReplyingTo(null);
                ctrl.setEditingMessage(null);
              },
            ),
          if (uiState.showEmojiPanel && !isChannelReadOnly)
            ExpandableEmojiSheet(
              onDismiss: () {
                ChatScrollSync.preservePositionOnHeightDelta(
                  _scrollController,
                  -KeyboardHeightTracker.compactHeight,
                );
                ctrl.setShowEmojiPanel(false);
              },
              builder: (context, expandToFullView, gridPhysics) =>
                  AppEmojiPicker(
                height: null,
                onRequestExpand: expandToFullView,
                gridPhysics: gridPhysics,
                textEditingController: _composerController,
                onEmojiSelected: (_) {
                  setState(
                    () => _hasText = _composerController.text.trim().isNotEmpty,
                  );
                },
                onMediaSelected: (item) {
                  ref.read(chatProvider.notifier).sendMessage(
                        threadId: thread.id,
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
      ),
    );
  }
}
