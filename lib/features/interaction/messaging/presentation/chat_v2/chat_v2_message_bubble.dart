import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/channel_post_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/formatted_message_text.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/link_preview_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/voice_note_bubble.dart';

/// Hybrid WhatsApp + Telegram message bubble supporting 2-minute burst grouping,
/// group avatars/names, channel broadcast posts, inline receipts, and reactions.
class ChatV2MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final ChatThread thread;
  final bool isFirstInBurst;
  final bool isLastInBurst;
  final bool isSelected;
  final bool isHighlighted;
  final bool isStarred;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final VoidCallback onLongPress;
  final ValueChanged<String>? onTapQuotedMessage;
  final ValueChanged<String> onTapReaction;
  final VoidCallback? onTapFailedBadge;

  const ChatV2MessageBubble({
    super.key,
    required this.message,
    required this.thread,
    required this.isFirstInBurst,
    required this.isLastInBurst,
    required this.isSelected,
    required this.isHighlighted,
    required this.isStarred,
    required this.onTap,
    required this.onDoubleTap,
    required this.onLongPress,
    this.onTapQuotedMessage,
    required this.onTapReaction,
    this.onTapFailedBadge,
  });

  static final RegExp _urlRegex = RegExp(r'https?://[^\s]+');

  Color _senderColor(String name, AppColorsExtension colors) {
    final palette = [
      colors.questBlue,
      colors.auroraPurple,
      colors.emerald,
      colors.amber,
      colors.skyBlue,
      colors.crimson,
    ];
    return palette[name.hashCode.abs() % palette.length];
  }

  BorderRadius _bubbleRadius() {
    const outer = Radius.circular(16);
    const grouped = Radius.circular(4);
    if (message.isMe) {
      return BorderRadius.only(
        topLeft: outer,
        bottomLeft: outer,
        topRight: isFirstInBurst ? outer : grouped,
        bottomRight: isLastInBurst ? const Radius.circular(4) : grouped,
      );
    }
    return BorderRadius.only(
      topRight: outer,
      bottomRight: outer,
      topLeft: isFirstInBurst ? outer : grouped,
      bottomLeft: isLastInBurst ? const Radius.circular(4) : grouped,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (thread.isChannel) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        color: isHighlighted
            ? colors.questBlue.withValues(alpha: 0.14)
            : isSelected
                ? colors.questBlue.withValues(alpha: 0.12)
                : Colors.transparent,
        child: GestureDetector(
          onTap: onTap,
          onDoubleTap: onDoubleTap,
          onLongPress: onLongPress,
          child: ChannelPostBubble(
            channelName: thread.title,
            channelAvatarUrl: thread.avatarUrl,
            text: message.text,
            time: message.time,
            reactions: message.reactions,
            onToggleReaction: onTapReaction,
          ),
        ),
      );
    }

    final isMe = message.isMe;
    final showGroupAvatar = thread.isGroup && !isMe;
    final showSenderName =
        thread.isGroup && !isMe && isFirstInBurst && message.senderName != null;
    final bubbleColor = isMe
        ? colors.questBlue.withValues(alpha: 0.92)
        : colors.surface;
    final fgColor = isMe ? Colors.white : colors.textPrimary;
    final metaColor =
        isMe ? Colors.white.withValues(alpha: 0.78) : colors.textMuted;

    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final detectedUrl = _urlRegex.firstMatch(message.text)?.group(0);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      color: isHighlighted
          ? colors.questBlue.withValues(alpha: 0.16)
          : isSelected
              ? colors.questBlue.withValues(alpha: 0.12)
              : Colors.transparent,
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: isFirstInBurst ? 6 : 2,
        bottom: isLastInBurst ? 4 : 1,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onDoubleTap: () {
          HapticFeedback.lightImpact();
          onDoubleTap();
        },
        onLongPress: onLongPress,
        child: Row(
          mainAxisAlignment:
              isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showGroupAvatar) ...[
              SizedBox(
                width: 32,
                child: isLastInBurst
                    ? AppAvatar(
                        name: message.senderName ?? 'M',
                        radius: 15,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
            ],
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: _bubbleRadius(),
                      border: isMe
                          ? null
                          : Border.all(
                              color: colors.border.withValues(alpha: 0.4),
                              width: 0.5,
                            ),
                    ),
                    padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showSenderName)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              message.senderName!,
                              style: TextStyle(
                                color: _senderColor(
                                  message.senderName!,
                                  colors,
                                ),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (message.replyTo != null)
                          _QuotedReplyBox(
                            reply: message.replyTo!,
                            isMe: isMe,
                            onTap: () => onTapQuotedMessage
                                ?.call(message.replyTo!.originalMessageId),
                          ),
                        _buildBodyContent(context, colors, fgColor),
                        if (detectedUrl != null &&
                            message.type == MessageType.text)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: LinkPreviewBubble(
                              title: message.linkTitle ?? detectedUrl,
                              url: detectedUrl,
                              description: message.linkSubtitle,
                              isMe: isMe,
                            ),
                          ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (message.isPinned) ...[
                              Icon(LucideIcons.pin, size: 11, color: metaColor),
                              const SizedBox(width: 3),
                            ],
                            if (isStarred) ...[
                              Icon(LucideIcons.star,
                                  size: 11, color: colors.gold),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              message.time,
                              style: TextStyle(
                                color: metaColor,
                                fontSize: 11,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            if (isMe) ...[
                              const SizedBox(width: 4),
                              _StatusReceiptIcon(
                                status: message.status,
                                onTapFailed: onTapFailedBadge,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (message.reactions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: message.reactions.map((r) {
                          final reactedByMe = r.userIds.contains('me');
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onTapReaction(r.emoji);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: reactedByMe
                                    ? colors.questBlue.withValues(alpha: 0.18)
                                    : colors.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: reactedByMe
                                      ? colors.questBlue
                                      : colors.border.withValues(alpha: 0.5),
                                  width: 0.75,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(r.emoji,
                                      style: const TextStyle(fontSize: 13)),
                                  if (r.count > 1) ...[
                                    const SizedBox(width: 3),
                                    Text(
                                      '${r.count}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: reactedByMe
                                            ? colors.questBlue
                                            : colors.textSecondary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBodyContent(
    BuildContext context,
    AppColorsExtension colors,
    Color fgColor,
  ) {
    switch (message.type) {
      case MessageType.voiceNote:
        return Consumer(
          builder: (context, ref, _) {
            final me = message.isMe
                ? ref.watch(
                    userProvider.select(
                      (u) => (
                        name: u.value?.name,
                        avatarUrl: u.value?.avatarUrl,
                      ),
                    ),
                  )
                : null;
            final resolvedName = message.isMe
                ? ((me?.name?.trim().isNotEmpty ?? false)
                    ? me!.name!.trim()
                    : 'User')
                : (message.senderName ?? thread.title);
            final resolvedAvatar = message.isMe
                ? ((me?.avatarUrl?.trim().isNotEmpty ?? false)
                    ? me!.avatarUrl!.trim()
                    : null)
                : (!thread.isGroup ? thread.avatarUrl : null);
            return VoiceNoteBubble(
              messageId: message.id,
              mediaUrl: message.mediaUrl,
              durationSeconds: message.voiceDurationSeconds,
              fileSizeBytes: message.fileSize,
              waveform: message.waveform,
              isMe: message.isMe,
              isPlayed: message.metadata.isVoicePlayed,
              senderName: resolvedName,
              senderAvatarUrl: resolvedAvatar,
              time: message.time,
              status: message.status ??
                  (message.isMe ? MessageStatus.sent : MessageStatus.read),
            );
          },
        );
      default:
        return FormattedMessageText(
          text: message.text,
          isMeSender: message.isMe,
        );
    }
  }
}

class _QuotedReplyBox extends StatelessWidget {
  final ReplyData reply;
  final bool isMe;
  final VoidCallback onTap;

  const _QuotedReplyBox({
    required this.reply,
    required this.isMe,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = isMe ? Colors.white : colors.questBlue;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isMe
              ? Colors.black.withValues(alpha: 0.16)
              : colors.textPrimary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border(left: BorderSide(color: accent, width: 2.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              reply.senderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              reply.previewText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isMe
                    ? Colors.white.withValues(alpha: 0.85)
                    : colors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusReceiptIcon extends StatelessWidget {
  final MessageStatus? status;
  final VoidCallback? onTapFailed;

  const _StatusReceiptIcon({this.status, this.onTapFailed});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    switch (status) {
      case MessageStatus.pending:
        return Icon(LucideIcons.clock,
            size: 12, color: Colors.white.withValues(alpha: 0.72));
      case MessageStatus.sent:
        return Icon(LucideIcons.check,
            size: 13, color: Colors.white.withValues(alpha: 0.78));
      case MessageStatus.delivered:
        return Icon(LucideIcons.checkCheck,
            size: 13, color: Colors.white.withValues(alpha: 0.78));
      case MessageStatus.read:
        return Icon(LucideIcons.checkCheck, size: 13, color: colors.skyBlue);
      case MessageStatus.error:
        return GestureDetector(
          onTap: onTapFailed,
          child: Icon(LucideIcons.circleAlert, size: 14, color: colors.crimson),
        );
      case null:
        return Icon(LucideIcons.check,
            size: 13, color: Colors.white.withValues(alpha: 0.78));
    }
  }
}
