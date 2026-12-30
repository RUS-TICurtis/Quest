import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/media_upload_status_overlay.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/expandable_message_text.dart';

class TextMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final String text;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final String? senderName;
  final Color? senderColor;
  final ReplyData? replyTo;
  final Widget? quotedCard;
  final bool isLargeEmojiReply;
  final List<BubbleReaction> reactions;
  final String? searchQuery;
  final ChatLinkPreviewData? linkPreview;

  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onReactionLongPress;

  const TextMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.text,
    required this.status,
    required this.groupPosition,
    this.senderName,
    this.senderColor,
    this.replyTo,
    this.quotedCard,
    this.isLargeEmojiReply = false,
    this.reactions = const [],
    this.searchQuery,
    this.linkPreview,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onReactionTap,
    this.onReactionLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return BubbleContainer(
      isMe: isMeSender,
      position: groupPosition,
      reactions: reactions,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      onLongPress: onLongPress,
      onReactionTap: onReactionTap,
      onReactionLongPress: onReactionLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (senderName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  senderName!,
                  style: TextStyle(
                    color: senderColor ?? context.colors.questBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            if (quotedCard != null)
              Padding(
                padding: EdgeInsets.only(bottom: text.isNotEmpty ? 6 : 2),
                child: quotedCard!,
              )
            else if (replyTo != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(6),
                  border: Border(
                    left: BorderSide(
                      color: isMeSender ? Colors.white70 : context.colors.questBlue,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      replyTo!.senderName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: isMeSender ? Colors.white : context.colors.questBlue,
                      ),
                    ),
                    Text(
                      replyTo!.messageText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isMeSender ? Colors.white70 : context.colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            if (text.isNotEmpty)
              isLargeEmojiReply
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        text,
                        style: const TextStyle(fontSize: 34, height: 1.1),
                      ),
                    )
                  : ExpandableMessageText(
                      text: text,
                      isMeSender: isMeSender,
                      searchQuery: searchQuery,
                    ),
            if (quotedCard == null && linkPreview != null)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (linkPreview!.title != null)
                      Text(
                        linkPreview!.title!,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    if (linkPreview!.desc != null)
                      Text(
                        linkPreview!.desc!,
                        style: TextStyle(
                          fontSize: 11,
                          color: isMeSender
                              ? Colors.white70
                              : context.colors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.bottomRight,
              child: BubbleMetaRow(
                time: time,
                isMe: isMeSender,
                status: status,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ImageMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final String? senderName;
  final Color? senderColor;
  final ReplyData? replyTo;
  final List<BubbleReaction> reactions;
  final String? caption;
  final String imageUrl;
  final String? localMediaPath;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onCancelUpload;
  final VoidCallback? onRetryUpload;

  const ImageMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.imageUrl,
    this.localMediaPath,
    this.senderName,
    this.senderColor,
    this.replyTo,
    this.reactions = const [],
    this.caption,
    this.onTap,
    this.onLongPress,
    this.onReactionTap,
    this.onCancelUpload,
    this.onRetryUpload,
  });

  @override
  Widget build(BuildContext context) {
    return BubbleContainer(
      isMe: isMeSender,
      position: groupPosition,
      reactions: reactions,
      onTap: onTap,
      onLongPress: onLongPress,
      onReactionTap: onReactionTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                Hero(
                  tag: 'media_$messageId',
                  child: (!kIsWeb &&
                          imageUrl.isEmpty &&
                          localMediaPath != null &&
                          localMediaPath!.isNotEmpty)
                      ? Image.file(
                          File(localMediaPath!),
                          width: 240,
                          height: 180,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 240,
                            height: 180,
                            color: Colors.black12,
                            child: const Icon(LucideIcons.imageOff, size: 40),
                          ),
                        )
                      : CachedNetworkImage(
                          memCacheWidth: 480,
                          imageUrl: imageUrl,
                          width: 240,
                          height: 180,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            width: 240,
                            height: 180,
                            color: Colors.black12,
                            child: const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (context, url, err) => Container(
                            width: 240,
                            height: 180,
                            color: Colors.black12,
                            child: const Icon(LucideIcons.imageOff, size: 40),
                          ),
                        ),
                ),
                if (isMeSender &&
                    (status == MessageStatus.pending ||
                        status == MessageStatus.error))
                  MediaUploadStatusOverlay(
                    status: status,
                    onCancelUpload: onCancelUpload,
                    onRetryUpload: onRetryUpload,
                  ),
                if (onLongPress != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: onLongPress,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.ellipsisVertical,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (caption != null && caption!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  caption!,
                  style: TextStyle(
                    color: isMeSender ? Colors.white : context.colors.textPrimary,
                    fontSize: 14,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4, top: 2),
              child: Align(
                alignment: Alignment.bottomRight,
                child: BubbleMetaRow(
                  time: time,
                  isMe: isMeSender,
                  status: status,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FileMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final String fileName;
  final int fileSize;
  final String fileUrl;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMoreTap;

  const FileMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.fileName,
    required this.fileSize,
    required this.fileUrl,
    this.reactions = const [],
    this.onTap,
    this.onLongPress,
    this.onMoreTap,
  });

  IconData _iconForFile(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.heic')) {
      return LucideIcons.image;
    }
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mkv')) {
      return LucideIcons.video;
    }
    if (lower.endsWith('.pdf') ||
        lower.endsWith('.doc') ||
        lower.endsWith('.docx') ||
        lower.endsWith('.txt')) {
      return LucideIcons.fileText;
    }
    if (lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z')) {
      return LucideIcons.fileArchive;
    }
    return LucideIcons.file;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return BubbleContainer(
      isMe: isMeSender,
      position: groupPosition,
      reactions: reactions,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isMeSender
                    ? Colors.white24
                    : context.colors.questBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _iconForFile(fileName),
                color: isMeSender ? Colors.white : context.colors.questBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isMeSender ? Colors.white : context.colors.textPrimary,
                    ),
                  ),
                  Text(
                    _formatSize(fileSize),
                    style: TextStyle(
                      fontSize: 12,
                      color: isMeSender ? Colors.white70 : context.colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            BubbleMetaRow(
              time: time,
              isMe: isMeSender,
              status: status,
            ),
            if (onMoreTap != null || onLongPress != null) ...[
              const SizedBox(width: 2),
              GestureDetector(
                onTap: onMoreTap ?? onLongPress,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    LucideIcons.ellipsisVertical,
                    size: 16,
                    color:
                        isMeSender ? Colors.white70 : context.colors.textMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class PollMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageGroupPosition groupPosition;
  final PollData pollData;
  final List<BubbleReaction> reactions;
  final void Function(String optionId)? onVote;

  const PollMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.groupPosition,
    required this.pollData,
    this.reactions = const [],
    this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final totalVotes = pollData.totalVotes;

    return BubbleContainer(
      isMe: isMeSender,
      position: groupPosition,
      reactions: reactions,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.barChart2,
                  size: 18,
                  color: isMeSender ? Colors.white70 : context.colors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Poll',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isMeSender ? Colors.white70 : context.colors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              pollData.question,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: isMeSender ? Colors.white : context.colors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            ...pollData.options.map((opt) {
              final pct = totalVotes > 0 ? (opt.votesCount / totalVotes) : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () => onVote?.call(opt.id),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isMeSender
                            ? Colors.white24
                            : context.colors.border,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              opt.title,
                              style: TextStyle(
                                fontSize: 13,
                                color: isMeSender ? Colors.white : context.colors.textPrimary,
                              ),
                            ),
                            Text(
                              '${(pct * 100).toInt()}%',
                              style: TextStyle(
                                fontSize: 11,
                                color: isMeSender ? Colors.white70 : context.colors.textMuted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: pct,
                          backgroundColor: isMeSender
                              ? Colors.white12
                              : context.colors.surface,
                          valueColor: AlwaysStoppedAnimation(
                            isMeSender ? Colors.white : context.colors.questBlue,
                          ),
                          minHeight: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                '$totalVotes votes • $time',
                style: TextStyle(
                  fontSize: 10,
                  color: isMeSender ? Colors.white70 : context.colors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
