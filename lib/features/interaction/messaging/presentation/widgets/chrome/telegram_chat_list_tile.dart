import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/wave_typing_indicator.dart';
import 'package:quest/core/widgets/story_ring_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

/// Dense 74dp Telegram-style chat list row with:
/// - 54dp avatar + optional 2dp Story Ring (tap avatar -> Story) + green online dot
/// - Priority subtitle: Live blue animated `typing…` -> crimson `Draft:` ->
///   inline 18×18 media micro-thumbnail + italicized media label -> last message
/// - Outbound receipt ticks (`🕒`, `✓`, `✓✓`), unmuted-blue vs. muted-grey
///   unread capsule, and pin icon
/// - Non-destructive swipe right (Pin/Read) & swipe left (Mute/Archive) actions
class TelegramChatListTile extends StatelessWidget {
  final ChatThread thread;
  final String? avatarUrlOverride;
  final bool isSelected;
  final bool isMultiSelected;
  final bool isTyping;
  final bool hasUnviewedStory;
  final VoidCallback onTap;
  final VoidCallback? onAvatarStoryTap;
  final VoidCallback? onAvatarLongPress;
  final VoidCallback onLongPress;
  final VoidCallback? onSwipeRightTogglePin;
  final VoidCallback? onSwipeLeftToggleMute;

  const TelegramChatListTile({
    super.key,
    required this.thread,
    this.avatarUrlOverride,
    this.isSelected = false,
    this.isMultiSelected = false,
    this.isTyping = false,
    this.hasUnviewedStory = false,
    required this.onTap,
    this.onAvatarStoryTap,
    this.onAvatarLongPress,
    required this.onLongPress,
    this.onSwipeRightTogglePin,
    this.onSwipeLeftToggleMute,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lastMsg = thread.messages.isNotEmpty ? thread.messages.last : null;

    final tile = InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      onLongPress: () {
        HapticFeedback.mediumImpact();
        onLongPress();
      },
      child: Container(
        height: 74,
        color: (isSelected || isMultiSelected)
            ? colors.questBlue.withValues(alpha: 0.14)
            : (thread.isPinned
                ? colors.surface.withValues(alpha: 0.45)
                : Colors.transparent),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            // 1. Left Zone: 54dp Avatar + Story Ring + Online Dot
            _buildAvatarZone(colors),
            const SizedBox(width: 12),

            // 2. Center Zone: Title & Priority Subtitle
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTitleRow(colors),
                  const SizedBox(height: 4),
                  _buildSubtitleRow(colors, lastMsg),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // 3. Right Zone: Receipt + Timestamp / Unread Capsule / Pin
            _buildTrailingZone(colors, lastMsg),
          ],
        ),
      ),
    );

    if (onSwipeLeftToggleMute == null && onSwipeRightTogglePin == null) {
      return tile;
    }

    return Dismissible(
      key: ValueKey('swipe_${thread.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        HapticFeedback.selectionClick();
        if (direction == DismissDirection.startToEnd) {
          onSwipeRightTogglePin?.call();
        } else if (direction == DismissDirection.endToStart) {
          onSwipeLeftToggleMute?.call();
        }
        return false; // Non-destructive quick toggle
      },
      background: Container(
        color: colors.questBlue.withValues(alpha: 0.18),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: Icon(
          thread.isPinned ? LucideIcons.pinOff : LucideIcons.pin,
          color: colors.questBlue,
          size: 20,
        ),
      ),
      secondaryBackground: Container(
        color: colors.textMuted.withValues(alpha: 0.2),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(
          thread.isMuted ? LucideIcons.bell : LucideIcons.bellOff,
          color: colors.textSecondary,
          size: 20,
        ),
      ),
      child: tile,
    );
  }

  Widget _buildAvatarZone(AppColorsExtension colors) {
    final resolvedAvatarUrl =
        (avatarUrlOverride != null && avatarUrlOverride!.isNotEmpty)
            ? avatarUrlOverride
            : thread.avatarUrl;
    final ringAvatar = StoryRingAvatar(
      name: thread.name,
      avatarUrl: resolvedAvatarUrl,
      radius: hasUnviewedStory ? 22 : 25,
      mode: StoryRingMode.continuous,
      seenStates: hasUnviewedStory ? const [false] : const [],
      strokeWidth: 2.4,
      gapWidth: 2.2,
      hideRingWhenAllSeen: true,
    );

    return GestureDetector(
      onTap: hasUnviewedStory && onAvatarStoryTap != null
          ? () {
              HapticFeedback.lightImpact();
              onAvatarStoryTap!();
            }
          : null,
      onLongPress: onAvatarLongPress,
      child: SizedBox(
        width: 54,
        height: 54,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            ringAvatar,
            if (!isMultiSelected &&
                (thread.isOnline || thread.isAway) &&
                !thread.isGroup &&
                !thread.isChannel)
              Positioned(
                right: 1,
                bottom: 1,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: thread.isOnline
                        ? const Color(0xFF34C759)
                        : const Color(0xFFF5A623),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.background, width: 2),
                  ),
                ),
              ),
            Positioned(
              right: 0,
              bottom: 0,
              child: AnimatedScale(
                scale: isMultiSelected ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutBack,
                child: AnimatedOpacity(
                  opacity: isMultiSelected ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: colors.questBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.background, width: 2),
                    ),
                    child: const Icon(
                      LucideIcons.check,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleRow(AppColorsExtension colors) {
    return Row(
      children: [
        Flexible(
          child: Text(
            thread.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (thread.isMuted) ...[
          const SizedBox(width: 5),
          Icon(LucideIcons.volumeX, size: 13, color: colors.textMuted),
        ],
      ],
    );
  }

  Widget _buildSubtitleRow(AppColorsExtension colors, ChatMessage? lastMsg) {
    // Priority 1: Live typing activity
    if (isTyping) {
      return WaveTypingIndicator(
        label: thread.isAiGuide ? 'thinking' : 'typing',
        dotColor: colors.questBlue,
        dotSize: 3.5,
        style: TextStyle(
          color: colors.questBlue,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    // Priority 2: Unsent Draft
    final draft = thread.draftText?.trim() ?? '';
    if (draft.isNotEmpty) {
      return RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: TextStyle(fontSize: 13.5, color: colors.textSecondary),
          children: [
            const TextSpan(
              text: 'Draft: ',
              style: TextStyle(
                color: Color(0xFFE53935),
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(text: draft),
          ],
        ),
      );
    }

    // Priority 3: Inline micro-thumbnail for media messages
    final hasThumb = lastMsg != null &&
        (lastMsg.type == MessageType.image ||
            lastMsg.type == MessageType.gif) &&
        lastMsg.mediaUrl != null &&
        lastMsg.mediaUrl!.startsWith('http');

    final mediaLabel = _mediaLabelFor(lastMsg);
    final previewText = mediaLabel ?? thread.lastMessage;

    return Row(
      children: [
        if (hasThumb) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CachedNetworkImage(
              memCacheWidth: 160,
              imageUrl: lastMsg.mediaUrl!,
              width: 18,
              height: 18,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            previewText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 13.5,
              fontStyle:
                  mediaLabel != null ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
      ],
    );
  }

  String? _mediaLabelFor(ChatMessage? msg) {
    if (msg == null) return null;
    switch (msg.type) {
      case MessageType.image:
        return msg.metadata.isViewOnce
            ? 'View Once photo'
            : (msg.metadata.isSpoiler ? 'Spoiler photo' : 'Photo');
      case MessageType.video:
        return msg.metadata.isViewOnce ? 'View Once video' : 'Video';
      case MessageType.roundVideo:
        return 'Video message';
      case MessageType.voice:
      case MessageType.voiceNote:
        return 'Voice message';
      case MessageType.gif:
        return 'GIF';
      case MessageType.sticker:
        return 'Sticker';
      case MessageType.file:
        return msg.fileName ?? 'Document';
      case MessageType.location:
        return 'Location';
      case MessageType.profileCard:
        return 'Shared profile';
      case MessageType.poll:
        return 'Poll: ${msg.text}';
      case MessageType.text:
      case MessageType.linkPreview:
      case MessageType.system:
        return null;
    }
  }

  Widget _buildTrailingZone(AppColorsExtension colors, ChatMessage? lastMsg) {
    final showReceipt = lastMsg != null && lastMsg.isMe;
    final hasUnread = thread.unreadCount > 0;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showReceipt) ...[
              _buildReceiptIcon(colors, lastMsg.status),
              const SizedBox(width: 3),
            ],
            Text(
              thread.time,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (hasUnread)
          Container(
            constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: thread.isMuted
                  ? colors.textMuted.withValues(alpha: 0.45)
                  : colors.questBlue,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              thread.unreadCount > 0
                  ? (thread.unreadCount > 999 ? '999+' : '${thread.unreadCount}')
                  : '•',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          )
        else if (thread.isPinned)
          Icon(LucideIcons.pin, size: 15, color: colors.textMuted)
        else
          const SizedBox(height: 22),
      ],
    );
  }

  Widget _buildReceiptIcon(AppColorsExtension colors, MessageStatus? status) {
    switch (status) {
      case MessageStatus.pending:
        return Icon(LucideIcons.clock, size: 13, color: colors.textMuted);
      case MessageStatus.error:
        return Icon(LucideIcons.circleAlert, size: 13, color: colors.crimson);
      case MessageStatus.read:
        return Icon(LucideIcons.checkCheck, size: 14, color: colors.questBlue);
      case MessageStatus.delivered:
        return Icon(LucideIcons.checkCheck, size: 14, color: colors.textMuted);
      case MessageStatus.sent:
      default:
        return Icon(LucideIcons.check, size: 14, color: colors.textMuted);
    }
  }
}

class _TypingMicroDots extends StatefulWidget {
  final Color color;

  const _TypingMicroDots({required this.color});

  @override
  State<_TypingMicroDots> createState() => _TypingMicroDotsState();
}

class _TypingMicroDotsState extends State<_TypingMicroDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = ((_ctrl.value * 3) - i).clamp(0.0, 1.0);
            final scale = 0.65 + (0.45 * (1.0 - (t - 0.5).abs() * 2).clamp(0.0, 1.0));
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: widget.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
