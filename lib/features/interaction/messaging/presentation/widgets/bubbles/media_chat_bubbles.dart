import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/pausable_animated_media.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/media_upload_status_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/inline_chat_video_surface.dart';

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
                  child: PausableAnimatedMedia(
                    imageUrl: mediaUrl,
                    fit: BoxFit.contain,
                    onTapWhilePlaying: onTap,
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
                    child: PausableAnimatedMedia(
                      imageUrl: mediaUrl,
                      fit: BoxFit.contain,
                      onTapWhilePlaying: onTap,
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
  final String? localMediaPath;
  final String? caption;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;
  final VoidCallback? onCancelUpload;
  final VoidCallback? onRetryUpload;

  const VideoMessageBubble({
    super.key,
    required this.messageId,
    required this.isMeSender,
    required this.time,
    required this.status,
    required this.groupPosition,
    required this.videoUrl,
    this.localMediaPath,
    this.caption,
    this.reactions = const [],
    this.onTap,
    this.onLongPress,
    this.onReactionTap,
    this.onCancelUpload,
    this.onRetryUpload,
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
            Stack(
              children: [
                if (videoUrl.isEmpty &&
                    localMediaPath != null &&
                    localMediaPath!.isNotEmpty)
                  Container(
                    width: 240,
                    height: 175,
                    color: Colors.black87,
                    alignment: Alignment.center,
                    child: const Icon(
                      LucideIcons.video,
                      size: 42,
                      color: Colors.white54,
                    ),
                  )
                else
                  InlineChatVideoSurface(
                    videoUrl: videoUrl,
                    thumbnailUrl: thumbUrl,
                    onFullscreen: onTap,
                    width: 240,
                    height: 175,
                  ),
                if (isMeSender &&
                    (status == MessageStatus.pending ||
                        status == MessageStatus.error))
                  MediaUploadStatusOverlay(
                    status: status,
                    onCancelUpload: onCancelUpload,
                    onRetryUpload: onRetryUpload,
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
