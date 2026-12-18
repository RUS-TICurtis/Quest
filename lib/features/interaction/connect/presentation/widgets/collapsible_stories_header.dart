import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/my_status_modal.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';

/// Helper grouping stories by author, sorting unviewed rings to the left and
/// viewed rings to the right while filtering locally hidden authors.
class StoryAuthorGroup {
  final String authorKey;
  final String authorName;
  final String? authorAvatar;
  final List<StoryItem> stories;
  final bool hasUnviewed;

  const StoryAuthorGroup({
    required this.authorKey,
    required this.authorName,
    required this.authorAvatar,
    required this.stories,
    required this.hasUnviewed,
  });

  static List<StoryAuthorGroup> groupOthers(
    List<StoryItem> allStories, {
    Set<String> hiddenAuthors = const {},
  }) {
    final map = <String, List<StoryItem>>{};
    for (final s in allStories) {
      if (s.isMe) continue;
      final key = (s.authorId != null && s.authorId!.isNotEmpty)
          ? s.authorId!
          : s.authorName;
      if (hiddenAuthors.contains(key)) continue;
      map.putIfAbsent(key, () => []).add(s);
    }

    final groups = map.entries.map((e) {
      final list = e.value;
      return StoryAuthorGroup(
        authorKey: e.key,
        authorName: list.first.authorName,
        authorAvatar: list.first.authorAvatar,
        stories: list,
        hasUnviewed: list.any((s) => !s.isSeen),
      );
    }).toList();

    // Unviewed authors first, viewed authors sorted cleanly to the right.
    groups.sort((a, b) {
      if (a.hasUnviewed && !b.hasUnviewed) return -1;
      if (!a.hasUnviewed && b.hasUnviewed) return 1;
      return 0;
    });
    return groups;
  }
}

/// Minimalist, borderless overlapping circular avatar stack shown in the
/// Connect AppBar. Stories stay collapsed by default and expand cleanly when
/// tapped or pulled down.
class CollapsedStoriesMiniStack extends ConsumerWidget {
  final bool isExpanded;
  final VoidCallback onTapToggle;

  const CollapsedStoriesMiniStack({
    super.key,
    this.isExpanded = false,
    required this.onTapToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allStories = ref.watch(storiesProvider).value ?? const <StoryItem>[];
    final currentUser = ref.watch(userProvider).value;
    final hidden = _readHiddenAuthors(ref);
    final groups = StoryAuthorGroup.groupOthers(
      allStories,
      hiddenAuthors: hidden,
    );
    final unviewed = groups.where((g) => g.hasUnviewed).take(3).toList();
    final preview = unviewed.isNotEmpty ? unviewed : groups.take(3).toList();

    final colors = context.colors;
    const double avatarSize = 26;
    const double overlapStep = 17;

    // Fallback: when no friend stories exist yet, show a clean single avatar
    // ring so the user can still tap to expand My Story +.
    if (preview.isEmpty) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTapToggle();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: avatarSize,
                height: avatarSize,
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isExpanded
                        ? colors.questBlue
                        : colors.textMuted.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: ClipOval(
                  child: AppAvatar(
                    name: currentUser?.name ?? 'You',
                    avatarUrl: currentUser?.avatarUrl,
                    radius: 11,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: isExpanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  LucideIcons.chevronDown,
                  size: 13,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final totalWidth = avatarSize + (preview.length - 1) * overlapStep;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTapToggle();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: totalWidth,
              height: avatarSize,
              child: Stack(
                children: List.generate(preview.length, (i) {
                  final g = preview[i];
                  return Positioned(
                    left: i * overlapStep,
                    child: Container(
                      width: avatarSize,
                      height: avatarSize,
                      padding: const EdgeInsets.all(1.6),
                      decoration: BoxDecoration(
                        color: colors.background,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: g.hasUnviewed
                              ? colors.questBlue
                              : colors.textMuted.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: AppAvatar(
                          name: g.authorName,
                          avatarUrl: g.authorAvatar,
                          radius: 10.5,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: isExpanded ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                LucideIcons.chevronDown,
                size: 13,
                color: colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean circular-avatar Stories shelf with thin solid Quest Blue rings
/// (no segmented gaps), hidden by default until tapped or pulled down.
class TelegramStoriesShelf extends ConsumerStatefulWidget {
  final bool expanded;

  const TelegramStoriesShelf({
    super.key,
    required this.expanded,
  });

  @override
  ConsumerState<TelegramStoriesShelf> createState() =>
      _TelegramStoriesShelfState();
}

class _TelegramStoriesShelfState extends ConsumerState<TelegramStoriesShelf> {
  static const String _hiddenKey = 'quest_hidden_story_authors';

  Set<String> _hiddenAuthors = {};

  @override
  void initState() {
    super.initState();
    _hiddenAuthors = _readHiddenAuthors(ref);
  }

  Future<void> _hideAuthor(StoryAuthorGroup group) async {
    final prefs = ref.read(localStorageServiceProvider);
    final updated = {..._hiddenAuthors, group.authorKey};
    await prefs.setString(_hiddenKey, updated.join(','));
    if (mounted) {
      setState(() => _hiddenAuthors = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Hid stories from ${group.authorName}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final allStories = ref.watch(storiesProvider).value ?? const <StoryItem>[];
    final currentUser = ref.watch(userProvider).value;
    final myStories = allStories.where((s) => s.isMe).toList();
    final otherGroups = StoryAuthorGroup.groupOthers(
      allStories,
      hiddenAuthors: _hiddenAuthors,
    );

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: widget.expanded
          ? SizedBox(
              height: 78,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                scrollDirection: Axis.horizontal,
                itemCount: otherGroups.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _buildMyStoryTile(
                      context,
                      colors,
                      currentUser,
                      myStories,
                    );
                  }
                  final group = otherGroups[index - 1];
                  return _buildAuthorTile(context, colors, group);
                },
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _buildMyStoryTile(
    BuildContext context,
    AppColorsExtension colors,
    UserState? currentUser,
    List<StoryItem> myStories,
  ) {
    final hasMy = myStories.isNotEmpty;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        if (hasMy) {
          StoryViewerModalV2.show(
            context,
            customStories: myStories,
            initialIndex: 0,
          );
        } else {
          context.push('/create');
        }
      },
      onLongPress: hasMy
          ? () {
              HapticFeedback.mediumImpact();
              MyStatusModal.show(context, myStories: myStories);
            }
          : null,
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: hasMy
                          ? colors.questBlue
                          : colors.textMuted.withValues(alpha: 0.30),
                      width: hasMy ? 1.8 : 1.0,
                    ),
                  ),
                  child: AppAvatar(
                    name: currentUser?.name ?? 'You',
                    avatarUrl: currentUser?.avatarUrl,
                    radius: 23,
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: colors.questBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.background, width: 1.8),
                    ),
                    child: Icon(
                      hasMy ? LucideIcons.camera : LucideIcons.plus,
                      size: 10.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'My Story',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorTile(
    BuildContext context,
    AppColorsExtension colors,
    StoryAuthorGroup group,
  ) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        StoryViewerModalV2.show(
          context,
          customStories: group.stories,
          initialIndex: 0,
        );
      },
      onLongPress: () {
        HapticFeedback.mediumImpact();
        showModalBottomSheet<void>(
          context: context,
          backgroundColor: colors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          builder: (ctx) => SafeArea(
            child: ListTile(
              leading: Icon(LucideIcons.eyeOff, color: colors.textSecondary),
              title: Text(
                'Hide stories from ${group.authorName}',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _hideAuthor(group);
              },
            ),
          ),
        );
      },
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(2.2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: group.hasUnviewed
                      ? colors.questBlue
                      : colors.textMuted.withValues(alpha: 0.30),
                  width: group.hasUnviewed ? 1.8 : 1.0,
                ),
              ),
              child: AppAvatar(
                name: group.authorName,
                avatarUrl: group.authorAvatar,
                radius: 23,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              group.authorName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: group.hasUnviewed
                    ? colors.textPrimary
                    : colors.textMuted,
                fontSize: 10.5,
                fontWeight:
                    group.hasUnviewed ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Set<String> _readHiddenAuthors(WidgetRef ref) {
  try {
    final raw = ref
        .read(localStorageServiceProvider)
        .getString('quest_hidden_story_authors');
    if (raw == null || raw.isEmpty) return {};
    return raw.split(',').where((e) => e.isNotEmpty).toSet();
  } catch (_) {
    return {};
  }
}
