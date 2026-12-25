part of '../story_viewer_modal_v2.dart';

extension _StoryViewerSheetsPart on _StoryViewerModalV2State {
  String _resolveStoryMediaType(sp.StoryItem story) {
    if (story.mediaType == sp.StoryMediaType.video) return 'video';
    if (story.mediaType == sp.StoryMediaType.text) return 'text';
    final content = story.content?.trim() ?? '';
    final videoUrl = story.videoUrl?.trim() ?? '';
    if (content.isEmpty && videoUrl.isEmpty && story.caption.trim().isNotEmpty) {
      return 'text';
    }
    return 'image';
  }

  ChatMessageMetadata _buildStatusQuoteMetadata(
    _UserStoryGroup group,
    sp.StoryItem story,
  ) {
    final isOwner = _isStoryOwner(story);
    final mediaType = _resolveStoryMediaType(story);
    final content = story.content ?? '';
    final thumbnail = story.muxPlaybackId != null &&
            story.muxPlaybackId!.isNotEmpty
        ? 'https://image.mux.com/${story.muxPlaybackId}/thumbnail.jpg?width=160&height=160&fit_mode=smartcrop'
        : (content.startsWith('http') ? content : null);
    final created = story.createdAt ?? DateTime.now();

    return ChatMessageMetadata(
      quotedType: 'status',
      quotedItemId: story.id,
      quotedAuthorName: isOwner ? 'You' : group.authorName,
      quotedMediaType: mediaType,
      quotedDurationSeconds: story.explicitDuration?.inSeconds,
      quotedText: story.caption.trim().isNotEmpty ? story.caption.trim() : null,
      quotedExpiresAt:
          created.add(const Duration(hours: 24)).toIso8601String(),
      microThumbnail: thumbnail,
    );
  }

  void _showStoryReplySheet(
    BuildContext context,
    _UserStoryGroup group,
    sp.StoryItem story,
    StoryController controller,
  ) {
    controller.pause();
    var didSend = false;
    final textCtrl = TextEditingController();
    final quoteMeta = _buildStatusQuoteMetadata(group, story);
    final accentColor = _isStoryOwner(story)
        ? const Color(0xFF25D366)
        : context.colors.emerald;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17212B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 16,
          left: 16,
          right: 16,
          top: 14,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppAvatar(
                  name: group.authorName,
                  avatarUrl: group.authorAvatar,
                  radius: 14,
                ),
                const SizedBox(width: 8),
                Text(
                  'Reply to ${group.authorName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(LucideIcons.x, color: Colors.white54, size: 18),
                  onPressed: () => Navigator.pop(sheetCtx),
                ),
              ],
            ),
            const SizedBox(height: 8),
            QuotedReferenceCard(
              authorName: quoteMeta.quotedAuthorName ?? group.authorName,
              badgeLabel: 'Status',
              mediaType: quoteMeta.quotedMediaType ?? 'image',
              snippet: quoteMeta.quotedText,
              thumbnail: quoteMeta.microThumbnail,
              accentColor: accentColor,
              onDarkBubble: true,
              thumbnailSize: 44,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    textCapitalization: TextCapitalization.sentences,
                    controller: textCtrl,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Type a message…',
                      hintStyle: const TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF242F3D),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(LucideIcons.send, color: Color(0xFF2AABEE)),
                  onPressed: () async {
                    final text = textCtrl.text.trim();
                    if (text.isNotEmpty) {
                      didSend = true;
                      Navigator.pop(sheetCtx);
                      Navigator.pop(context); // Close story viewer
                      final targetId = group.authorId;
                      if (targetId != null && targetId.isNotEmpty) {
                        final roomId = await ref
                            .read(chatProvider.notifier)
                            .getOrCreateRoomForUser(targetId);
                        if (roomId.isNotEmpty) {
                          final activeStory = group.stories[
                              _currentStoryIndex < group.stories.length
                                  ? _currentStoryIndex
                                  : 0];
                          final meta =
                              _buildStatusQuoteMetadata(group, activeStory);
                          await ref.read(chatProvider.notifier).sendMessage(
                                threadId: roomId,
                                text: text,
                                replyToSender:
                                    '${meta.quotedAuthorName ?? group.authorName} • Status',
                                replyToText: activeStory.caption.isNotEmpty
                                    ? activeStory.caption
                                    : (meta.quotedMediaType == 'video'
                                        ? 'Video'
                                        : 'Photo'),
                                metadata: meta,
                              );
                        }
                        if (context.mounted) {
                          context.push('/connect/dm/$targetId');
                        }
                      }
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      textCtrl.dispose();
      if (!didSend && mounted) {
        controller.play();
      }
    });
  }

  bool _isStoryOwner(sp.StoryItem story) {
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    if (currentUid != null &&
        currentUid.isNotEmpty &&
        story.authorId != null &&
        story.authorId!.isNotEmpty) {
      return story.authorId == currentUid;
    }
    return story.isMe;
  }

  void _confirmDeleteStory(BuildContext context, sp.StoryItem story) {
    if (!_isStoryOwner(story)) return;
    final colors = context.colors;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text('Delete Story?', style: TextStyle(color: colors.textPrimary)),
        content: Text(
          'Are you sure you want to delete this story? It will be removed immediately.',
          style: TextStyle(color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.crimson),
            onPressed: () {
              Navigator.pop(dialogCtx);
              ref.read(sp.storiesProvider.notifier).deleteStory(story.id);
              Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
