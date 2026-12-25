import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/stories/data/story_cache_manager.dart';

enum MyStatusUploadState { uploaded, uploading, failed }

class MyStatusItem {
  final String id;
  final String? thumbnailUrl;
  final String? localMediaPath;
  final String? textPreview;
  final Color? backgroundColor;
  final String postedTimeLabel;
  final int viewCount;
  final MyStatusUploadState uploadState;

  const MyStatusItem({
    required this.id,
    this.thumbnailUrl,
    this.localMediaPath,
    this.textPreview,
    this.backgroundColor,
    required this.postedTimeLabel,
    required this.viewCount,
    this.uploadState = MyStatusUploadState.uploaded,
  });
}

/// WhatsApp-style "My Status" entry row with the exact tap-split behavior:
/// - Tapping the `+` badge / avatar ALWAYS opens the Creator.
/// - Tapping the row body / trailing overflow opens [MyStatusListScreen] when
///   active statuses exist, otherwise opens the Creator.
class MyStatusEntryTile extends StatelessWidget {
  final List<MyStatusItem> myStatuses;
  final String userName;
  final String? userAvatarUrl;
  final VoidCallback onOpenCreator;
  final VoidCallback onOpenMyStatusList;

  const MyStatusEntryTile({
    super.key,
    required this.myStatuses,
    this.userName = 'My story',
    this.userAvatarUrl,
    required this.onOpenCreator,
    required this.onOpenMyStatusList,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasStatuses = myStatuses.isNotEmpty;
    final latest = hasStatuses ? myStatuses.last : null;

    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          if (hasStatuses) {
            onOpenMyStatusList();
          } else {
            onOpenCreator();
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onOpenCreator();
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2.2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: hasStatuses
                            ? Border.all(color: colors.questBlue, width: 2)
                            : null,
                      ),
                      child: AppAvatar(
                        name: userName,
                        avatarUrl: userAvatarUrl,
                        radius: 24,
                        fontSize: 16,
                      ),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colors.questBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.surface, width: 2),
                        ),
                        child: const Icon(
                          LucideIcons.plus,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My story',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasStatuses
                          ? '${myStatuses.length} stor${myStatuses.length > 1 ? 'ies' : 'y'} • ${latest!.postedTimeLabel}'
                          : 'Tap to add a story',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasStatuses)
                IconButton(
                  icon: Icon(
                    LucideIcons.ellipsis,
                    color: colors.textSecondary,
                    size: 20,
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onOpenMyStatusList();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flat, edge-to-edge "My Status" management screen showing all active
/// statuses posted by the current user with view counts, overflow actions,
/// and a dual-FAB stack (Text + Camera).
class MyStatusListScreen extends StatelessWidget {
  final List<MyStatusItem> statuses;
  final ValueChanged<int> onTapViewStatus;
  final ValueChanged<MyStatusItem> onDeleteStatus;
  final ValueChanged<MyStatusItem> onForwardStatus;
  final ValueChanged<MyStatusItem> onShareExternal;
  final VoidCallback onOpenCameraCreator;
  final VoidCallback onOpenTextCreator;
  final VoidCallback? onOpenPrivacySettings;

  const MyStatusListScreen({
    super.key,
    required this.statuses,
    required this.onTapViewStatus,
    required this.onDeleteStatus,
    required this.onForwardStatus,
    required this.onShareExternal,
    required this.onOpenCameraCreator,
    required this.onOpenTextCreator,
    this.onOpenPrivacySettings,
  });

  void _showItemActions(BuildContext context, MyStatusItem item) {
    final colors = context.colors;
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Icon(LucideIcons.forward, color: colors.textPrimary),
              title: Text('Forward',
                  style: TextStyle(color: colors.textPrimary)),
              onTap: () {
                Navigator.pop(sheetCtx);
                onForwardStatus(item);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.share2, color: colors.textPrimary),
              title: Text('Share...',
                  style: TextStyle(color: colors.textPrimary)),
              onTap: () {
                Navigator.pop(sheetCtx);
                onShareExternal(item);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.trash2, color: colors.crimson),
              title: Text('Delete', style: TextStyle(color: colors.crimson)),
              onTap: () {
                Navigator.pop(sheetCtx);
                onDeleteStatus(item);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.5),
          child: FlatHairlineDivider(),
        ),
        title: Text(
          'My story',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: colors.background,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Your stories will disappear after 24 hours.',
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                ),
                if (onOpenPrivacySettings != null)
                  GestureDetector(
                    onTap: onOpenPrivacySettings,
                    child: Text(
                      'Story privacy',
                      style: TextStyle(
                        color: colors.questBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const FlatHairlineDivider(),
          Expanded(
            child: statuses.isEmpty
                ? Center(
                    child: Text(
                      'No active stories',
                      style: TextStyle(color: colors.textMuted, fontSize: 14),
                    ),
                  )
                : ListView.separated(
                    itemCount: statuses.length,
                    separatorBuilder: (_, _) =>
                        const FlatHairlineDivider(indent: 82),
                    itemBuilder: (context, index) {
                      final item = statuses[index];
                      return Material(
                        color: colors.surface,
                        child: InkWell(
                          onTap: () => onTapViewStatus(index),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                _StatusThumbnail(item: item),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (item.uploadState ==
                                          MyStatusUploadState.uploading)
                                        Text(
                                          'Sending...',
                                          style: TextStyle(
                                            color: colors.textSecondary,
                                            fontSize: 15,
                                          ),
                                        )
                                      else if (item.uploadState ==
                                          MyStatusUploadState.failed)
                                        Text(
                                          "Couldn't send • Tap to retry",
                                          style: TextStyle(
                                            color: colors.crimson,
                                            fontSize: 14.5,
                                          ),
                                        )
                                      else
                                        Text(
                                          '${item.viewCount} view${item.viewCount == 1 ? '' : 's'}',
                                          style: TextStyle(
                                            color: colors.textPrimary,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.postedTimeLabel,
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'More options',
                                  icon: Icon(
                                    LucideIcons.ellipsisVertical,
                                    color: colors.textSecondary,
                                    size: 19,
                                  ),
                                  onPressed: () =>
                                      _showItemActions(context, item),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            elevation: 0,
            heroTag: 'text_status_fab',
            backgroundColor: colors.surface,
            onPressed: onOpenTextCreator,
            child: Icon(LucideIcons.pencil, color: colors.textPrimary, size: 18),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            elevation: 0,
            heroTag: 'camera_status_fab',
            backgroundColor: colors.questBlue,
            onPressed: onOpenCameraCreator,
            child: const Icon(LucideIcons.camera, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _StatusThumbnail extends StatelessWidget {
  final MyStatusItem item;

  const _StatusThumbnail({required this.item});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasImage = item.thumbnailUrl != null && item.thumbnailUrl!.isNotEmpty;
    final localPath = item.localMediaPath?.trim() ?? '';
    final hasLocalImage = localPath.isNotEmpty && File(localPath).existsSync();
    return ClipOval(
      child: Container(
        width: 52,
        height: 52,
        color: item.backgroundColor ?? colors.background,
        child: hasImage
            ? CachedNetworkImage(
                memCacheWidth: 180,
                imageUrl: item.thumbnailUrl!,
                cacheManager: StoryStorageManager.boundedStoryCache,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Icon(
                  LucideIcons.image,
                  color: colors.textMuted,
                  size: 20,
                ),
              )
            : hasLocalImage
                ? Image.file(
                    File(localPath),
                    fit: BoxFit.cover,
                    cacheWidth: 180,
                    errorBuilder: (_, _, _) => Icon(
                      LucideIcons.image,
                      color: colors.textMuted,
                      size: 20,
                    ),
                  )
                : Center(
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Text(
                    item.textPreview ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 9),
                  ),
                ),
              ),
      ),
    );
  }
}
