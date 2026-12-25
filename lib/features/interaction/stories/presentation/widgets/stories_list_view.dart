import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/core/widgets/story_ring_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/forward_target_sheet.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/my_status_list_screen.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';

/// Flat, edge-to-edge Stories List View rendered inside the new `Stories` tab
/// (left of `All` in Connect -> Chats).
class StoriesListView extends StatelessWidget {
  final List<StoryItem> allStories;
  final String searchQuery;
  final String currentUserName;
  final String? currentUserAvatarUrl;
  final VoidCallback onOpenCreator;

  const StoriesListView({
    super.key,
    required this.allStories,
    this.searchQuery = '',
    this.currentUserName = 'You',
    this.currentUserAvatarUrl,
    required this.onOpenCreator,
  });

  static int _chronological(StoryItem a, StoryItem b) {
    final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return aTime.compareTo(bTime);
  }

  static MyStatusItem _toStatusItem(StoryItem s) {
    String? thumbnailUrl;
    if (s.content?.startsWith('http') == true) {
      thumbnailUrl = s.content;
    } else if (s.videoUrl?.startsWith('http') == true) {
      thumbnailUrl = s.videoUrl;
    } else if (s.muxPlaybackId?.isNotEmpty == true) {
      thumbnailUrl =
          'https://image.mux.com/${s.muxPlaybackId}/thumbnail.webp?time=0&width=200';
    }
    return MyStatusItem(
      id: s.id,
      thumbnailUrl: thumbnailUrl,
      localMediaPath: s.localMediaPath,
      textPreview: s.caption,
      postedTimeLabel: TimeUtils.formatStoryTime(s.createdAt),
      viewCount: s.viewsCount,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final q = searchQuery.trim().toLowerCase();
    final cutoff = DateTime.now().subtract(const Duration(hours: 24));
    final orderedStories = allStories
        .where((s) => s.createdAt == null || s.createdAt!.isAfter(cutoff))
        .toList()
      ..sort(_chronological);

    final myStories = orderedStories.where((s) => s.isMe).toList();
    final otherGroups = <String, List<StoryItem>>{};
    for (final s in orderedStories) {
      if (s.isMe) continue;
      if (q.isNotEmpty && !s.authorName.toLowerCase().contains(q)) continue;
      final key = (s.authorId != null && s.authorId!.isNotEmpty)
          ? s.authorId!
          : s.authorName.toLowerCase();
      otherGroups.putIfAbsent(key, () => []).add(s);
    }

    final recent = <List<StoryItem>>[];
    final viewed = <List<StoryItem>>[];
    for (final group in otherGroups.values) {
      final hasUnseen = group.any((s) => !s.isSeen);
      if (hasUnseen) {
        recent.add(group);
      } else {
        viewed.add(group);
      }
    }

    final myStatusItems = myStories.map(_toStatusItem).toList();

    void openMyStatusList() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (consumerCtx, ref, _) {
              final liveStories = (ref.watch(storiesProvider).value ??
                      const <StoryItem>[])
                  .where((s) => s.isMe)
                  .toList()
                ..sort(_chronological);
              final liveItems = liveStories.map(_toStatusItem).toList();
              return MyStatusListScreen(
                statuses: liveItems,
                onTapViewStatus: (index) {
                  Navigator.of(consumerCtx).push(
                    MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => StoryViewerModalV2(
                        customStories: liveStories,
                        initialIndex: index,
                      ),
                    ),
                  );
                },
                onDeleteStatus: (item) {
                  HapticFeedback.mediumImpact();
                  ref.read(storiesProvider.notifier).deleteStory(item.id);
                  if (consumerCtx.mounted) {
                    ScaffoldMessenger.of(consumerCtx).showSnackBar(
                      const SnackBar(content: Text('Story deleted')),
                    );
                  }
                },
                onForwardStatus: (item) {
                  final story = liveStories
                      .where((s) => s.id == item.id)
                      .firstOrNull;
                  final isImageStory =
                      story?.mediaType == StoryMediaType.image &&
                      (story?.content?.startsWith('http') ?? false);
                  ForwardTargetSheet.show(
                    consumerCtx,
                    messages: [
                      ChatMessage(
                        id: 'story_${item.id}',
                        text: (item.textPreview?.trim().isNotEmpty ?? false)
                            ? item.textPreview!.trim()
                            : 'Story',
                        isMe: true,
                        time: TimeUtils.formatStoryTime(story?.createdAt),
                        type: isImageStory
                            ? MessageType.image
                            : MessageType.text,
                        mediaUrl: isImageStory ? story?.content : null,
                        linkTargetRoute: 'https://qwst.run/story/${item.id}',
                      ),
                    ],
                  );
                },
                onShareExternal: (item) {
                  InAppShareSheet.show(
                    context: consumerCtx,
                    title: '$currentUserName\'s Story',
                    subtitle: (item.textPreview?.trim().isNotEmpty ?? false)
                        ? item.textPreview!.trim()
                        : 'Shared a story',
                    thumbnailUrl: item.thumbnailUrl,
                    shareUrl: 'https://qwst.run/story/${item.id}',
                    authorName: currentUserName,
                    authorAvatarUrl: currentUserAvatarUrl,
                  );
                },
                onOpenCameraCreator: onOpenCreator,
                onOpenTextCreator: onOpenCreator,
              );
            },
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        MyStatusEntryTile(
          myStatuses: myStatusItems,
          userName: currentUserName,
          userAvatarUrl: currentUserAvatarUrl,
          onOpenCreator: onOpenCreator,
          onOpenMyStatusList: openMyStatusList,
        ),
        const FlatSectionBand(height: 10),
        if (recent.isNotEmpty) ...[
          const FlatSectionHeader('Recent updates'),
          for (var i = 0; i < recent.length; i++) ...[
            _StoryAuthorTile(stories: recent[i], hasUnseen: true),
            if (i < recent.length - 1) const FlatHairlineDivider(indent: 76),
          ],
        ],
        if (viewed.isNotEmpty) ...[
          if (recent.isNotEmpty) const FlatSectionBand(height: 10),
          FlatSectionHeader('Viewed updates', color: colors.textMuted),
          for (var i = 0; i < viewed.length; i++) ...[
            _StoryAuthorTile(stories: viewed[i], hasUnseen: false),
            if (i < viewed.length - 1) const FlatHairlineDivider(indent: 76),
          ],
        ],
        if (recent.isEmpty && viewed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
            child: Column(
              children: [
                Icon(
                  LucideIcons.circleDashed,
                  size: 36,
                  color: colors.textMuted.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 10),
                Text(
                  q.isEmpty
                      ? 'No story updates from friends yet'
                      : 'No matching stories',
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StoryAuthorTile extends StatelessWidget {
  final List<StoryItem> stories;
  final bool hasUnseen;

  const _StoryAuthorTile({required this.stories, required this.hasUnseen});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final latest = stories.last;
    final firstUnseenIdx = stories.indexWhere((s) => !s.isSeen);
    final resumeIndex = firstUnseenIdx >= 0 ? firstUnseenIdx : 0;
    final seenStates = stories.map((s) => s.isSeen).toList(growable: false);
    final latestUnseen = firstUnseenIdx >= 0
        ? stories.lastWhere((s) => !s.isSeen)
        : null;
    String? unviewedThumbUrl;
    if (latestUnseen != null) {
      if (latestUnseen.mediaType == StoryMediaType.image &&
          (latestUnseen.content?.startsWith('http') ?? false)) {
        unviewedThumbUrl = latestUnseen.content;
      } else if (latestUnseen.muxPlaybackId?.isNotEmpty == true) {
        unviewedThumbUrl =
            'https://image.mux.com/${latestUnseen.muxPlaybackId}/thumbnail.webp?time=0&width=200';
      }
    }

    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => StoryViewerModalV2(
                customStories: stories,
                initialIndex: resumeIndex,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              StoryRingAvatar(
                name: latest.authorName,
                avatarUrl: latest.authorAvatar,
                radius: 24,
                fontSize: 16,
                mode: StoryRingMode.segmented,
                seenStates: seenStates,
                unviewedThumbnailUrl: unviewedThumbUrl,
                unviewedLocalThumbnailPath: latestUnseen?.localMediaPath,
                hideRingWhenAllSeen: false,
                strokeWidth: 2.3,
                gapWidth: 2.4,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      latest.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      TimeUtils.formatStoryTime(latest.createdAt),
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (stories.length > 1)
                Text(
                  '${stories.length}',
                  style: TextStyle(
                    color: hasUnseen ? colors.questBlue : colors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
