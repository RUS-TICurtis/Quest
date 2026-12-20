import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final q = searchQuery.trim().toLowerCase();

    final myStories = allStories.where((s) => s.isMe).toList();
    final otherGroups = <String, List<StoryItem>>{};
    for (final s in allStories) {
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

    final myStatusItems = myStories
        .map(
          (s) => MyStatusItem(
            id: s.id,
            thumbnailUrl: (s.content != null &&
                    (s.content!.startsWith('http://') ||
                        s.content!.startsWith('https://')))
                ? s.content
                : (s.videoUrl != null &&
                        (s.videoUrl!.startsWith('http://') ||
                            s.videoUrl!.startsWith('https://'))
                    ? s.videoUrl
                    : null),
            textPreview: s.caption,
            postedTimeLabel: TimeUtils.formatStoryTime(s.createdAt),
            viewCount: s.viewsCount,
          ),
        )
        .toList();

    void openMyStatusList() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MyStatusListScreen(
            statuses: myStatusItems,
            onTapViewStatus: (index) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => StoryViewerModalV2(
                    customStories: myStories,
                    initialIndex: index,
                  ),
                ),
              );
            },
            onDeleteStatus: (_) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Delete status from viewer')),
              );
            },
            onForwardStatus: (_) => context.push('/connect/new_message'),
            onShareExternal: (_) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Status link copied')),
              );
            },
            onOpenCameraCreator: onOpenCreator,
            onOpenTextCreator: onOpenCreator,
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
                initialIndex: 0,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: hasUnseen ? colors.questBlue : colors.border,
                    width: 2.2,
                  ),
                ),
                child: AppAvatar(
                  name: latest.authorName,
                  avatarUrl: latest.authorAvatar,
                  radius: 24,
                  fontSize: 16,
                ),
              ),
              const SizedBox(width: 14),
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
