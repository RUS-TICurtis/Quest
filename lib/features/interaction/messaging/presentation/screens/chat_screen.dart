import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/media_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_app_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/channel_read_only_footer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/chat_attachment_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_banner_overlays.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/chat_message_context_menu.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_image_viewer.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/fullscreen_video_player.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/create_poll_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/reaction_details_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/schedule_message_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/scheduled_messages_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_wallpaper.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/voice_note_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/whatsapp_text_field.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/composer/app_emoji_picker.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/first_time_chat_welcome.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_type_sheet.dart';

class CustomPayload extends CustomBubbleData {
  final dynamic payload;
  const CustomPayload(this.payload);

  @override
  String get contentType => 'custom';
}

class ChatScreen extends ConsumerStatefulWidget {
  final String threadId;
  final String? targetUserId;
  final String? contextId;
  final String? contextType;
  final String? recipientName;
  final bool embedded;

  const ChatScreen({
    super.key,
    required this.threadId,
    this.targetUserId,
    this.contextId,
    this.contextType,
    this.recipientName,
    this.embedded = false,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  late String _activeThreadId;
  bool _isResolvingThread = false;
  bool _isSearching = false;
  String _searchQuery = '';
  ChatMessage? _replyingMessage;
  ChatMessage? _editingMessage;
  bool _isSelectionMode = false;
  final Set<String> _selectedMessageIds = {};

  bool _showEmojiPicker = false;
  final FocusNode _focusNode = FocusNode();
  bool _isUploadingMedia = false;
  bool _isLoadingOlder = false;
  bool _hasMoreOlder = true;
  Timer? _typingDebounce;
  Timer? _draftDebounce;
  bool _isTypingLocal = false;
  bool _draftHydrated = false;
  late final ChatNotifier _chatNotifier;

  @override
  void initState() {
    super.initState();
    _chatNotifier = ref.read(chatProvider.notifier);
    _activeThreadId = widget.threadId;
    _isResolvingThread = (widget.targetUserId != null &&
            widget.targetUserId!.isNotEmpty) ||
        (widget.contextId != null && widget.contextId!.isNotEmpty);

    _scrollController.addListener(_onScrollPagination);
    _textController.addListener(_onTextChangedForTyping);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveAndMarkRead();
    });
  }

  void _onScrollPagination() {
    if (_isLoadingOlder || !_hasMoreOlder || !_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 80) {
      _loadOlderMessages();
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_activeThreadId.isEmpty || _activeThreadId == 'ai_coach') return;
    setState(() => _isLoadingOlder = true);
    final hasMore = await _chatNotifier.loadOlderMessages(_activeThreadId);
    if (mounted) {
      setState(() {
        _isLoadingOlder = false;
        _hasMoreOlder = hasMore;
      });
    }
  }

  void _onTextChangedForTyping() {
    if (_activeThreadId.isNotEmpty && _editingMessage == null) {
      _draftDebounce?.cancel();
      _draftDebounce = Timer(const Duration(milliseconds: 250), () {
        unawaited(_chatNotifier.saveDraft(_activeThreadId, _textController.text));
      });
    }
    if (_activeThreadId.isEmpty || _activeThreadId == 'ai_coach') return;
    final hasText = _textController.text.trim().isNotEmpty;
    if (hasText && !_isTypingLocal) {
      _isTypingLocal = true;
      unawaited(_chatNotifier.setTyping(_activeThreadId, true));
    }
    _typingDebounce?.cancel();
    if (hasText) {
      _typingDebounce = Timer(const Duration(seconds: 2), () {
        if (_isTypingLocal) {
          _isTypingLocal = false;
          unawaited(_chatNotifier.setTyping(_activeThreadId, false));
        }
      });
    } else if (_isTypingLocal) {
      _isTypingLocal = false;
      unawaited(_chatNotifier.setTyping(_activeThreadId, false));
    }
  }

  Future<void> _resolveAndMarkRead() async {
    final notifier = _chatNotifier;
    try {
      if (widget.targetUserId != null && widget.targetUserId!.isNotEmpty) {
        final roomId =
            await notifier.getOrCreateRoomForUser(widget.targetUserId!);
        if (!mounted) return;
        setState(() {
          _activeThreadId = roomId;
          _isResolvingThread = false;
        });
      } else if (widget.contextId != null && widget.contextId!.isNotEmpty) {
        final roomId = await notifier.getOrCreateContextRoom(
          contextId: widget.contextId!,
          title: widget.recipientName ?? 'Discussion',
          roomType: widget.contextType ?? 'community',
        );
        if (!mounted) return;
        setState(() {
          _activeThreadId = roomId;
          _isResolvingThread = false;
        });
      }
      if (_activeThreadId.isNotEmpty) {
        await notifier.openRoom(_activeThreadId);
      }
    } catch (_) {
      if (mounted) setState(() => _isResolvingThread = false);
    }
  }

  @override
  void dispose() {
    _typingDebounce?.cancel();
    _draftDebounce?.cancel();
    if (_activeThreadId.isNotEmpty && _editingMessage == null) {
      unawaited(_chatNotifier.saveDraft(_activeThreadId, _textController.text));
    }
    if (_isTypingLocal && _activeThreadId.isNotEmpty) {
      unawaited(_chatNotifier.setTyping(_activeThreadId, false));
    }
    if (_activeThreadId.isNotEmpty) {
      unawaited(_chatNotifier.closeRoom(_activeThreadId));
    }
    _scrollController.removeListener(_onScrollPagination);
    _textController.removeListener(_onTextChangedForTyping);
    _textController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();

    if (_editingMessage != null) {
      await ref.read(chatProvider.notifier).editMessage(
        threadId: _activeThreadId,
        messageId: _editingMessage!.id,
        newText: text,
      );
      _textController.clear();
      setState(() {
        _editingMessage = null;
      });
      return;
    }

    ReplyData? replyData;
    if (_replyingMessage != null) {
      replyData = ReplyData(
        originalMessageId: _replyingMessage!.id,
        senderId: _replyingMessage!.isMe
            ? 'me'
            : (_replyingMessage!.senderName ?? 'user'),
        senderName: _replyingMessage!.isMe
            ? 'You'
            : (_replyingMessage!.senderName ?? 'User'),
        previewText: _replyingMessage!.text,
      );
    }

    ref
        .read(chatProvider.notifier)
        .sendMessage(threadId: _activeThreadId, text: text, replyTo: replyData);

    _draftDebounce?.cancel();
    _textController.clear();
    unawaited(_chatNotifier.saveDraft(_activeThreadId, ''));
    setState(() {
      _replyingMessage = null;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openAttachmentSheet() {
    ChatAttachmentSheet.show(
      context: context,
      onPickGallery: _showMediaPickerOptions,
      onCreatePoll: _showCreatePollDialog,
    );
  }

  void _showMediaPickerOptions() {
    final colors = context.colors;
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(LucideIcons.image, color: colors.questBlue),
              title: Text('Send Photo', style: TextStyle(color: colors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendMedia(isVideo: false);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.video, color: colors.questBlue),
              title: Text('Send Video', style: TextStyle(color: colors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendMedia(isVideo: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendMedia({required bool isVideo}) async {
    final picker = ImagePicker();
    try {
      final XFile? file = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(source: ImageSource.gallery);

      if (file == null) return;

      setState(() => _isUploadingMedia = true);

      String? uploadedUrl;
      if (!isVideo) {
        uploadedUrl = await MediaServiceGateway.uploadImage(
          File(file.path),
          MediaPurpose.chat,
        );
      } else {
        final res = await MediaServiceGateway.uploadVideo(
          File(file.path),
          MediaPurpose.chat,
        );
        uploadedUrl = res?.url;
      }

      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        if (mounted) {
          setState(() => _isUploadingMedia = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Media upload failed. Please try again.')),
          );
        }
        return;
      }
      await ref.read(chatProvider.notifier).sendMessage(
            threadId: _activeThreadId,
            text: isVideo ? '📹 Video' : '📷 Photo',
            type: isVideo ? MessageType.video : MessageType.image,
            mediaUrl: uploadedUrl,
          );

      if (mounted) {
        setState(() => _isUploadingMedia = false);
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('[ChatScreen] Media upload error: $e');
      if (mounted) {
        setState(() => _isUploadingMedia = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send media: $e')),
        );
      }
    }
  }

  void _showCreatePollDialog() {
    CreatePollDialog.show(
      context: context,
      onCreate: (q, o1, o2) {
        ref.read(chatProvider.notifier).sendMessage(
              threadId: _activeThreadId,
              text: q,
              type: MessageType.poll,
              pollData: PollData(
                question: q,
                options: [
                  PollOption(id: 'opt_1', title: o1),
                  PollOption(id: 'opt_2', title: o2),
                ],
              ),
            );
        _scrollToBottom();
      },
    );
  }

  void _confirmClearHistory(BuildContext context, String targetId) {
    final colors = context.colors;
    final isAi = targetId == 'ai_coach';
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          isAi ? 'Reset Cortex Conversation?' : 'Clear Local Chat Cache?',
          style: TextStyle(color: colors.textPrimary),
        ),
        content: Text(
          isAi
              ? 'This clears your local conversation with Cortex and restores the welcome prompt.'
              : 'This clears cached messages on this device. Messages stored on the server may re-sync.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dialogCtx);
              ref.read(chatProvider.notifier).clearHistory(targetId);
            },
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteChat(BuildContext context, String targetId) {
    if (targetId == 'ai_coach') return;
    final colors = context.colors;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Delete Chat?', style: TextStyle(color: colors.textPrimary)),
        content: Text(
          'This will remove the conversation from your inbox and clear local messages.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dialogCtx);
              ref.read(chatProvider.notifier).deleteThread(targetId);
              if (mounted) {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/connect');
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _onBubbleTap(ChatMessage msg) {
    if (_isSelectionMode) {
      setState(() {
        if (_selectedMessageIds.contains(msg.id)) {
          _selectedMessageIds.remove(msg.id);
          if (_selectedMessageIds.isEmpty) _isSelectionMode = false;
        } else {
          _selectedMessageIds.add(msg.id);
        }
      });
      return;
    }
    if (msg.isMe && msg.status == MessageStatus.error) {
      HapticFeedback.lightImpact();
      ref.read(chatProvider.notifier).retryMessage(
            threadId: _activeThreadId,
            messageId: msg.id,
          );
    }
  }

  bool _isLegacyMediaUrl(String text, {required bool isSticker}) {
    final trimmed = text.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return false;
    }
    if (trimmed.contains(' ')) return false;
    final lower = trimmed.toLowerCase();
    final isKlipyOrTenor = lower.contains('klipy.com') ||
        lower.contains('tenor.com') ||
        lower.contains('giphy.com');
    if (isSticker) {
      return isKlipyOrTenor && lower.endsWith('.webp');
    }
    return lower.endsWith('.gif') || (isKlipyOrTenor && !lower.endsWith('.webp'));
  }

  void _openImageViewer(
    ChatMessage msg, {
    required String imageUrl,
    QuestMediaCategory category = QuestMediaCategory.images,
  }) {
    HapticFeedback.lightImpact();
    FullscreenImageViewer.open(
      context,
      imageUrl: imageUrl,
      heroTag: 'media_${msg.id}',
      caption: msg.type == MessageType.image && msg.text.isNotEmpty
          ? msg.text
          : null,
      roomId: _activeThreadId,
      category: category,
      onShare: () => ForwardTargetSheet.show(context, messages: [msg]),
    );
  }

  void _openVideoViewer(ChatMessage msg) {
    final url = msg.mediaUrl;
    if (url == null || url.isEmpty) return;
    HapticFeedback.lightImpact();
    FullscreenVideoPlayer.open(
      context,
      videoUrl: url,
      caption: msg.text.isNotEmpty ? msg.text : null,
      roomId: _activeThreadId,
      onShare: () => ForwardTargetSheet.show(context, messages: [msg]),
    );
  }

  void _showMessageContextMenu(ChatMessage msg) {
    final storage = ref.read(localStorageServiceProvider);
    ChatMessageContextMenu.show(
      context: context,
      msg: msg,
      recentReactions: storage.getRecentReactionEmojis(),
      defaultReaction: storage.getDefaultReactionEmoji(),
      onReaction: (emoji) {
        ref.read(chatProvider.notifier).toggleReaction(
              threadId: _activeThreadId,
              messageId: msg.id,
              emoji: emoji,
            );
      },
      onSetDefaultReaction: (emoji) async {
        await storage.setDefaultReactionEmoji(emoji);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Default quick reaction set to $emoji')),
          );
        }
      },
      onReply: () {
        setState(() {
          _replyingMessage = msg;
        });
      },
      onEdit: (msg.isMe && msg.type == MessageType.text)
          ? () {
              setState(() {
                _editingMessage = msg;
                _textController.text = msg.text;
              });
              _focusNode.requestFocus();
            }
          : null,
      onRetry: (msg.isMe && msg.status == MessageStatus.error)
          ? () => ref.read(chatProvider.notifier).retryMessage(
                threadId: _activeThreadId,
                messageId: msg.id,
              )
          : null,
      onForward: () => ForwardTargetSheet.show(context, messages: [msg]),
      onMoreReactions: () {
        showModalBottomSheet<void>(
          context: context,
          backgroundColor: context.colors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (sheetCtx) => SafeArea(
            top: false,
            child: AppEmojiPicker(
              height: 300,
              onEmojiSelected: (emoji) {
                Navigator.of(sheetCtx).pop();
                unawaited(
                  ref
                      .read(localStorageServiceProvider)
                      .addRecentReactionEmoji(emoji),
                );
                ref.read(chatProvider.notifier).toggleReaction(
                      threadId: _activeThreadId,
                      messageId: msg.id,
                      emoji: emoji,
                    );
              },
            ),
          ),
        );
      },
      onCopy: () {
        Clipboard.setData(ClipboardData(text: msg.text));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied to clipboard')),
        );
      },
      onPin: () {
        ref.read(chatProvider.notifier).pinMessage(
              threadId: _activeThreadId,
              messageId: msg.id,
            );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isPinned ? 'Message unpinned' : 'Message pinned to header'),
          ),
        );
      },
      onSelect: () {
        setState(() {
          _isSelectionMode = true;
          _selectedMessageIds.add(msg.id);
        });
      },
      onDelete: () {
        ref.read(chatProvider.notifier).deleteMessage(
              threadId: _activeThreadId,
              messageId: msg.id,
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;

    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (chatState == null || _isResolvingThread) {
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.surface,
          elevation: 0,
          title: Text(
            widget.recipientName ?? 'Chat',
            style: TextStyle(color: colors.textPrimary, fontSize: 17),
          ),
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
            onPressed: () => context.pop(),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: colors.questBlue),
        ),
      );
    }

    final thread =
        chatState.getThreadById(_activeThreadId) ??
        ChatThread(
          id: _activeThreadId,
          title: widget.recipientName ?? 'Discussion',
          subtitle: '',
          time: 'Now',
          unread: 0,
          isAiCoach: false,
          messages: [],
        );

    final isAi = thread.isAiGuide;
    final telegramBlue = colors.questBlue;

    if (!_draftHydrated &&
        _editingMessage == null &&
        _textController.text.isEmpty &&
        thread.draftText != null &&
        thread.draftText!.isNotEmpty) {
      _draftHydrated = true;
      final savedDraft = thread.draftText!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _editingMessage == null &&
            _textController.text.isEmpty) {
          _textController.text = savedDraft;
          _textController.selection = TextSelection.collapsed(
            offset: savedDraft.length,
          );
        }
      });
    } else if (!_draftHydrated && !_isResolvingThread) {
      _draftHydrated = true;
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildTelegramAppBar(thread, isAi, telegramBlue),
      body: TelegramWallpaper(
        isDark: isDark,
        child: Column(
          children: [
            // Pinned Message Banner (Telegram header pin bar)
            if (thread.pinnedMessageText != null &&
                thread.pinnedMessageText!.isNotEmpty)
              _buildPinnedHeaderBanner(thread.pinnedMessageText!),

            // Messages list with Telegram bubble styling & grouping
            Expanded(
              child: _buildMessagesListView(thread),
            ),

            // AI Suggestion Chips (if available)
            if (isAi && thread.aiSuggestions.isNotEmpty)
              AiSuggestionsBar(
                suggestions: thread.aiSuggestions,
                onSuggestionSelected: (prompt) {
                  ref
                      .read(chatProvider.notifier)
                      .sendMessage(threadId: _activeThreadId, text: prompt);
                  _scrollToBottom();
                },
              ),

            // Active Reply Preview Banner
            if (_replyingMessage != null)
              ReplyPreviewBanner(
                message: _replyingMessage!,
                onCancel: () {
                  setState(() {
                    _replyingMessage = null;
                  });
                },
              ),
            // Active Edit Preview Banner
            if (_editingMessage != null)
              EditPreviewBanner(
                message: _editingMessage!,
                onCancel: () {
                  setState(() {
                    _editingMessage = null;
                    _textController.clear();
                  });
                },
              ),

            if (_activeThreadId.isNotEmpty && _activeThreadId != 'ai_coach')
              Consumer(
                builder: (context, ref, _) {
                  final scheduled =
                      ref.watch(scheduledMessagesProvider(_activeThreadId)).value ??
                          const [];
                  if (scheduled.isEmpty) return const SizedBox.shrink();
                  return InkWell(
                    onTap: () => ScheduledMessagesSheet.show(
                      context,
                      threadId: _activeThreadId,
                    ),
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
                onToggleMute: () => ref
                    .read(chatProvider.notifier)
                    .toggleMuteThread(_activeThreadId),
              )
            else ...[
              _buildMessageInput(isDark),
              if (_showEmojiPicker)
                AppEmojiPicker(
                  height: 280,
                  textEditingController: _textController,
                  onEmojiSelected: (emoji) {},
                  onMediaSelected: (item) {
                    ref.read(chatProvider.notifier).sendMessage(
                      threadId: _activeThreadId,
                      text: '',
                      type: item.isSticker
                          ? MessageType.sticker
                          : MessageType.gif,
                      mediaUrl: item.mediaUrl,
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildTelegramAppBar(
    ChatThread thread,
    bool isAi,
    Color telegramBlue,
  ) {
    final isPeerTyping =
        ref.watch(isPeerTypingProvider(_activeThreadId)).value ?? false;
    return ChatAppBar(
      thread: thread,
      isAi: isAi,
      isPeerTyping: isPeerTyping,
      embedded: widget.embedded,
      isSearching: _isSearching,
      searchController: _searchController,
      searchQuery: _searchQuery,
      onSearchChanged: (val) {
        setState(() {
          _searchQuery = val.trim();
        });
      },
      onCloseSearch: () {
        setState(() {
          _isSearching = false;
          _searchQuery = '';
          _searchController.clear();
        });
      },
      isSelectionMode: _isSelectionMode,
      selectedMessageIds: _selectedMessageIds,
      onCloseSelection: () {
        setState(() {
          _isSelectionMode = false;
          _selectedMessageIds.clear();
        });
      },
      onForwardSelected: () {
        final selectedMessages = thread.messages.where((m) => _selectedMessageIds.contains(m.id)).toList();
        if (selectedMessages.isEmpty) return;
        ForwardTargetSheet.show(
          context,
          messages: selectedMessages,
          onForwarded: () => setState(() { _isSelectionMode = false; _selectedMessageIds.clear(); }),
        );
      },
      onDeleteSelected: () {
        for (var id in _selectedMessageIds) {
          ref.read(chatProvider.notifier).deleteMessage(
                threadId: _activeThreadId,
                messageId: id,
              );
        }
        setState(() {
          _isSelectionMode = false;
          _selectedMessageIds.clear();
        });
      },
      onSearchPressed: () {
        setState(() {
          _isSearching = true;
        });
      },
      onCallPressed: () {
        final calleeId = thread.otherUserId;
        if (thread.isGroup || thread.isChannel || calleeId == null || calleeId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('1:1 calls are available in direct messages')),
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
                      roomId: _activeThreadId,
                    );
                if (mounted) {
                  router.push('/call/${session.id}');
                }
              } catch (e) {
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(content: Text('Could not start call: $e')),
                  );
                }
              }
            },
          ),
        );
      },
      onMutePressed: () {
        ref.read(chatProvider.notifier).toggleMuteThread(_activeThreadId);
      },
      onClearHistoryPressed: () {
        _confirmClearHistory(context, _activeThreadId);
      },
      onDeleteChatPressed: () {
        _confirmDeleteChat(context, _activeThreadId);
      },
      onInfoPressed: () async {
        final route = isAi
            ? '/connect/ai_coach/profile?fromChat=true'
            : '/connect/room/$_activeThreadId/info';
        final res = await context.push<String>(route);
        if (res == 'search' && mounted) {
          setState(() => _isSearching = true);
        }
      },
    );
  }

  Widget _buildPinnedHeaderBanner(String pinnedText) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(bottom: BorderSide(color: Colors.black26, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 28,
            decoration: BoxDecoration(
              color: context.colors.questBlue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Icon(LucideIcons.pin, color: context.colors.questBlue, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Pinned Message',
                  style: TextStyle(
                    color: context.colors.questBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  pinnedText,
                  style: TextStyle(color: context.colors.textSecondary, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesListView(ChatThread thread) {
    final messages = thread.messages;

    // Resolve continuous message grouping (Telegram radius & tail behavior)
    final groupingInfos = messages.map((m) {
      return MessageGroupingInfo(
        senderId: m.isMe ? 'me' : (m.senderName ?? 'peer'),
        sentAt: m.sentAt ?? DateTime.now(),
      );
    }).toList();

    final positions = MessageGrouping.resolve(
      groupingInfos,
      timeThreshold: const Duration(minutes: 2),
    );

    final isPeerTyping =
        ref.watch(isPeerTypingProvider(_activeThreadId)).value ?? false;

    if (messages.isEmpty && !isPeerTyping) {
      return FirstTimeChatWelcome(
        peerName: thread.name,
        isAiGuide: thread.isAiGuide,
        onSendGreeting: (text) {
          ref.read(chatProvider.notifier).sendMessage(
            threadId: _activeThreadId,
            text: text,
          );
        },
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      itemCount: messages.length + (isPeerTyping ? 1 : 0),
      itemBuilder: (context, index) {
        if (isPeerTyping && index == 0) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(left: 4, top: 4, bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.colors.questBlue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    thread.isAiGuide ? 'Thinking...' : 'Typing...',
                    style: TextStyle(
                      color: context.colors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final msgIndex = isPeerTyping ? index - 1 : index;
        final i = messages.length - 1 - msgIndex;
        final msg = messages[i];
        final groupPos = positions[i];
        final isAi = thread.isAiGuide;

        final prevDate = i > 0 ? messages[i - 1].sentAt : null;
        final curDate = msg.sentAt;
        final showDateChip = i == 0 ||
            (prevDate != null &&
                curDate != null &&
                (prevDate.year != curDate.year ||
                    prevDate.month != curDate.month ||
                    prevDate.day != curDate.day));

        String dateLabel = 'Today';
        if (curDate != null) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final msgDay = DateTime(curDate.year, curDate.month, curDate.day);
          final diff = today.difference(msgDay).inDays;
          if (diff == 0) {
            dateLabel = 'Today';
          } else if (diff == 1) {
            dateLabel = 'Yesterday';
          } else {
            dateLabel = '${curDate.month}/${curDate.day}/${curDate.year}';
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDateChip) DateSeparatorChip(text: dateLabel),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_isSelectionMode) {
                  _onBubbleTap(msg);
                } else if (msg.isMe && msg.status == MessageStatus.error) {
                  HapticFeedback.lightImpact();
                  ref.read(chatProvider.notifier).retryMessage(
                        threadId: _activeThreadId,
                        messageId: msg.id,
                      );
                } else {
                  _showMessageContextMenu(msg);
                }
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: msg.isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  _buildTelegramBubble(msg, groupPos, isAi),
                  if (msg.isMe && msg.status == MessageStatus.error)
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
          ],
        );
      },
    );
  }

  Widget _buildTelegramBubble(
    ChatMessage msg,
    MessageGroupPosition groupPos,
    bool isAi,
  ) {
    final isMe = msg.isMe;
    final senderName = isMe
        ? null
        : (msg.senderName ?? (isAi ? 'Quest AI' : null));
    final senderColor = isAi
        ? context.colors.questBlue
        : context.colors.auroraPurple;

    // 1. Image message
    if (msg.type == MessageType.image && msg.mediaUrl != null) {
      return ImageMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        imageUrl: msg.mediaUrl!,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () {
          if (_isSelectionMode) {
            _onBubbleTap(msg);
          } else {
            _openImageViewer(msg, imageUrl: msg.mediaUrl!);
          }
        },
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
      );
    }

    // 1b. Sticker message (transparent background)
    final stickerUrl = msg.type == MessageType.sticker
        ? (msg.mediaUrl ?? (msg.text.startsWith('http') ? msg.text : null))
        : (_isLegacyMediaUrl(msg.text, isSticker: true) ? msg.text.trim() : null);
    if (stickerUrl != null && stickerUrl.isNotEmpty) {
      return StickerMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        mediaUrl: stickerUrl,
        reactions: msg.reactions,
        onTap: () {
          if (_isSelectionMode) {
            _onBubbleTap(msg);
          } else {
            _openImageViewer(
              msg,
              imageUrl: stickerUrl,
              category: QuestMediaCategory.stickers,
            );
          }
        },
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
      );
    }

    // 1c. GIF message
    final gifUrl = msg.type == MessageType.gif
        ? (msg.mediaUrl ?? (msg.text.startsWith('http') ? msg.text : null))
        : (_isLegacyMediaUrl(msg.text, isSticker: false) ? msg.text.trim() : null);
    if (gifUrl != null && gifUrl.isNotEmpty) {
      return GifMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        mediaUrl: gifUrl,
        caption: msg.type == MessageType.gif && msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () {
          if (_isSelectionMode) {
            _onBubbleTap(msg);
          } else {
            _openImageViewer(
              msg,
              imageUrl: gifUrl,
              category: QuestMediaCategory.gifs,
            );
          }
        },
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
      );
    }

    // 2. Voice Note message
    if (msg.type == MessageType.voiceNote) {
      return BubbleContainer(
        isMe: isMe,
        position: groupPos,
        reactions: msg.reactions,
        onLongPress: () => _showMessageContextMenu(msg),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: VoiceNoteBubble(
            durationSeconds: msg.voiceDurationSeconds > 0
                ? msg.voiceDurationSeconds
                : 10,
            isMe: msg.isMe,
            mediaUrl: msg.mediaUrl,
          ),
        ),
      );
    }

    // 3. File attachment message
    if (msg.type == MessageType.file) {
      return FileMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        fileName: msg.fileName ?? 'file.pdf',
        fileSize: msg.fileSize ?? 1024000,
        fileUrl: msg.mediaUrl ?? 'https://quest.app/files/file.pdf',
        reactions: msg.reactions,
        onLongPress: () => _showMessageContextMenu(msg),
      );
    }

    // 4. Poll message
    if (msg.type == MessageType.poll && msg.pollData != null) {
      return PollMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        groupPosition: groupPos,
        pollData: msg.pollData!,
        reactions: msg.reactions,
        onVote: (optId) => ref.read(chatProvider.notifier).votePoll(
          threadId: _activeThreadId,
          messageId: msg.id,
          optionId: optId,
        ),
      );
    }

    // 5. Video message
    if (msg.type == MessageType.video && msg.mediaUrl != null) {
      return VideoMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        videoUrl: msg.mediaUrl!,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () {
          if (_isSelectionMode) {
            _onBubbleTap(msg);
          } else {
            _openVideoViewer(msg);
          }
        },
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
      );
    }

    // 6. Standard Text message
    return TextMessageBubble(
      messageId: msg.id,
      isMeSender: isMe,
      time: msg.time,
      text: msg.text,
      status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
      groupPosition: groupPos,
      senderName: senderName,
      senderColor: senderColor,
      replyTo: msg.replyTo,
      reactions: msg.reactions,
      searchQuery: _searchQuery,
      linkPreview: msg.linkTargetRoute != null
          ? ChatLinkPreviewData(
              url: msg.linkTargetRoute!,
              title: msg.linkTitle ?? 'Explore Quest',
              desc: msg.linkSubtitle ?? 'Discover community quests',
              layout: LinkPreviewLayout.sideMedia,
            )
          : null,
      onTap: () => _onBubbleTap(msg),
      onDoubleTap: () {
        HapticFeedback.lightImpact();
        final defaultEmoji =
            ref.read(localStorageServiceProvider).getDefaultReactionEmoji();
        ref.read(chatProvider.notifier).toggleReaction(
              threadId: _activeThreadId,
              messageId: msg.id,
              emoji: defaultEmoji,
            );
      },
      onLongPress: () => _showMessageContextMenu(msg),
      onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
        threadId: _activeThreadId,
        messageId: msg.id,
        emoji: emoji,
      ),
      onReactionLongPress: () =>
          ReactionDetailsSheet.show(context, reactions: msg.reactions),
    );
  }

  void _toggleEmojiPicker() {
    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
      if (_showEmojiPicker) {
        _focusNode.unfocus();
      } else {
        _focusNode.requestFocus();
      }
    });
  }

  Future<void> _scheduleCurrentMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _activeThreadId.isEmpty) return;
    final scheduledAt = await ScheduleMessageSheet.show(context);
    if (scheduledAt == null || !mounted) return;

    await ref.read(chatProvider.notifier).scheduleMessage(
          threadId: _activeThreadId,
          text: text,
          scheduledAt: scheduledAt,
        );
    _draftDebounce?.cancel();
    _textController.clear();
    unawaited(_chatNotifier.saveDraft(_activeThreadId, ''));
    if (mounted) {
      setState(() => _replyingMessage = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message scheduled')),
      );
    }
  }

  Widget _buildMessageInput(bool isDark) {
    return WhatsAppTextField(
      controller: _textController,
      focusNode: _focusNode,
      hintText: 'Message',
      onSend: _sendMessage,
      onSchedulePressed:
          _activeThreadId == 'ai_coach' ? null : _scheduleCurrentMessage,
      onAttachmentPressed: _openAttachmentSheet,
      onToggleEmoji: _toggleEmojiPicker,
      onVoiceNoteRecorded: (seconds, filePath) => ref.read(chatProvider.notifier).sendVoiceNote(
        _activeThreadId,
        durationSeconds: seconds,
        filePath: filePath,
      ),
      emojiPickerVisible: _showEmojiPicker,
      isBusy: _isUploadingMedia,
      maxLines: 5,
      minLines: 1,
      onSubmitted: (_) => _sendMessage(),
    );
  }
}
