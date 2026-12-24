part of '../story_viewer_modal_v2.dart';

extension _StoryViewerSheetsPart on _StoryViewerModalV2State {
  void _showStoryReplySheet(
    BuildContext context,
    _UserStoryGroup group,
    sp.StoryItem story,
  ) {
    final textCtrl = TextEditingController();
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
          top: 16,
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
                          await ref.read(chatProvider.notifier).sendMessage(
                                threadId: roomId,
                                text: text,
                                replyToSender: '${group.authorName} • Story',
                                replyToText: activeStory.caption.isNotEmpty
                                    ? activeStory.caption
                                    : 'Story',
                                mediaUrl: activeStory.content,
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
    ).whenComplete(textCtrl.dispose);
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
