import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/features/identity/profile/presentation/widgets/active_upload_banner.dart';
import 'package:quest/features/identity/profile/presentation/widgets/draft_uploads_section.dart';
import 'package:quest/features/interaction/create/data/background_upload_queue.dart';
import 'package:quest/features/interaction/create/data/draft_uploads_provider.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';
import 'package:quest/core/utils/time_utils.dart';

part 'parts/manage_videos_sheets_part.dart';

class ManageVideosScreen extends ConsumerStatefulWidget {
  const ManageVideosScreen({super.key});

  @override
  ConsumerState<ManageVideosScreen> createState() => _ManageVideosScreenState();
}

class _ManageVideosScreenState extends ConsumerState<ManageVideosScreen>
    with _ManageVideosSheetsPart {
  String _selectedFilter = 'All'; // 'All', 'Drafts', 'Most Viewed', 'Most Liked'

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final videosAsync = ref.watch(creatorVideosProvider);
    final drafts = ref.watch(draftUploadsProvider);
    final activeUpload = ref.watch(backgroundUploadQueueProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0.5,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(LucideIcons.arrowLeft, color: colors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Manage Uploads',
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: colors.questBlue,
        foregroundColor: Colors.white,
        icon: const Icon(LucideIcons.plus, size: 18),
        label: const Text(
          'Upload',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          context.push('/create');
        },
      ),
      body: videosAsync.when(
        loading: () => drafts.isNotEmpty
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  DraftUploadsSection(items: drafts),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              )
            : Center(
                child: CircularProgressIndicator(color: colors.questBlue),
              ),
        error: (err, stack) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (activeUpload.status != UploadJobStatus.idle)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ActiveUploadBanner(
                  state: activeUpload,
                  onDismiss: () => ref
                      .read(backgroundUploadQueueProvider.notifier)
                      .dismiss(),
                ),
              ),
            if (drafts.isNotEmpty) DraftUploadsSection(items: drafts),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.circleAlert, size: 42, color: colors.crimson),
                  const SizedBox(height: 12),
                  Text(
                    "Couldn't load published uploads",
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Check your connection and try again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () =>
                        ref.read(creatorVideosProvider.notifier).refresh(),
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
                    label: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ],
        ),
        data: (videos) {
          if (videos.isEmpty && drafts.isEmpty) {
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

          final effectiveFilter =
              (_selectedFilter == 'Drafts' && drafts.isEmpty)
                  ? 'All'
                  : _selectedFilter;

          // Apply sort
          final sortedVideos = List<CreatorVideo>.from(videos);
          if (effectiveFilter == 'Most Viewed') {
            sortedVideos.sort((a, b) => b.viewCount.compareTo(a.viewCount));
          } else if (effectiveFilter == 'Most Liked') {
            sortedVideos.sort((a, b) => b.likeCount.compareTo(a.likeCount));
          } else {
            sortedVideos.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }

          final showDrafts =
              drafts.isNotEmpty &&
              (effectiveFilter == 'All' || effectiveFilter == 'Drafts');
          final showPublished = effectiveFilter != 'Drafts';

          return RefreshIndicator(
            color: colors.questBlue,
            onRefresh: () => ref.read(creatorVideosProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                if (activeUpload.status != UploadJobStatus.idle) ...[
                  ActiveUploadBanner(
                    state: activeUpload,
                    onDismiss: () => ref
                        .read(backgroundUploadQueueProvider.notifier)
                        .dismiss(),
                  ),
                  const SizedBox(height: 12),
                ],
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
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'All',
                      if (drafts.isNotEmpty) 'Drafts',
                      'Most Viewed',
                      'Most Liked',
                    ].map((filter) {
                      final isSelected = effectiveFilter == filter;
                      final label = filter == 'Drafts'
                          ? 'Drafts (${drafts.length})'
                          : filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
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
                ),
                const SizedBox(height: 14),

                if (showDrafts) DraftUploadsSection(items: drafts),

                // Published Videos List
                if (showPublished)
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            _showEditDetailsDialog(video);
          },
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
                          } else if (val == 'copy') {
                            _copyVideoLink(video);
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
                            value: 'copy',
                            child: Row(
                              children: [
                                Icon(LucideIcons.link, size: 18),
                                SizedBox(width: 10),
                                Text('Copy Link'),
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

}
