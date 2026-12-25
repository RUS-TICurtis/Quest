import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

/// Telegram-style wide left-aligned broadcast post bubble for Channels.
/// Shows channel avatar pinned left, message body, and optional Forward action.
/// Width is constrained to preserve reading comfort; header aligns with
/// the message text baseline like Telegram's channel posts.
class ChannelPostBubble extends StatelessWidget {
  final String channelName;
  final String? channelAvatarUrl;
  final String text;
  final String time;
  final String? authorSignature;
  final List<BubbleReaction> reactions;
  final String? currentUserId;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback? onForward;

  const ChannelPostBubble({
    super.key,
    required this.channelName,
    this.channelAvatarUrl,
    required this.text,
    required this.time,
    this.authorSignature,
    this.reactions = const [],
    this.currentUserId,
    required this.onToggleReaction,
    this.onForward,
  });

  static const double _channelNameMaxWidth = 100.0;
  static const double _bubbleMaxWidthFraction = 0.75;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = screenWidth * _bubbleMaxWidthFraction;
    final constrainedNameWidth = math.min(_channelNameMaxWidth, maxBubbleWidth * 0.25);

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colors.border.withValues(alpha: 0.45),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Channel Header: avatar + name on one line, aligned with message text
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 8, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Avatar pinned to the left, vertical center with text
                  AppAvatar(
                    name: channelName,
                    avatarUrl: channelAvatarUrl,
                    radius: 10,
                    fontSize: 9,
                  ),
                  const SizedBox(width: 6),
                  // Flexible name bounded cleanly (no OverflowBox inside SliverList)
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constrainedNameWidth,
                      ),
                      child: Text(
                        channelName,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          color: colors.questBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Message body indented below the header
            if (text.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8, top: 2, bottom: 6),
                child: Text(
                  text,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              ),
            // Anonymous reaction pills + timestamp + forward
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: reactions.map((r) {
                        final isMine = currentUserId != null &&
                            r.userIds.contains(currentUserId);
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onToggleReaction(r.emoji);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? colors.questBlue.withValues(alpha: 0.18)
                                  : colors.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isMine
                                    ? colors.questBlue
                                    : colors.border.withValues(alpha: 0.5),
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              '${r.emoji} ${r.count}',
                              style: TextStyle(
                                color: isMine
                                    ? colors.questBlue
                                    : colors.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    (authorSignature != null && authorSignature!.isNotEmpty)
                        ? '$authorSignature · $time'
                        : time,
                    style: TextStyle(color: colors.textMuted, fontSize: 10),
                  ),
                  if (onForward != null) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onForward!();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          LucideIcons.forward,
                          size: 14,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}