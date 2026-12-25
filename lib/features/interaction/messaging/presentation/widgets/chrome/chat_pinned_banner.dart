import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Telegram-style pinned message banner docked directly beneath [ChatV2AppBar].
class ChatV2PinnedBanner extends StatelessWidget {
  final List<ChatMessage> pinnedMessages;
  final int activeIndex;
  final ValueChanged<ChatMessage> onTapJump;
  final VoidCallback onCycle;
  final ValueChanged<ChatMessage>? onUnpin;

  const ChatV2PinnedBanner({
    super.key,
    required this.pinnedMessages,
    required this.activeIndex,
    required this.onTapJump,
    required this.onCycle,
    this.onUnpin,
  });

  @override
  Widget build(BuildContext context) {
    if (pinnedMessages.isEmpty) return const SizedBox.shrink();

    final colors = context.colors;
    final safeIndex = activeIndex % pinnedMessages.length;
    final current = pinnedMessages[safeIndex];
    final preview = current.text.trim().isNotEmpty
        ? current.text.trim()
        : (current.type == MessageType.image
            ? 'Photo'
            : current.type == MessageType.video
                ? 'Video'
                : current.type == MessageType.voiceNote
                    ? 'Voice note'
                    : 'Pinned message');

    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTapJump(current);
          if (pinnedMessages.length > 1) onCycle();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: colors.border.withValues(alpha: 0.45),
                width: 0.5,
              ),
            ),
          ),
          child: Row(
            children: [
              // Vertical segmented accent bar
              Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  pinnedMessages.length.clamp(1, 4),
                  (idx) => Container(
                    width: 2.5,
                    height: pinnedMessages.length == 1 ? 28 : 8,
                    margin: const EdgeInsets.symmetric(vertical: 1),
                    decoration: BoxDecoration(
                      color: idx == (safeIndex % 4)
                          ? colors.questBlue
                          : colors.questBlue.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pinnedMessages.length > 1
                          ? 'Pinned Message #${safeIndex + 1}'
                          : 'Pinned Message',
                      style: TextStyle(
                        color: colors.questBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (pinnedMessages.length > 1)
                IconButton(
                  icon: Icon(
                    LucideIcons.layers,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onCycle();
                  },
                  tooltip: 'Next pinned',
                )
              else if (onUnpin != null)
                IconButton(
                  icon: Icon(
                    LucideIcons.x,
                    size: 18,
                    color: colors.textMuted,
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onUnpin?.call(current);
                  },
                  tooltip: 'Unpin',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
