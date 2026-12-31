import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/domain/emoji_message_helper.dart';
import 'package:quest/features/interaction/messaging/domain/sender_color_palette.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/channel_post_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/chat_file_opener.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/chat_quoted_card_builder.dart';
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
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_event_message_bubble.dart';
import 'package:quest/features/interaction/explore/presentation/games/friend_quest_bubble.dart';
import 'package:quest/features/interaction/explore/presentation/games/game_invite_bubble.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_bubble.dart';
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

  static bool isLegacyMediaUrl(String text, {required bool isSticker}) =>
      detectLegacyMediaUrl(text, isSticker: isSticker);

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

    // --- Channel identity take priority over group participants ---
    // For channels, we always resolve from thread (channel) identity, never from
    // per-member participant lists (which are empty for channels anyway).
    final channelSenderName = isChannel
        ? (msg.senderName?.trim() ?? (thread?.title ?? 'Channel'))
        : null;
    final channelSenderAvatar = isChannel
        ? thread?.avatarUrl
        : null;

    final displayTime =
        msg.metadata.isEdited ? 'edited · ${msg.time}' : msg.time;
    final gameSessionId = msg.metadata.gameSessionId;
    if (gameSessionId != null && gameSessionId.isNotEmpty) {
      return GameSessionBubble(
        sessionId: gameSessionId,
        sentByMe: isMe,
        peerName: recipientName,
        time: displayTime,
        onTap: isSelectionMode ? onTapMessage : null,
      );
    }

    final gameInviteId = msg.metadata.gameInviteId;
    if (gameInviteId != null && gameInviteId.isNotEmpty) {
      return GameInviteBubble(
        inviteId: gameInviteId,
        sentByMe: isMe,
        peerName: recipientName,
        time: displayTime,
        onTap: isSelectionMode ? onTapMessage : null,
      );
    }

    if (msg.text.startsWith('🎯 Friend quest:')) {
      return FriendQuestBubble(
        threadId: threadId,
        questText: msg.text,
        isMe: isMe,
        time: displayTime,
        onTap: isSelectionMode ? onTapMessage : null,
      );
    }

    // Determine sender display: channels use thread identity; groups use participant resolution
    final isFirstInStack =
        groupPos == MessageGroupPosition.first ||
        groupPos == MessageGroupPosition.alone;
    final isLastInStack =
        groupPos == MessageGroupPosition.last ||
        groupPos == MessageGroupPosition.alone;

    final participants = isChannel
        ? const <RoomParticipant>[]
        : (isGroup && !isMe)
            ? (ref.watch(roomParticipantsProvider(threadId)).value ??
                const <RoomParticipant>[])
            : const <RoomParticipant>[];
    RoomParticipant? senderParticipant;
    if (!isMe && !isChannel) {
      final rawSenderId = msg.senderId?.trim() ?? '';
      if (rawSenderId.isNotEmpty) {
        senderParticipant = participants
            .where((p) => p.userId == rawSenderId)
            .firstOrNull;
      }
      final rawSenderName = msg.senderName?.trim() ?? '';
      if (senderParticipant == null && rawSenderName.isNotEmpty) {
        senderParticipant = participants
            .where((p) => p.name.toLowerCase() == rawSenderName.toLowerCase())
            .firstOrNull;
      }
    }
    // For channels: use thread identity; for groups: use resolved participant
    final resolvedSenderName = isMe
        ? null
        : isChannel
            ? channelSenderName
            : ((msg.senderName?.trim().isNotEmpty ?? false)
                ? msg.senderName!.trim()
                : (senderParticipant?.name ?? (isAi ? 'Quest AI' : null)));
    final resolvedSenderAvatar = isMe
        ? null
        : isChannel
            ? channelSenderAvatar
            : (senderParticipant?.avatarUrl ?? (isGroup ? null : thread?.avatarUrl));
    final senderTitle = isGroup ? senderParticipant?.effectiveTitle : null;
    final senderDisplay = (resolvedSenderName != null &&
            senderTitle != null &&
            senderTitle.isNotEmpty)
        ? '$resolvedSenderName · $senderTitle'
        : resolvedSenderName;
    final senderName = ((isGroup || isAi) && isFirstInStack)
        ? senderDisplay
        : null;
    final senderColor = isAi
        ? context.colors.questBlue
        : SenderColorPalette.colorForSender(resolvedSenderName ?? msg.id);

    if (isChannel && msg.type == MessageType.text) {
      return ChannelPostBubble(
        channelName: thread?.title ?? 'Channel',
        channelAvatarUrl: thread?.avatarUrl,
        text: msg.text,
        time: displayTime,
        authorSignature: (msg.senderName != null &&
                msg.senderName!.trim().isNotEmpty)
            ? msg.senderName!.trim()
            : null,
        reactions: msg.reactions,
        currentUserId: Supabase.instance.client.auth.currentUser?.id,
        onToggleReaction: (emoji) => _toggleReaction(ref, emoji),
        onForward: () => ForwardTargetSheet.show(context, messages: [msg]),
      );
    }

    final bubble = _inner(
      context,
      ref,
      senderName,
      senderColor,
      resolvedSenderName,
      resolvedSenderAvatar,
    );
    final wrappedBubble = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (isMe)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: const SizedBox(height: 36),
            ),
          ),
        Flexible(flex: 0, child: bubble),
        if (!isMe)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: const SizedBox(height: 36),
            ),
          ),
      ],
    );
    if (isGroup && !isMe && !isAi) {
      return GroupMessageRow(
        senderName: resolvedSenderName ?? 'Member',
        avatarUrl: resolvedSenderAvatar,
        showAvatar: isLastInStack,
        onAvatarTap: senderParticipant != null
            ? () => context.push('/profile/${senderParticipant!.userId}')
            : null,
        child: wrappedBubble,
      );
    }
    return wrappedBubble;
  }

  Widget _inner(
    BuildContext context,
    WidgetRef ref,
    String? senderName,
    Color senderColor,
    String? resolvedSenderName,
    String? resolvedSenderAvatar,
  ) {
    final isMe = msg.isMe;
    final displayTime =
        msg.metadata.isEdited ? 'edited · ${msg.time}' : msg.time;
    final status =
        msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent);

    if (msg.type == MessageType.roundVideo && msg.mediaUrl != null) {
      return RoundVideoNoteBubble(
        mediaUrl: msg.mediaUrl!,
        isMe: isMe,
        time: displayTime,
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
        time: displayTime,
        onTap: () => context.go('/connect'),
      );
    }

    if (msg.type == MessageType.call) {
      final isVideoCall = msg.metadata.callType == 'video';
      final callStatus = msg.metadata.callStatus ?? 'completed';
      final peerId = (ref.read(chatProvider).value?.threads ?? const <ChatThread>[])
          .where((t) => t.id == threadId)
          .firstOrNull
          ?.otherUserId;
      return CallEventMessageBubble(
        summaryText: msg.text.isNotEmpty
            ? msg.text
            : (isVideoCall ? 'Video call' : 'Voice call'),
        isVideo: isVideoCall,
        isMissed: callStatus == 'missed',
        isDeclined: callStatus == 'declined' || callStatus == 'busy',
        isOutgoing: isMe,
        time: displayTime,
        onCallBack: (peerId == null || peerId.isEmpty)
            ? null
            : () async {
                try {
                  final session =
                      await ref.read(callControllerProvider.notifier).startCall(
                            calleeId: peerId,
                            callType:
                                isVideoCall ? CallType.video : CallType.audio,
                            roomId: threadId,
                          );
                  if (context.mounted) {
                    context.push('/call/${session.id}');
                  }
                } catch (_) {}
              },
      );
    }

    if (msg.type == MessageType.profileCard &&
        msg.metadata.sharedProfileId != null) {
      return ProfileCardBubble(
        name: msg.metadata.sharedProfileName ?? 'Explorer',
        avatarUrl: msg.metadata.sharedProfileAvatar,
        isMe: isMe,
        time: displayTime,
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
    if (msg.type == MessageType.image &&
        ((msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty) ||
            (msg.localMediaPath != null && msg.localMediaPath!.isNotEmpty))) {
      final resolvedUrl = msg.mediaUrl ?? '';
      if (msg.metadata.isViewOnce && resolvedUrl.isNotEmpty) {
        return ViewOnceMediaPill(
          isVideo: false,
          isMe: isMe,
          time: displayTime,
          onOpenOnce: () =>
              onOpenImage(resolvedUrl, QuestMediaCategory.images),
        );
      }
      Widget bubble = ImageMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: displayTime,
        status: status,
        groupPosition: groupPos,
        imageUrl: resolvedUrl,
        localMediaPath: msg.localMediaPath,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: resolvedUrl.isNotEmpty
            ? () => tapOr(() => onOpenImage(resolvedUrl, QuestMediaCategory.images))
            : null,
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
        onCancelUpload: () => ref
            .read(chatProvider.notifier)
            .cancelPendingUpload(threadId: threadId, messageId: msg.id),
        onRetryUpload: () => ref
            .read(chatProvider.notifier)
            .retryMessage(threadId: threadId, messageId: msg.id),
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
        time: displayTime,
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
        time: displayTime,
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
                  : (resolvedSenderName ??
                      (recipientName.trim().isNotEmpty
                          ? recipientName.trim()
                          : 'Member'));
              final resolvedAvatar = msg.isMe
                  ? ((me?.avatarUrl?.trim().isNotEmpty ?? false)
                      ? me!.avatarUrl!.trim()
                      : null)
                  : resolvedSenderAvatar;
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
                time: displayTime,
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
      final fName = msg.fileName ?? 'file';
      final fUrl = msg.mediaUrl ?? '';
      return FileMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: displayTime,
        status: status,
        groupPosition: groupPos,
        fileName: fName,
        fileSize: msg.fileSize ?? 0,
        fileUrl: fUrl,
        reactions: msg.reactions,
        onTap: () => tapOr(
          () => openChatFileAttachment(
            fileName: fName,
            fileUrl: fUrl,
            onOpenImage: onOpenImage,
            onOpenVideo: onOpenVideo,
          ),
        ),
        onLongPress: onEnterSelection,
        onMoreTap: onEnterSelection,
      );
    }

    // 4. Poll
    if (msg.type == MessageType.poll && msg.pollData != null) {
      return PollMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: displayTime,
        groupPosition: groupPos,
        pollData: msg.pollData!,
        reactions: msg.reactions,
        onVote: (optId) => ref
            .read(chatProvider.notifier)
            .votePoll(threadId: threadId, messageId: msg.id, optionId: optId),
      );
    }

    // 5. Video
    if (msg.type == MessageType.video &&
        ((msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty) ||
            (msg.localMediaPath != null && msg.localMediaPath!.isNotEmpty))) {
      final resolvedUrl = msg.mediaUrl ?? '';
      if (msg.metadata.isViewOnce && resolvedUrl.isNotEmpty) {
        return ViewOnceMediaPill(
          isVideo: true,
          isMe: isMe,
          time: displayTime,
          onOpenOnce: onOpenVideo,
        );
      }
      Widget videoBubble = VideoMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: displayTime,
        status: status,
        groupPosition: groupPos,
        videoUrl: resolvedUrl,
        localMediaPath: msg.localMediaPath,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: resolvedUrl.isNotEmpty ? () => tapOr(onOpenVideo) : null,
        onLongPress: onEnterSelection,
        onReactionTap: (emoji) => _toggleReaction(ref, emoji),
        onCancelUpload: () => ref
            .read(chatProvider.notifier)
            .cancelPendingUpload(threadId: threadId, messageId: msg.id),
        onRetryUpload: () => ref
            .read(chatProvider.notifier)
            .retryMessage(threadId: threadId, messageId: msg.id),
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
        time: displayTime,
        status: status,
        groupPosition: groupPos,
        reactions: msg.reactions,
        onTap: isSelectionMode ? onTapMessage : null,
        onReactionTap: (emoji) =>
            _toggleReaction(ref, emoji, burst: true, context: context),
      );
    }

    // 7. Standard text / Status reply / Feed share
    final hasStatusQuote = msg.metadata.isStatusReply;
    final quotedCard = buildChatQuotedReferenceCard(
      context: context,
      ref: ref,
      msg: msg,
      isMe: isMe,
      isSelectionMode: isSelectionMode,
      onTapMessage: onTapMessage,
    );

    final isSingleEmojiStatusReply =
        hasStatusQuote && emojiAnalysis.mode != MessageRenderMode.standardBubble;

    return TextMessageBubble(
      messageId: msg.id,
      isMeSender: isMe,
      time: displayTime,
      text: msg.text,
      status: status,
      groupPosition: groupPos,
      senderName: senderName,
      senderColor: senderColor,
      replyTo: msg.replyTo,
      quotedCard: quotedCard,
      isLargeEmojiReply: isSingleEmojiStatusReply,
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
      onTap: isSelectionMode ? onTapMessage : null,
      onReactionTap: (emoji) =>
          _toggleReaction(ref, emoji, burst: true, context: context),
      onReactionLongPress: () =>
          ReactionDetailsSheet.show(context, reactions: msg.reactions),
    );
  }
}
