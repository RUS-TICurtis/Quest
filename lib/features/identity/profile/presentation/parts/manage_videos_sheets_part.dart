part of '../manage_videos_screen.dart';

mixin _ManageVideosSheetsPart on ConsumerState<ManageVideosScreen> {
  Widget _buildEmptyState(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: colors.questBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.video,
                size: 42,
                color: colors.questBlue,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No Uploaded Videos Yet',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Capture moments, record vlogs, or upload short clips to publish them to the Quest feed.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.questBlue,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push('/create');
              },
              icon: const Icon(LucideIcons.video, size: 20),
              label: const Text(
                'Record Video Experience',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDetailsDialog(CreatorVideo video) {
    final titleController = TextEditingController(text: video.title);
    final descController = TextEditingController(text: video.description);
    final colors = context.colors;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Edit Video Details',
          style: TextStyle(
              color: colors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: titleController,
                decoration: InputDecoration(
                  labelText: 'Title',
                  labelStyle: TextStyle(color: colors.textMuted),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: descController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Description',
                  labelStyle: TextStyle(color: colors.textMuted),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.questBlue,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              HapticFeedback.lightImpact();
              await ref
                  .read(creatorVideosProvider.notifier)
                  .updateVideoMetadata(
                    videoId: video.id,
                    title: titleController.text.trim(),
                    description: descController.text.trim(),
                  );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Video details updated'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(() {
      titleController.dispose();
      descController.dispose();
    });
  }

  void _showVisibilitySheet(CreatorVideo video) {
    final colors = context.colors;
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Change Video Visibility',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(LucideIcons.globe, color: AppColors.emerald),
                title: Text('Public',
                    style: TextStyle(color: colors.textPrimary)),
                subtitle: Text('Visible to anyone on Quest',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: video.visibility == 'public'
                    ? const Icon(LucideIcons.check, color: AppColors.emerald)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  HapticFeedback.lightImpact();
                  await ref
                      .read(creatorVideosProvider.notifier)
                      .updateVideoVisibility(
                          videoId: video.id, visibility: 'public');
                },
              ),
              ListTile(
                leading:
                    Icon(LucideIcons.users, color: colors.questBlue),
                title: Text('Followers Only',
                    style: TextStyle(color: colors.textPrimary)),
                subtitle: Text('Only your connections can see this',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: video.visibility == 'followers'
                    ? Icon(LucideIcons.check, color: colors.questBlue)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  HapticFeedback.lightImpact();
                  await ref
                      .read(creatorVideosProvider.notifier)
                      .updateVideoVisibility(
                          videoId: video.id, visibility: 'followers');
                },
              ),
              ListTile(
                leading:
                    const Icon(LucideIcons.lock, color: Colors.orangeAccent),
                title: Text('Private',
                    style: TextStyle(color: colors.textPrimary)),
                subtitle: Text('Only you can view this video',
                    style: TextStyle(color: colors.textMuted, fontSize: 12)),
                trailing: video.visibility == 'private'
                    ? const Icon(LucideIcons.check, color: Colors.orangeAccent)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  HapticFeedback.lightImpact();
                  await ref
                      .read(creatorVideosProvider.notifier)
                      .updateVideoVisibility(
                          videoId: video.id, visibility: 'private');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _shareVideo(CreatorVideo video) {
    InAppShareSheet.show(
      context: context,
      title: video.title.isNotEmpty ? video.title : 'Creator Video Experience',
      subtitle: video.description,
      thumbnailUrl: video.thumbnailUrl,
      shareUrl: 'https://qwst.run/experience/${video.id}',
    );
  }

  void _confirmDeleteVideo(CreatorVideo video) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.colors.surface,
        title: Text(
          'Delete Video?',
          style: TextStyle(color: context.colors.textPrimary),
        ),
        content: Text(
          'Are you sure you want to delete "${video.title.isNotEmpty ? video.title : "this video"}"? This action cannot be undone.',
          style: TextStyle(color: context.colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              HapticFeedback.mediumImpact();
              final success = await ref
                  .read(creatorVideosProvider.notifier)
                  .deleteVideo(video.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(success
                        ? 'Video deleted successfully'
                        : 'Failed to delete video'),
                    backgroundColor:
                        success ? Colors.green : Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
