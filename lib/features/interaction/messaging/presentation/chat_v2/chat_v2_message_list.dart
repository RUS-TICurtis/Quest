import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_message_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/chat_v2/chat_v2_swipe_wrapper.dart';

/// Reverse-scrolling message list with 2-minute burst grouping, floating date
/// pill (fades out 1.2s after scroll stops), scroll-to-bottom pill (>250dp),
/// and animated 3-dot incoming typing bubble.
class ChatV2MessageList extends StatefulWidget {
  final ChatThread thread;
  final ScrollController scrollController;
  final bool isPeerTyping;
  final Set<String> selectedIds;
  final Set<String> starredIds;
  final String? highlightedMessageId;
  final bool isScrolledUp;
  final int unseenWhileScrolledUp;
  final ValueChanged<bool> onScrollStateChanged;
  final VoidCallback onJumpToBottom;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onTapMessage;
  final ValueChanged<ChatMessage> onDoubleTapMessage;
  final ValueChanged<ChatMessage> onLongPressMessage;
  final ValueChanged<String> onTapQuotedMessage;
  final void Function(ChatMessage message, String emoji) onTapReaction;
  final ValueChanged<ChatMessage> onTapFailedMessage;
  final Map<String, GlobalKey> itemKeys;

  const ChatV2MessageList({
    super.key,
    required this.thread,
    required this.scrollController,
    required this.isPeerTyping,
    required this.selectedIds,
    required this.starredIds,
    required this.highlightedMessageId,
    required this.isScrolledUp,
    required this.unseenWhileScrolledUp,
    required this.onScrollStateChanged,
    required this.onJumpToBottom,
    required this.onReply,
    required this.onTapMessage,
    required this.onDoubleTapMessage,
    required this.onLongPressMessage,
    required this.onTapQuotedMessage,
    required this.onTapReaction,
    required this.onTapFailedMessage,
    required this.itemKeys,
  });

  @override
  State<ChatV2MessageList> createState() => _ChatV2MessageListState();
}

class _ChatV2MessageListState extends State<ChatV2MessageList> {
  bool _showDatePill = false;
  String _floatingDateLabel = 'Today';
  Timer? _dateHideTimer;

  @override
  void dispose() {
    _dateHideTimer?.cancel();
    super.dispose();
  }

  String _formatDateLabel(DateTime? dt) {
    if (dt == null) return 'Today';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  bool _sameSenderWithin2Min(ChatMessage a, ChatMessage b) {
    if (a.isMe != b.isMe) return false;
    if (!a.isMe && a.senderName != b.senderName) return false;
    final ta = a.sentAt;
    final tb = b.sentAt;
    if (ta == null || tb == null) return true;
    return ta.difference(tb).abs().inSeconds <= 120;
  }

  bool _onScrollNotification(ScrollNotification notification) {
    final pixels = notification.metrics.pixels;
    widget.onScrollStateChanged(pixels > 250.0);

    if (notification is ScrollUpdateNotification &&
        widget.thread.messages.isNotEmpty) {
      final latest = widget.thread.messages.last.sentAt;
      if (!_showDatePill) {
        setState(() {
          _showDatePill = true;
          _floatingDateLabel = _formatDateLabel(latest);
        });
      }
      _dateHideTimer?.cancel();
      _dateHideTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showDatePill = false);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final chronological = widget.thread.messages;
    // Reverse order for reverse: true ListView (index 0 = newest)
    final reversed = chronological.reversed.toList(growable: false);
    final extraTypingSlot = widget.isPeerTyping ? 1 : 0;

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: ListView.builder(
            controller: widget.scrollController,
            reverse: true,
            padding: const EdgeInsets.only(top: 16, bottom: 12),
            itemCount: reversed.length + extraTypingSlot,
            itemBuilder: (context, index) {
              if (widget.isPeerTyping && index == 0) {
                return const _TypingIndicatorBubble();
              }
              final msgIdx = index - extraTypingSlot;
              final msg = reversed[msgIdx];
              // In reversed list: msgIdx + 1 is older (above), msgIdx - 1 is newer (below)
              final older =
                  msgIdx + 1 < reversed.length ? reversed[msgIdx + 1] : null;
              final newer = msgIdx - 1 >= 0 ? reversed[msgIdx - 1] : null;

              final isFirstInBurst =
                  older == null || !_sameSenderWithin2Min(msg, older);
              final isLastInBurst =
                  newer == null || !_sameSenderWithin2Min(msg, newer);

              final key = widget.itemKeys.putIfAbsent(
                msg.id,
                () => GlobalKey(),
              );

              return KeyedSubtree(
                key: key,
                child: ChatV2SwipeWrapper(
                  enabled: !widget.thread.isChannel,
                  onReplyTriggered: () => widget.onReply(msg),
                  child: ChatV2MessageBubble(
                    message: msg,
                    thread: widget.thread,
                    isFirstInBurst: isFirstInBurst,
                    isLastInBurst: isLastInBurst,
                    isSelected: widget.selectedIds.contains(msg.id),
                    isHighlighted: widget.highlightedMessageId == msg.id,
                    isStarred: widget.starredIds.contains(msg.id),
                    onTap: () => widget.onTapMessage(msg),
                    onDoubleTap: () => widget.onDoubleTapMessage(msg),
                    onLongPress: () => widget.onLongPressMessage(msg),
                    onTapQuotedMessage: widget.onTapQuotedMessage,
                    onTapReaction: (emoji) => widget.onTapReaction(msg, emoji),
                    onTapFailedBadge: () => widget.onTapFailedMessage(msg),
                  ),
                ),
              );
            },
          ),
        ),
        // Floating translucent date pill
        Positioned(
          top: 10,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: _showDatePill ? 1.0 : 0.0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.border.withValues(alpha: 0.45),
                      width: 0.5,
                    ),
                  ),
                  child: Text(
                    _floatingDateLabel,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Floating scroll-to-bottom pill (> 250dp)
        Positioned(
          right: 14,
          bottom: 14,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.85, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: widget.isScrolledUp
                ? GestureDetector(
                    key: const ValueKey('scroll_bottom_pill'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.onJumpToBottom();
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: colors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.border.withValues(alpha: 0.6),
                              width: 0.75,
                            ),
                          ),
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 20,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (widget.unseenWhileScrolledUp > 0)
                          Positioned(
                            top: -6,
                            right: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.questBlue,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${widget.unseenWhileScrolledUp}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

class _TypingIndicatorBubble extends StatefulWidget {
  const _TypingIndicatorBubble();

  @override
  State<_TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<_TypingIndicatorBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colors.border.withValues(alpha: 0.4),
            width: 0.5,
          ),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final phase = (_controller.value + (i * 0.2)) % 1.0;
                final bounce = (phase < 0.5 ? phase : 1.0 - phase) * 2.0;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: Transform.translate(
                    offset: Offset(0, -3.5 * bounce),
                    child: Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        color: colors.textMuted
                            .withValues(alpha: 0.55 + (0.45 * bounce)),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}
