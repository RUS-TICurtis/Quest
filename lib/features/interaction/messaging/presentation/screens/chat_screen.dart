import 'dart:async';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/core/utils/inline_markdown_editing_controller.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/schedule_message_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/actions/chat_message_actions.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_screen_app_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/messages/chat_screen_body.dart';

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
  final InlineMarkdownEditingController _textController =
      InlineMarkdownEditingController();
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
  Timer? _highlightTimer;
  DateTime? _lastTypingBroadcast;
  bool _isTypingLocal = false;
  bool _draftHydrated = false;
  bool _isScrolledUp = false;
  int _unreadWhileScrolledUp = 0;
  int _lastKnownMessageCount = 0;
  int _activePinnedIndex = 0;
  String? _highlightedMessageId;
  final Map<String, GlobalKey> _itemKeys = {};
  bool _showAiSuggestions = false;
  late final ChatNotifier _chatNotifier;

  @override
  void initState() {
    super.initState();
    _chatNotifier = ref.read(chatProvider.notifier);
    _activeThreadId = widget.threadId;
    _isResolvingThread =
        (widget.targetUserId != null && widget.targetUserId!.isNotEmpty) ||
        (widget.contextId != null && widget.contextId!.isNotEmpty);

    _scrollController.addListener(_onScrollPagination);
    _textController.addListener(_onTextChangedForTyping);
    _focusNode.addListener(_onComposerFocusChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveAndMarkRead();
    });
  }

  void _onScrollPagination() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.positions.lastOrNull;
    if (pos == null) return;
    final scrolledUp = pos.pixels > 160;
    if (scrolledUp != _isScrolledUp ||
        (!scrolledUp && _unreadWhileScrolledUp > 0)) {
      if (mounted) {
        setState(() {
          _isScrolledUp = scrolledUp;
          if (!scrolledUp) _unreadWhileScrolledUp = 0;
        });
      }
    }
    if (_isLoadingOlder || !_hasMoreOlder) return;
    if (pos.pixels >= pos.maxScrollExtent - 80) {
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
        unawaited(
          _chatNotifier.saveDraft(_activeThreadId, _textController.text),
        );
      });
    }
    if (_activeThreadId.isEmpty || _activeThreadId == 'ai_coach') return;
    final hasText = _textController.text.trim().isNotEmpty;
    final now = DateTime.now();
    if (hasText) {
      if (!_isTypingLocal ||
          _lastTypingBroadcast == null ||
          now.difference(_lastTypingBroadcast!) >=
              const Duration(milliseconds: 3500)) {
        _isTypingLocal = true;
        _lastTypingBroadcast = now;
        unawaited(_chatNotifier.setTyping(_activeThreadId, true));
      }
      _typingDebounce?.cancel();
      _typingDebounce = Timer(const Duration(seconds: 5), () {
        if (_isTypingLocal) {
          _isTypingLocal = false;
          unawaited(_chatNotifier.setTyping(_activeThreadId, false));
        }
      });
    } else if (_isTypingLocal) {
      _typingDebounce?.cancel();
      _isTypingLocal = false;
      unawaited(_chatNotifier.setTyping(_activeThreadId, false));
    }
  }

  Future<void> _resolveAndMarkRead() async {
    final notifier = _chatNotifier;
    try {
      if (widget.targetUserId != null && widget.targetUserId!.isNotEmpty) {
        final roomId = await notifier.getOrCreateRoomForUser(
          widget.targetUserId!,
        );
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

  void _jumpToMessage(String messageId) {
    _highlightTimer?.cancel();
    setState(() => _highlightedMessageId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _highlightedMessageId = null);
    });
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

  @override
  void dispose() {
    _typingDebounce?.cancel();
    _draftDebounce?.cancel();
    _highlightTimer?.cancel();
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
    _focusNode.removeListener(_onComposerFocusChanged);
    _textController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    final isEditingMediaCaption =
        _editingMessage != null &&
        (_editingMessage!.type == MessageType.image ||
            _editingMessage!.type == MessageType.video);
    if (text.isEmpty && !isEditingMediaCaption) return;

    HapticFeedback.lightImpact();

    if (_editingMessage != null) {
      await ref
          .read(chatProvider.notifier)
          .editMessage(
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
            : ((_replyingMessage!.senderId?.trim().isNotEmpty ?? false)
                ? _replyingMessage!.senderId!.trim()
                : (_replyingMessage!.senderName ?? 'user')),
        senderName: _replyingMessage!.isMe
            ? 'You'
            : (_replyingMessage!.senderName ?? 'User'),
        previewText: _replyingMessage!.text,
      );
    }

    final sendFuture = ref.read(chatProvider.notifier).sendMessage(
      threadId: _activeThreadId,
      text: text,
      replyTo: replyData,
    );

    _draftDebounce?.cancel();
    _textController.clear();
    unawaited(_chatNotifier.saveDraft(_activeThreadId, ''));
    setState(() => _replyingMessage = null);
    _scrollToBottom();
    unawaited(sendFuture.catchError((Object error, StackTrace _) {
      debugPrint('[ChatScreen] Message send failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text("Couldn't send message. Try again."),
        ));
      }
    }));
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted || !_scrollController.hasClients) return;
      final pos = _scrollController.positions.lastOrNull;
      if (pos != null) {
        pos.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendSilently() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _activeThreadId.isEmpty) return;
    await ref
        .read(chatProvider.notifier)
        .sendMessage(
          threadId: _activeThreadId,
          text: text,
          replyTo: _replyingMessage != null
              ? ReplyData(
                  originalMessageId: _replyingMessage!.id,
                  senderId: _replyingMessage!.isMe ? 'me' : 'other',
                  senderName: _replyingMessage!.senderName ?? 'Explorer',
                  previewText: _replyingMessage!.text,
                )
              : null,
          metadata: const ChatMessageMetadata(isSilent: true),
        );
    _textController.clear();
    if (mounted) {
      setState(() => _replyingMessage = null);
      _scrollToBottom();
    }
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
        title: Text(
          'Delete Chat?',
          style: TextStyle(color: colors.textPrimary),
        ),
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

  ChatMessageActions get _messageActions => ChatMessageActions(
    context: context,
    ref: ref,
    threadId: _activeThreadId,
    recipientName: widget.recipientName ?? '',
    isSelectionMode: _isSelectionMode,
    selectedMessageIds: _selectedMessageIds,
    onSelectionChanged: (isActive) {
      if (mounted) setState(() => _isSelectionMode = isActive);
    },
    onReply: (message) {
      if (mounted) setState(() => _replyingMessage = message);
    },
    onEdit: (message) {
      if (mounted) setState(() => _editingMessage = message);
    },
    textController: _textController,
    focusNode: _focusNode,
  );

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
            tooltip: 'Back',
            icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
            onPressed: () => context.pop(),
          ),
        ),
        body: Center(child: CircularProgressIndicator(color: colors.questBlue)),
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

    return PopScope(
      canPop: !_showEmojiPicker,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showEmojiPicker) {
          _dismissEmojiPicker();
        }
      },
      child: Scaffold(
      backgroundColor: colors.background,
      appBar: ChatScreenAppBar(
        thread: thread,
        threadId: _activeThreadId,
        isAi: isAi,
        embedded: widget.embedded,
        isSearching: _isSearching,
        searchController: _searchController,
        searchQuery: _searchQuery,
        onSearchChanged: (value) {
          setState(() => _searchQuery = value.trim());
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
        onSearchPressed: () => setState(() => _isSearching = true),
        onClearHistoryPressed: () =>
            _confirmClearHistory(context, _activeThreadId),
        onDeleteChatPressed: () => _confirmDeleteChat(context, _activeThreadId),
      ),
      body: ChatScreenBody(
        thread: thread,
        threadId: _activeThreadId,
        recipientName: widget.recipientName ?? '',
        searchQuery: _searchQuery,
        isDark: isDark,
        isSelectionMode: _isSelectionMode,
        isScrolledUp: _isScrolledUp,
        isUploadingMedia: _isUploadingMedia,
        showEmojiPicker: _showEmojiPicker,
        showAiSuggestions: _showAiSuggestions,
        unreadCount: _unreadWhileScrolledUp,
        activePinnedIndex: _activePinnedIndex,
        highlightedMessageId: _highlightedMessageId,
        itemKeys: _itemKeys,
        scrollController: _scrollController,
        textController: _textController,
        focusNode: _focusNode,
        replyingMessage: _replyingMessage,
        editingMessage: _editingMessage,
        messageActions: _messageActions,
        onScrollToBottom: _scrollToBottom,
        onClearUnread: () => setState(() => _unreadWhileScrolledUp = 0),
        onJumpToMessage: _jumpToMessage,
        onCyclePinned: (total) {
          if (total <= 1) return;
          setState(() => _activePinnedIndex = (_activePinnedIndex + 1) % total);
        },
        onToggleAiSuggestions: () {
          HapticFeedback.selectionClick();
          setState(() => _showAiSuggestions = !_showAiSuggestions);
        },
        onCancelReply: () => setState(() => _replyingMessage = null),
        onCancelEdit: () {
          setState(() {
            _editingMessage = null;
            _textController.clear();
          });
        },
        onSend: _sendMessage,
        onSendSilently: _sendSilently,
        onScheduleCurrentMessage: _scheduleCurrentMessage,
        onToggleEmojiPicker: _toggleEmojiPicker,
        onDismissEmojiPicker: _dismissEmojiPicker,
        onReply: (message) {
          setState(() => _replyingMessage = message);
          _focusNode.requestFocus();
        },
        onMessageCountChanged: (count) {
          if (_lastKnownMessageCount > 0 &&
              count > _lastKnownMessageCount &&
              _isScrolledUp) {
            final delta = count - _lastKnownMessageCount;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() => _unreadWhileScrolledUp += delta);
              }
            });
          }
          _lastKnownMessageCount = count;
        },
        onUploadingChanged: (isUploading) {
          if (mounted) setState(() => _isUploadingMedia = isUploading);
        },
      ),
      ),
    );
  }

  void _onComposerFocusChanged() {
    if (_focusNode.hasFocus && _showEmojiPicker && mounted) {
      setState(() => _showEmojiPicker = false);
    }
  }

  void _dismissEmojiPicker() {
    if (!_showEmojiPicker || !mounted) return;
    setState(() => _showEmojiPicker = false);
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

    await ref
        .read(chatProvider.notifier)
        .scheduleMessage(
          threadId: _activeThreadId,
          text: text,
          scheduledAt: scheduledAt,
        );
    _draftDebounce?.cancel();
    _textController.clear();
    unawaited(_chatNotifier.saveDraft(_activeThreadId, ''));
    if (mounted) {
      setState(() => _replyingMessage = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Message scheduled')));
    }
  }
}
