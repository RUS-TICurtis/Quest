import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

/// Wide left-aligned broadcast post bubble (88% max width) for Channels.
/// Shows channel avatar + name header, body, anonymous reaction counters,
/// timestamp, and an optional Forward action button.
class ChannelPostBubble extends StatelessWidget {
  final String channelName;
  final String? channelAvatarUrl;
  final String text;
  final String time;
  final List<BubbleReaction> reactions;
  final String? currentUserId;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback? onForward;
  final Widget? mediaContent;

  const ChannelPostBubble({
    super.key,
    required this.channelName,
    this.channelAvatarUrl,
    required this.text,
    required this.time,
    this.reactions = const [],
    this.currentUserId,
    required this.onToggleReaction,
    this.onForward,
    this.mediaContent,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.88;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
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
            // Channel Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppAvatar(
                    name: channelName,
                    avatarUrl: channelAvatarUrl,
                    radius: 12,
                    fontSize: 10,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      channelName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.questBlue,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ?mediaContent,
            if (text.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                child: Text(
                  text,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 15,
                    height: 1.38,
                  ),
                ),
              ),
            // Anonymous reaction pills + timestamp + forward
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 8, 8),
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
                                fontSize: 12,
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
                    time,
                    style: TextStyle(color: colors.textMuted, fontSize: 11),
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
