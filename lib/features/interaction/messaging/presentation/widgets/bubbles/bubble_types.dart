import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/formatted_message_text.dart';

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
            if (replyTo != null)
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
            _ExpandableMessageText(
              text: text,
              isMeSender: isMeSender,
              searchQuery: searchQuery,
            ),
            if (linkPreview != null)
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
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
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

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;

  const ImageMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.imageUrl,
    this.senderName,
    this.senderColor,
    this.replyTo,
    this.reactions = const [],
    this.caption,
    this.onTap,
    this.onLongPress,
    this.onReactionTap,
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
            Hero(
              tag: 'media_$messageId',
              child: CachedNetworkImage(
                memCacheWidth: 480,
                imageUrl: imageUrl,
                width: 240,
                height: 180,
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  width: 240,
                  height: 180,
                  color: Colors.black12,
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
                errorWidget: (context, url, err) => Container(
                  width: 240,
                  height: 180,
                  color: Colors.black12,
                  child: const Icon(LucideIcons.imageOff, size: 40),
                ),
              ),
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
  });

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
                color: Colors.white24,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.file, color: Colors.white),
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
            const SizedBox(width: 8),
            BubbleMetaRow(
              time: time,
              isMe: isMeSender,
              status: status,
            ),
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
                const Icon(LucideIcons.barChart2, size: 18, color: Colors.white70),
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
                      border: Border.all(color: Colors.white24),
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
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: pct,
                          backgroundColor: Colors.white12,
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

/// Truncates messages exceeding 300 words with a WhatsApp-style "Read more"
/// / "Show less" toggle.
class _ExpandableMessageText extends StatefulWidget {
  final String text;
  final bool isMeSender;
  final String? searchQuery;

  const _ExpandableMessageText({
    required this.text,
    required this.isMeSender,
    this.searchQuery,
  });

  @override
  State<_ExpandableMessageText> createState() => _ExpandableMessageTextState();
}

class _ExpandableMessageTextState extends State<_ExpandableMessageText> {
  static const int _wordLimit = 150;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final matches = RegExp(r'\S+').allMatches(widget.text).toList();
    if (matches.length <= _wordLimit) {
      return FormattedMessageText(
        text: widget.text,
        isMeSender: widget.isMeSender,
        searchQuery: widget.searchQuery,
      );
    }

    final displayText = _expanded
        ? widget.text
        : '${widget.text.substring(0, matches[_wordLimit - 1].end)}…';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FormattedMessageText(
          text: displayText,
          isMeSender: widget.isMeSender,
          searchQuery: widget.searchQuery,
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Text(
            _expanded ? 'Show less' : 'Read more',
            style: TextStyle(
              color: widget.isMeSender
                  ? Colors.white
                  : context.colors.questBlue,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
