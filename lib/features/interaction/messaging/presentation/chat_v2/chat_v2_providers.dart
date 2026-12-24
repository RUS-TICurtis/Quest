import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';

/// Debug-only runtime toggle for opening chats in the parallel v2 engine.
class ChatV2EnabledNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void set(bool value) => state = value;
}

final chatV2EnabledProvider = NotifierProvider<ChatV2EnabledNotifier, bool>(
  ChatV2EnabledNotifier.new,
);

/// Ephemeral UI & interaction state for a single [ChatV2Screen] session.
@immutable
class ChatV2UiState {
  final Set<String> selectedMessageIds;
  final ChatMessage? replyingTo;
  final ChatMessage? editingMessage;
  final String? highlightedMessageId;
  final int activePinnedIndex;
  final bool showEmojiPanel;
  final bool isVideoNoteMode;
  final bool isScrolledUp;
  final int unseenWhileScrolledUp;
  final Set<String> starredMessageIds;

  const ChatV2UiState({
    this.selectedMessageIds = const {},
    this.replyingTo,
    this.editingMessage,
    this.highlightedMessageId,
    this.activePinnedIndex = 0,
    this.showEmojiPanel = false,
    this.isVideoNoteMode = false,
    this.isScrolledUp = false,
    this.unseenWhileScrolledUp = 0,
    this.starredMessageIds = const {},
  });

  bool get isSelectionMode => selectedMessageIds.isNotEmpty;

  ChatV2UiState copyWith({
    Set<String>? selectedMessageIds,
    ChatMessage? replyingTo,
    bool clearReplyingTo = false,
    ChatMessage? editingMessage,
    bool clearEditingMessage = false,
    String? highlightedMessageId,
    bool clearHighlight = false,
    int? activePinnedIndex,
    bool? showEmojiPanel,
    bool? isVideoNoteMode,
    bool? isScrolledUp,
    int? unseenWhileScrolledUp,
    Set<String>? starredMessageIds,
  }) {
    return ChatV2UiState(
      selectedMessageIds: selectedMessageIds ?? this.selectedMessageIds,
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      editingMessage:
          clearEditingMessage ? null : (editingMessage ?? this.editingMessage),
      highlightedMessageId: clearHighlight
          ? null
          : (highlightedMessageId ?? this.highlightedMessageId),
      activePinnedIndex: activePinnedIndex ?? this.activePinnedIndex,
      showEmojiPanel: showEmojiPanel ?? this.showEmojiPanel,
      isVideoNoteMode: isVideoNoteMode ?? this.isVideoNoteMode,
      isScrolledUp: isScrolledUp ?? this.isScrolledUp,
      unseenWhileScrolledUp:
          unseenWhileScrolledUp ?? this.unseenWhileScrolledUp,
      starredMessageIds: starredMessageIds ?? this.starredMessageIds,
    );
  }
}

/// Manages v2 chat UI state, debounced typing broadcasts, and highlight jumps.
class ChatV2Controller extends Notifier<ChatV2UiState> {
  final String threadId;

  ChatV2Controller(this.threadId);

  Timer? _highlightTimer;
  Timer? _typingIdleTimer;
  DateTime? _lastTypingBroadcast;
  bool _isTypingBroadcastActive = false;

  @override
  ChatV2UiState build() {
    ref.onDispose(() {
      _highlightTimer?.cancel();
      _typingIdleTimer?.cancel();
      if (_isTypingBroadcastActive) {
        _isTypingBroadcastActive = false;
        unawaited(ref.read(chatRepositoryProvider).setTyping(threadId, false));
      }
    });
    return const ChatV2UiState();
  }

  void toggleSelection(String messageId) {
    final next = Set<String>.from(state.selectedMessageIds);
    if (!next.remove(messageId)) {
      next.add(messageId);
    }
    state = state.copyWith(selectedMessageIds: next);
  }

  void clearSelection() {
    if (state.selectedMessageIds.isEmpty) return;
    state = state.copyWith(selectedMessageIds: const {});
  }

  void setReplyingTo(ChatMessage? message) {
    state = state.copyWith(
      replyingTo: message,
      clearReplyingTo: message == null,
      clearEditingMessage: true,
    );
  }

  void setEditingMessage(ChatMessage? message) {
    state = state.copyWith(
      editingMessage: message,
      clearEditingMessage: message == null,
      clearReplyingTo: true,
    );
  }

  void toggleStar(String messageId) {
    final next = Set<String>.from(state.starredMessageIds);
    if (!next.remove(messageId)) {
      next.add(messageId);
    }
    state = state.copyWith(starredMessageIds: next);
  }

  void flashHighlight(String messageId) {
    _highlightTimer?.cancel();
    state = state.copyWith(highlightedMessageId: messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      state = state.copyWith(clearHighlight: true);
    });
  }

  void cyclePinned(int totalPinned) {
    if (totalPinned <= 1) return;
    state = state.copyWith(
      activePinnedIndex: (state.activePinnedIndex + 1) % totalPinned,
    );
  }

  void setShowEmojiPanel(bool value) {
    if (state.showEmojiPanel == value) return;
    state = state.copyWith(showEmojiPanel: value);
  }

  void toggleVideoNoteMode() {
    state = state.copyWith(isVideoNoteMode: !state.isVideoNoteMode);
  }

  void updateScrollState({required bool isScrolledUp}) {
    if (state.isScrolledUp == isScrolledUp &&
        (isScrolledUp || state.unseenWhileScrolledUp == 0)) {
      return;
    }
    state = state.copyWith(
      isScrolledUp: isScrolledUp,
      unseenWhileScrolledUp: isScrolledUp ? state.unseenWhileScrolledUp : 0,
    );
  }

  void incrementUnseenWhileScrolledUp(int delta) {
    if (!state.isScrolledUp || delta <= 0) return;
    state = state.copyWith(
      unseenWhileScrolledUp: state.unseenWhileScrolledUp + delta,
    );
  }

  /// Dispatches debounced typing events (throttled every 3.5s, auto-cancels after 5s).
  void onComposerTextChanged(String text) {
    if (text.trim().isEmpty) {
      stopTypingBroadcast();
      return;
    }
    final now = DateTime.now();
    if (!_isTypingBroadcastActive ||
        _lastTypingBroadcast == null ||
        now.difference(_lastTypingBroadcast!) >=
            const Duration(milliseconds: 3500)) {
      _isTypingBroadcastActive = true;
      _lastTypingBroadcast = now;
      unawaited(ref.read(chatRepositoryProvider).setTyping(threadId, true));
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 5), stopTypingBroadcast);
  }

  void stopTypingBroadcast() {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    if (_isTypingBroadcastActive) {
      _isTypingBroadcastActive = false;
      unawaited(ref.read(chatRepositoryProvider).setTyping(threadId, false));
    }
  }
}

final chatV2ControllerProvider =
    NotifierProvider.family<ChatV2Controller, ChatV2UiState, String>(
  ChatV2Controller.new,
);
