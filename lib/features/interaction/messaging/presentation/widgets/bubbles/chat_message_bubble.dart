import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/domain/emoji_message_helper.dart';
import 'package:quest/features/interaction/messaging/domain/sender_color_palette.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/channel_post_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/group_message_row.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/location_and_profile_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/media_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/reaction_burst_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/round_video_note_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/smart_emoji_message_tile.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/spoiler_particle_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/voice_note_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/reaction_details_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/friend_quest_bubble.dart';
import 'package:quest/features/interaction/explore/presentation/games/game_invite_bubble.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dispatches a [ChatMessage] to the correct bubble widget (text, media,
/// sticker, GIF, voice, file, poll, channel post, group row, etc.).
/// All screen-level behaviour is injected via callbacks so `ChatScreen`
/// stays a thin composition layer.
class ChatMessageBubble extends ConsumerWidget {
  final ChatMessage msg;
  final MessageGroupPosition groupPos;
  final bool isAi;
  final String threadId;
  final String recipientName;
  final String searchQuery;
  final bool isSelectionMode;
  final VoidCallback onTapMessage;
  final VoidCallback onEnterSelection;
  final void Function(String imageUrl, QuestMediaCategory category) onOpenImage;
  final VoidCallback onOpenVideo;

  const ChatMessageBubble({
    super.key,
    required this.msg,
    required this.groupPos,
    required this.isAi,
    required this.threadId,
    required this.recipientName,
    required this.searchQuery,
    required this.isSelectionMode,
    required this.onTapMessage,
    required this.onEnterSelection,
    required this.onOpenImage,
    required this.onOpenVideo,
  });

  static bool isLegacyMediaUrl(String text, {required bool isSticker}) {
    final trimmed = text.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return false;
    }
    if (trimmed.contains(' ')) return false;
    final lower = trimmed.toLowerCase();
    final isKlipyOrTenor =
        lower.contains('klipy.com') ||
        lower.contains('tenor.com') ||
        lower.contains('giphy.com');
    if (isSticker) {
      return isKlipyOrTenor && lower.endsWith('.webp');
    }
    return lower.endsWith('.gif') ||
        (isKlipyOrTenor && !lower.endsWith('.webp'));
  }

  void _toggleReaction(
    WidgetRef ref,
    String emoji, {
    bool burst = false,
    BuildContext? context,
  }) {
    if (burst && context != null) {
      ReactionBurstOverlay.show(context, emoji: emoji);
    }
    ref
        .read(chatProvider.notifier)
        .toggleReaction(threadId: threadId, messageId: msg.id, emoji: emoji);
  }

  void _doubleTapReact(BuildContext context, WidgetRef ref) {
    HapticFeedback.lightImpact();
    final defaultEmoji = ref
        .read(localStorageServiceProvider)
        .getDefaultReactionEmoji();
    _toggleReaction(ref, defaultEmoji, burst: true, context: context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMe = msg.isMe;
    final thread = ref
        .read(chatProvider)
        .value
        ?.threads
        .where((t) => t.id == threadId)
        .firstOrNull;
    final isGroup = thread?.isGroup ?? false;
    final isChannel = thread?.isChannel ?? false;

    final gameInviteId = msg.metadata.gameInviteId;
    if (gameInviteId != null && gameInviteId.isNotEmpty) {
      return GameInviteBubble(
        inviteId: gameInviteId,
        sentByMe: isMe,
      );
    }

    if (msg.text.startsWith('🎯 Friend quest:')) {
      return FriendQuestBubble(
        threadId: threadId,
        questText: msg.text,
        isMe: isMe,
      );
    }

    final isFirstInStack =
        groupPos == MessageGroupPosition.first ||
        groupPos == MessageGroupPosition.alone;
    final isLastInStack =
        groupPos == MessageGroupPosition.last ||
        groupPos == MessageGroupPosition.alone;

    final rawSenderName = isMe
        ? null
        : (msg.senderName ?? (isAi ? 'Quest AI' : null));
    final senderName = (isGroup && !isFirstInStack) ? null : rawSenderName;
    final senderColor = isAi
        ? context.colors.questBlue
        : SenderColorPalette.colorForSender(rawSenderName ?? msg.id);

    if (isChannel && msg.type == MessageType.text) {
      return ChannelPostBubble(
        channelName: thread?.title ?? 'Channel',
        channelAvatarUrl: thread?.avatarUrl,
        text: msg.text,
        time: msg.time,
        reactions: msg.reactions,
        currentUserId: Supabase.instance.client.auth.currentUser?.id,
        onToggleReaction: (emoji) => _toggleReaction(ref, emoji),
        onForward: () => ForwardTargetSheet.show(context, messages: [msg]),
      );
    }

    final bubble = _inner(context, ref, senderName, senderColor);
    if (isGroup && !isMe && !isAi) {
      final participants =
          ref.read(roomParticipantsProvider(threadId)).value ?? const [];
      final match = rawSenderName == null
          ? null
          : participants
                .where(
                  (p) => p.name.toLowerCase() == rawSenderName.toLowerCase(),
                )
                .firstOrNull;
      return GroupMessageRow(
        senderName: rawSenderName ?? 'Member',
        avatarUrl: match?.avatarUrl,
        showAvatar: isLastInStack,
        onAvatarTap: match != null
            ? () => context.push('/profile/${match.userId}')
            : null,
        child: bubble,
      );
    }
    return bubble;
  }

  Widget _inner(
    BuildContext context,
    WidgetRef ref,
    String? senderName,
    Color senderColor,
  ) {
    final isMe = msg.isMe;
    final status =
        msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent);

    if (msg.type == MessageType.roundVideo && msg.mediaUrl != null) {
      return RoundVideoNoteBubble(
        mediaUrl: msg.mediaUrl!,
        isMe: isMe,
        time: msg.time,
        status: msg.status,
      );
    }

    if (msg.type == MessageType.location &&
        msg.metadata.latitude != null &&
        msg.metadata.longitude != null) {
      return LocationPinBubble(
        latitude: msg.metadata.latitude!,
        longitude: msg.metadata.longitude!,
        label: msg.metadata.locationLabel ?? 'Shared Location',
        isMe: isMe,
        time: msg.time,
        onTap: () => context.go('/connect'),
      );
    }

    if (msg.type == MessageType.profileCard &&
        msg.metadata.sharedProfileId != null) {
      return ProfileCardBubble(
        name: msg.metadata.sharedProfileName ?? 'Explorer',
        avatarUrl: msg.metadata.sharedProfileAvatar,
        isMe: isMe,
        time: msg.time,
        onTap: () => context.push('/profile/${msg.metadata.sharedProfileId}'),
      );
    }

    void tapOr(VoidCallback action) {
      if (isSelectionMode) {
        onTapMessage();
      } else {
        action();
      }
    }

    // 1. Image
    if (msg.type == MessageType.image && msg.mediaUrl != null) {
      if (msg.metadata.isViewOnce) {
        return ViewOnceMediaPill(
          isVideo: false,
          isMe: isMe,
          time: msg.time,
          onOpenOnce: () =>
              onOpenImage(msg.mediaUrl!, QuestMediaCategory.images),
        );
      }
      Widget bubble = ImageMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: status,
        groupPosition: groupPos,
        imageUrl: msg.mediaUrl!,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () =>
            tapOr(() => onOpenImage(msg.mediaUrl!, QuestMediaCategory.images)),
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
      );
      if (msg.metadata.isSpoiler) {
        bubble = SpoilerParticleOverlay(enabled: true, child: bubble);
      }
      if (msg.metadata.isHd) {
        bubble = Stack(
          clipBehavior: Clip.none,
          children: [
            bubble,
            Positioned(
              top: 10,
              right: isMe ? 20 : null,
              left: isMe ? null : 20,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    'HD',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }
      return bubble;
    }

    // 1b. Sticker
    final stickerUrl = msg.type == MessageType.sticker
        ? (msg.mediaUrl ?? (msg.text.startsWith('http') ? msg.text : null))
        : (isLegacyMediaUrl(msg.text, isSticker: true)
              ? msg.text.trim()
              : null);
    if (stickerUrl != null && stickerUrl.isNotEmpty) {
      return StickerMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: status,
        mediaUrl: stickerUrl,
        reactions: msg.reactions,
        onTap: () =>
            tapOr(() => onOpenImage(stickerUrl, QuestMediaCategory.stickers)),
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
      );
    }

    // 1c. GIF
    final gifUrl = msg.type == MessageType.gif
        ? (msg.mediaUrl ?? (msg.text.startsWith('http') ? msg.text : null))
        : (isLegacyMediaUrl(msg.text, isSticker: false)
              ? msg.text.trim()
              : null);
    if (gifUrl != null && gifUrl.isNotEmpty) {
      return GifMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: status,
        groupPosition: groupPos,
        mediaUrl: gifUrl,
        caption: msg.type == MessageType.gif && msg.text.isNotEmpty
            ? msg.text
            : null,
        reactions: msg.reactions,
        onTap: () => tapOr(() => onOpenImage(gifUrl, QuestMediaCategory.gifs)),
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
      );
    }

    // 2. Voice note
    if (msg.type == MessageType.voiceNote) {
      return BubbleContainer(
        isMe: isMe,
        position: groupPos,
        reactions: msg.reactions,
        onLongPress: onEnterSelection,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Consumer(
            builder: (context, ref, _) {
              final me = msg.isMe
                  ? ref.watch(
                      userProvider.select(
                        (u) => (
                          name: u.value?.name,
                          avatarUrl: u.value?.avatarUrl,
                        ),
                      ),
                    )
                  : null;
              final resolvedName = msg.isMe
                  ? ((me?.name?.trim().isNotEmpty ?? false)
                      ? me!.name!.trim()
                      : 'User')
                  : (msg.senderName ?? recipientName);
              final resolvedAvatar = msg.isMe
                  ? ((me?.avatarUrl?.trim().isNotEmpty ?? false)
                      ? me!.avatarUrl!.trim()
                      : null)
                  : null;
              return VoiceNoteBubble(
                messageId: msg.id,
                durationSeconds: msg.voiceDurationSeconds > 0
                    ? msg.voiceDurationSeconds
                    : 10,
                isMe: msg.isMe,
                isPlayed: msg.metadata.isVoicePlayed,
                mediaUrl: msg.mediaUrl,
                fileSizeBytes: msg.fileSize,
                waveform: msg.waveform,
                senderName: resolvedName,
                senderAvatarUrl: resolvedAvatar,
                time: msg.time,
                status: msg.status ??
                    (isMe ? MessageStatus.sent : MessageStatus.read),
              );
            },
          ),
        ),
      );
    }

    // 3. File
    if (msg.type == MessageType.file) {
      return FileMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: status,
        groupPosition: groupPos,
        fileName: msg.fileName ?? 'file.pdf',
        fileSize: msg.fileSize ?? 1024000,
        fileUrl: msg.mediaUrl ?? 'https://quest.app/files/file.pdf',
        reactions: msg.reactions,
        onLongPress: onEnterSelection,
      );
    }

    // 4. Poll
    if (msg.type == MessageType.poll && msg.pollData != null) {
      return PollMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        groupPosition: groupPos,
        pollData: msg.pollData!,
        reactions: msg.reactions,
        onVote: (optId) => ref
            .read(chatProvider.notifier)
            .votePoll(threadId: threadId, messageId: msg.id, optionId: optId),
      );
    }

    // 5. Video
    if (msg.type == MessageType.video && msg.mediaUrl != null) {
      if (msg.metadata.isViewOnce) {
        return ViewOnceMediaPill(
          isVideo: true,
          isMe: isMe,
          time: msg.time,
          onOpenOnce: onOpenVideo,
        );
      }
      Widget videoBubble = VideoMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: status,
        groupPosition: groupPos,
        videoUrl: msg.mediaUrl!,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () => tapOr(onOpenVideo),
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
      );
      if (msg.metadata.isSpoiler) {
        videoBubble = SpoilerParticleOverlay(enabled: true, child: videoBubble);
      }
      return videoBubble;
    }

    // 6. Emoji-only
    final emojiAnalysis = EmojiMessageAnalyzer.analyze(msg.text);
    if (emojiAnalysis.mode != MessageRenderMode.standardBubble &&
        msg.replyTo == null &&
        msg.linkTargetRoute == null) {
      return SmartEmojiMessageTile(
        text: msg.text,
        analysis: emojiAnalysis,
        messageId: msg.id,
        isMe: isMe,
        time: msg.time,
        status: status,
        groupPosition: groupPos,
        reactions: msg.reactions,
        onTap: onTapMessage,
        onDoubleTap: () => _doubleTapReact(context, ref),
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) =>
            _toggleReaction(ref, emoji, burst: true, context: context),
      );
    }

    // 7. Standard text
    return TextMessageBubble(
      messageId: msg.id,
      isMeSender: isMe,
      time: msg.time,
      text: msg.text,
      status: status,
      groupPosition: groupPos,
      senderName: senderName,
      senderColor: senderColor,
      replyTo: msg.replyTo,
      reactions: msg.reactions,
      searchQuery: searchQuery,
      linkPreview: msg.linkTargetRoute != null
          ? ChatLinkPreviewData(
              url: msg.linkTargetRoute!,
              title: msg.linkTitle ?? 'Explore Quest',
              desc: msg.linkSubtitle ?? 'Discover community quests',
              imageUrl: msg.mediaUrl,
              layout: (msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty)
                  ? LinkPreviewLayout.topMedia
                  : LinkPreviewLayout.sideMedia,
            )
          : null,
      onTap: onTapMessage,
      onDoubleTap: () => _doubleTapReact(context, ref),
      onLongPress: onEnterSelection,
      onReactionTap: (emoji) =>
          _toggleReaction(ref, emoji, burst: true, context: context),
      onReactionLongPress: () =>
          ReactionDetailsSheet.show(context, reactions: msg.reactions),
    );
  }
}
