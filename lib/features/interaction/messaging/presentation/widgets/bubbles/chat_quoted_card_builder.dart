import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/domain/sender_color_palette.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/quoted_reference_card.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';

/// Builds a [QuotedReferenceCard] for status replies or feed shares inside a chat bubble.
Widget? buildChatQuotedReferenceCard({
  required BuildContext context,
  required WidgetRef ref,
  required ChatMessage msg,
  required bool isMe,
  required bool isSelectionMode,
  required VoidCallback onTapMessage,
}) {
  final meta = msg.metadata;
  final hasStatusQuote = meta.isStatusReply;
  final hasFeedQuote = meta.isFeedShare ||
      (msg.type == MessageType.linkPreview &&
          msg.linkTargetRoute != null &&
          msg.linkTargetRoute!.startsWith('/feed'));

  if (hasStatusQuote) {
    final quoteAuthor = meta.quotedAuthorName ??
        (msg.replyTo?.senderName.split(' • ').firstOrNull ?? 'Status');
    final isOwnStatus = quoteAuthor.toLowerCase() == 'you';
    final accent = isOwnStatus
        ? const Color(0xFF25D366)
        : SenderColorPalette.colorForSender(quoteAuthor);
    return QuotedReferenceCard(
      authorName: quoteAuthor,
      badgeLabel: 'Status',
      mediaType: meta.quotedMediaType ?? 'image',
      snippet: meta.quotedText ?? msg.replyTo?.previewText,
      durationSeconds: meta.quotedDurationSeconds,
      thumbnail: meta.microThumbnail ?? msg.replyTo?.mediaUrl,
      bgColorHex: meta.quotedBgColorHex,
      accentColor: accent,
      onDarkBubble: isMe,
      thumbnailSize: 48,
      onTap: () {
        if (isSelectionMode) {
          onTapMessage();
          return;
        }
        if (meta.isQuotedStatusExpired) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This status is no longer available'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
          return;
        }
        final stories = ref.read(storiesProvider).value ?? const <StoryItem>[];
        final targetStory =
            stories.where((s) => s.id == meta.quotedItemId).firstOrNull;
        if (targetStory != null) {
          StoryViewerModalV2.show(
            context,
            customStories: [targetStory],
            initialIndex: 0,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This status is no longer available'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
    );
  }

  if (hasFeedQuote) {
    final feedAuthor = meta.quotedAuthorName ?? 'Quest';
    return QuotedReferenceCard(
      authorName: feedAuthor,
      badgeLabel: 'Feed',
      mediaType: meta.quotedMediaType ?? 'video',
      snippet: meta.quotedText ?? msg.linkTitle ?? 'Watch on Quest',
      durationSeconds: meta.quotedDurationSeconds,
      thumbnail: meta.microThumbnail ?? msg.mediaUrl,
      accentColor: isMe ? Colors.white : context.colors.questBlue,
      onDarkBubble: isMe,
      thumbnailSize: 48,
      onTap: () {
        if (isSelectionMode) {
          onTapMessage();
          return;
        }
        String target = msg.linkTargetRoute?.trim() ?? '';
        final expMatch = RegExp(
          r'(?:qwst\.run|questrun-one\.vercel\.app)/experience/([a-zA-Z0-9_-]+)',
        ).firstMatch(target);
        if (expMatch != null) {
          target = '/feed?experience=${expMatch.group(1)}';
        } else if (target.isEmpty || target.startsWith('http')) {
          target = meta.quotedItemId != null
              ? '/feed?experience=${meta.quotedItemId}'
              : '/feed';
        }
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          router.push(target);
        });
      },
    );
  }

  return null;
}
