import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';

/// Transparent-background sticker bubble (matches WhatsApp/Telegram/Finishd style).
class StickerMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageStatus status;
  final String mediaUrl;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;

  const StickerMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.mediaUrl,
    this.reactions = const [],
    this.onTap,
    this.onLongPress,
    this.onReactionTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: isMeSender ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          crossAxisAlignment:
              isMeSender ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: onTap,
              onLongPress: onLongPress,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.48,
                  maxHeight: 190,
                ),
                child: Hero(
                  tag: 'media_$messageId',
                  child: CachedNetworkImage(
                    imageUrl: mediaUrl,
                    fit: BoxFit.contain,
                    placeholder: (context, url) => const SizedBox(
                      width: 140,
                      height: 140,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: colors.card.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        LucideIcons.sticker,
                        size: 40,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: BubbleMetaRow(
                time: time,
                isMe: isMeSender,
                status: status,
              ),
            ),
            if (reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 4,
                  children: reactions
                      .map(
                        (r) => GestureDetector(
                          onTap: () => onReactionTap?.call(r.emoji),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colors.border),
                            ),
                            child: Text(
                              r.count > 1 ? '${r.emoji} ${r.count}' : r.emoji,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Animated GIF bubble with `BoxFit.contain`, subtle `GIF` pill badge, and Hero zoom.
class GifMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final String mediaUrl;
  final String? caption;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;

  const GifMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.mediaUrl,
    this.caption,
    this.reactions = const [],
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
            Stack(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.65,
                    maxHeight: 280,
                    minWidth: 160,
                    minHeight: 120,
                  ),
                  child: Hero(
                    tag: 'media_$messageId',
                    child: CachedNetworkImage(
                      imageUrl: mediaUrl,
                      fit: BoxFit.contain,
                      placeholder: (context, url) => Container(
                        width: 220,
                        height: 160,
                        color: Colors.black26,
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      errorWidget: (context, url, error) => Container(
                        width: 220,
                        height: 150,
                        color: Colors.black26,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.imageOff,
                                size: 32, color: Colors.white54),
                            SizedBox(height: 6),
                            Text(
                              'GIF unavailable',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'GIF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (caption != null && caption!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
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

/// Rich video message bubble with Cloudinary/Mux thumbnail derivation and play overlay.
class VideoMessageBubble extends StatelessWidget {
  final String messageId;
  final bool isMeSender;
  final String time;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final String videoUrl;
  final String? caption;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;

  const VideoMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.videoUrl,
    this.caption,
    this.reactions = const [],
    this.onTap,
    this.onLongPress,
    this.onReactionTap,
  });

  String? _deriveThumbnailUrl(String url) {
    if (url.contains('/video/upload/')) {
      return url
          .replaceFirst(
            '/video/upload/',
            '/video/upload/so_0,w_480,h_360,c_fill/',
          )
          .replaceFirst(RegExp(r'\.(mp4|mov|avi|webm)$', caseSensitive: false), '.jpg');
    }
    final muxMatch = RegExp(r'stream\.mux\.com/([a-zA-Z0-9_-]+)\.m3u8')
        .firstMatch(url);
    if (muxMatch != null) {
      return 'https://image.mux.com/${muxMatch.group(1)}/thumbnail.webp?time=0&width=480';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final thumbUrl = _deriveThumbnailUrl(videoUrl);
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
            SizedBox(
              width: 240,
              height: 175,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumbUrl != null)
                    CachedNetworkImage(
                      imageUrl: thumbUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(color: Colors.black45),
                      errorWidget: (_, _, _) => Container(
                        color: Colors.black54,
                        child: const Icon(
                          LucideIcons.film,
                          color: Colors.white38,
                          size: 40,
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF1A1F2E), Color(0xFF0E1118)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  Container(color: Colors.black.withValues(alpha: 0.25)),
                  Center(
                    child: Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        LucideIcons.play,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.video,
                              color: Colors.white, size: 11),
                          SizedBox(width: 4),
                          Text(
                            'VIDEO',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (caption != null && caption!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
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
