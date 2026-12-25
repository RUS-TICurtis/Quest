import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/message_status_notifier.dart';

class DateSeparatorChip extends StatelessWidget {
  final String text;

  const DateSeparatorChip({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: context.colors.card.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: context.colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class BubbleContainer extends StatelessWidget {
  final bool isMe;
  final MessageGroupPosition position;
  final Widget child;
  final List<BubbleReaction> reactions;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onReactionLongPress;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onTap;

  const BubbleContainer({
    super.key,
    required this.isMe,
    required this.position,
    required this.child,
    this.reactions = const [],
    this.onReactionTap,
    this.onReactionLongPress,
    this.onLongPress,
    this.onDoubleTap,
    this.onTap,
  });

  BorderRadius _getBorderRadius() {
    const double radiusLarge = 18.0;
    const double radiusMid = 6.0;
    const double radiusTail = 3.0;

    if (isMe) {
      switch (position) {
        case MessageGroupPosition.alone:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusTail),
          );
        case MessageGroupPosition.first:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusMid),
          );
        case MessageGroupPosition.middle:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusMid),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusMid),
          );
        case MessageGroupPosition.last:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusMid),
            bottomLeft: Radius.circular(radiusLarge),
            bottomRight: Radius.circular(radiusTail),
          );
      }
    } else {
      switch (position) {
        case MessageGroupPosition.alone:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusTail),
            bottomRight: Radius.circular(radiusLarge),
          );
        case MessageGroupPosition.first:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusLarge),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusMid),
            bottomRight: Radius.circular(radiusLarge),
          );
        case MessageGroupPosition.middle:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusMid),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusMid),
            bottomRight: Radius.circular(radiusLarge),
          );
        case MessageGroupPosition.last:
          return const BorderRadius.only(
            topLeft: Radius.circular(radiusMid),
            topRight: Radius.circular(radiusLarge),
            bottomLeft: Radius.circular(radiusTail),
            bottomRight: Radius.circular(radiusLarge),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = isMe
        ? context.colors.questBlue.withValues(alpha: 0.9)
        : context.colors.card;
    final maxBubbleWidth =
        math.min(MediaQuery.of(context).size.width * 0.74, 480.0);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          top: position == MessageGroupPosition.first || position == MessageGroupPosition.alone ? 6 : 2,
          bottom: position == MessageGroupPosition.last || position == MessageGroupPosition.alone ? 6 : 2,
          left: isMe ? 48 : 10,
          right: isMe ? 10 : 48,
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: onTap,
              onDoubleTap: onDoubleTap,
              onLongPress: onLongPress,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                child: IntrinsicWidth(
                  child: Container(
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: _getBorderRadius(),
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
            if (reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: reactions.map((r) {
                    return TweenAnimationBuilder<double>(
                      key: ValueKey('${r.emoji}_${r.count}'),
                      tween: Tween(begin: 0.78, end: 1.0),
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) => Transform.scale(
                        scale: scale,
                        child: child,
                      ),
                      child: GestureDetector(
                        onTap: () => onReactionTap?.call(r.emoji),
                        onLongPress: onReactionLongPress,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: context.colors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: context.colors.questBlue.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            '${r.emoji} ${r.count}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class BubbleMetaRow extends StatelessWidget {
  final String time;
  final bool isMe;
  final MessageStatus? status;
  final String? messageId;
  final Color? textColor;

  const BubbleMetaRow({
    super.key,
    required this.time,
    required this.isMe,
    this.status,
    this.messageId,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedTextColor = textColor ??
        (isMe
            ? Colors.white.withValues(alpha: 0.7)
            : context.colors.textMuted);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          time,
          style: TextStyle(
            fontSize: 10,
            color: resolvedTextColor,
          ),
        ),
        if (isMe && (status != null || messageId != null)) ...[
          const SizedBox(width: 3.5),
          MessageStatusTick(
            messageId: messageId,
            fallbackStatus: status,
            size: 13,
          ),
        ],
      ],
    );
  }
}
