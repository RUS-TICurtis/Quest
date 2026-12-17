import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';
import 'package:quest/core/utils/time_utils.dart';

class ManageVideosScreen extends ConsumerStatefulWidget {
  const ManageVideosScreen({super.key});

  @override
  ConsumerState<ManageVideosScreen> createState() => _ManageVideosScreenState();
}

class _ManageVideosScreenState extends ConsumerState<ManageVideosScreen> {
  String _selectedFilter = 'All'; // 'All', 'Most Viewed', 'Most Liked'

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final videosAsync = ref.watch(creatorVideosProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Manage Uploaded Videos',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(LucideIcons.refreshCw, color: colors.questBlue),
            tooltip: 'Refresh',
            onPressed: () {
              HapticFeedback.lightImpact();
              ref.read(creatorVideosProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: videosAsync.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: colors.questBlue),
        ),
        error: (err, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.circleAlert, size: 48, color: colors.crimson),
                const SizedBox(height: 16),
                Text(
                  'Failed to load uploaded videos',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  err.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () =>
                      ref.read(creatorVideosProvider.notifier).refresh(),
                  icon: const Icon(LucideIcons.refreshCw, size: 18),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
        data: (videos) {
          if (videos.isEmpty) {
            return _buildEmptyState(context);
          }

          // Compute aggregate metrics
          final totalViews =
              videos.fold<int>(0, (sum, v) => sum + v.viewCount);
          final totalLikes =
              videos.fold<int>(0, (sum, v) => sum + v.likeCount);
          final totalComments =
              videos.fold<int>(0, (sum, v) => sum + v.commentCount);
          final totalShares =
              videos.fold<int>(0, (sum, v) => sum + v.shareCount);

          // Apply sort
          final sortedVideos = List<CreatorVideo>.from(videos);
          if (_selectedFilter == 'Most Viewed') {
            sortedVideos.sort((a, b) => b.viewCount.compareTo(a.viewCount));
          } else if (_selectedFilter == 'Most Liked') {
            sortedVideos.sort((a, b) => b.likeCount.compareTo(a.likeCount));
          } else {
            sortedVideos.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }

          return RefreshIndicator(
            color: colors.questBlue,
            onRefresh: () => ref.read(creatorVideosProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                // Analytics Summary Banner
                _buildAnalyticsSummary(
                  totalVideos: videos.length,
                  totalViews: totalViews,
                  totalLikes: totalLikes,
                  totalComments: totalComments,
                  totalShares: totalShares,
                ),
                const SizedBox(height: 20),

                // Filter Chips Row
                Row(
                  children: ['All', 'Most Viewed', 'Most Liked'].map((filter) {
                    final isSelected = _selectedFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: isSelected,
                        selectedColor: colors.questBlue,
                        backgroundColor: colors.surface,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : colors.textMuted,
                          fontSize: 12.5,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? colors.questBlue
                              : colors.border.withValues(alpha: 0.6),
                        ),
                        onSelected: (val) {
                          if (val) {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedFilter = filter);
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // Videos List
                ...sortedVideos.map((video) => _buildVideoCard(video)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAnalyticsSummary({
    required int totalVideos,
    required int totalViews,
    required int totalLikes,
    required int totalComments,
    required int totalShares,
  }) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Creator Analytics Overview',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.questBlue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$totalVideos Videos',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _metricStat(
                icon: LucideIcons.eye,
                value: '$totalViews',
                label: 'Views',
                color: colors.questBlue,
              ),
              _metricStat(
                icon: LucideIcons.heart,
                value: '$totalLikes',
                label: 'Likes',
                color: Colors.redAccent,
              ),
              _metricStat(
                icon: LucideIcons.messageCircle,
                value: '$totalComments',
                label: 'Comments',
                color: colors.gold,
              ),
              _metricStat(
                icon: LucideIcons.share2,
                value: '$totalShares',
                label: 'Shares',
                color: AppColors.emerald,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricStat({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: 5),
        Text(
          value,
          style: TextStyle(
            color: context.colors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: context.colors.textMuted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildVideoCard(CreatorVideo video) {
    final colors = context.colors;
    final timeStr = TimeUtils.formatStoryTime(video.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail Preview Container
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 84,
                height: 116,
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Builder(
                      builder: (_) {
                        final thumb = video.effectiveThumbnailUrl;
                        if (thumb.startsWith('http://') ||
                            thumb.startsWith('https://')) {
                          return Image.network(
                            thumb,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _fallbackThumbnail(),
                          );
                        } else if (thumb.isNotEmpty &&
                            (thumb.startsWith('/') || thumb.contains(r':\'))) {
                          return Image.file(
                            File(thumb),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _fallbackThumbnail(),
                          );
                        }
                        return _fallbackThumbnail();
                      },
                    ),
                    // Duration Badge
                    if (video.durationSeconds > 0)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${video.durationSeconds}s',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),

            // Video Info & Metrics
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          video.title.isNotEmpty
                              ? video.title
                              : (video.description.isNotEmpty
                                  ? video.description
                                  : 'Feed Experience'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      // Context Action Menu
                      PopupMenuButton<String>(
                        icon: Icon(LucideIcons.ellipsisVertical,
                            size: 20, color: colors.textMuted),
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (val) {
                          if (val == 'edit') {
                            _showEditDetailsDialog(video);
                          } else if (val == 'visibility') {
                            _showVisibilitySheet(video);
                          } else if (val == 'share') {
                            _shareVideo(video);
                          } else if (val == 'delete') {
                            _confirmDeleteVideo(video);
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(LucideIcons.pencil, size: 18),
                                SizedBox(width: 10),
                                Text('Edit Details'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'visibility',
                            child: Row(
                              children: [
                                Icon(LucideIcons.eye, size: 18),
                                SizedBox(width: 10),
                                Text('Change Visibility'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'share',
                            child: Row(
                              children: [
                                Icon(LucideIcons.share2, size: 18),
                                SizedBox(width: 10),
                                Text('Share Video'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(LucideIcons.trash2,
                                    size: 18, color: Colors.redAccent),
                                SizedBox(width: 10),
                                Text(
                                  'Delete Video',
                                  style: TextStyle(color: Colors.redAccent),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Uploaded $timeStr',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Metrics Chips
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _pillBadge(
                        icon: video.visibility == 'private'
                            ? LucideIcons.lock
                            : (video.visibility == 'followers'
                                ? LucideIcons.users
                                : LucideIcons.globe),
                        value: video.visibility.isEmpty
                            ? 'Public'
                            : (video.visibility[0].toUpperCase() +
                                video.visibility.substring(1)),
                        color: colors.questBlue,
                      ),
                      _pillBadge(
                        icon: LucideIcons.eye,
                        value: '${video.viewCount}',
                        color: colors.questBlue,
                      ),
                      _pillBadge(
                        icon: LucideIcons.heart,
                        value: '${video.likeCount}',
                        color: Colors.redAccent,
                      ),
                      _pillBadge(
                        icon: LucideIcons.messageCircle,
                        value: '${video.commentCount}',
                        color: colors.gold,
                      ),
                      _pillBadge(
                        icon: LucideIcons.share2,
                        value: '${video.shareCount}',
                        color: AppColors.emerald,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillBadge({
    required IconData icon,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3.5),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackThumbnail() {
    return Container(
      color: const Color(0xFF1E293B),
      child: const Center(
        child: Icon(
          LucideIcons.circlePlay,
          color: Colors.white54,
          size: 32,
        ),
      ),
    );
  }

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
    );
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
