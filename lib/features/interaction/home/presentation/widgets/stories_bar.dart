import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';

import 'package:quest/features/interaction/stories/presentation/widgets/story_viewer_modal_v2.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/my_status_modal.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class StoriesBar extends ConsumerWidget {
  final bool isCompact;

  const StoriesBar({super.key, this.isCompact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storiesAsync = ref.watch(storiesProvider);
    final currentUser = ref.watch(userProvider).value;
    final allStories = storiesAsync.value ?? [];

    final myStories = allStories
        .where((s) => s.isMe)
        .toList();
    final otherStories = allStories
        .where((s) => !s.isMe)
        .toList();

    // Group other stories by author so a user only appears once in the circles
    final List<StoryItem> groupedOtherStories = [];
    final seenAuthors = <String>{};
    for (var s in otherStories) {
      final authorKey = (s.authorId != null && s.authorId!.isNotEmpty)
          ? s.authorId!
          : s.authorName;
      if (!seenAuthors.contains(authorKey)) {
        groupedOtherStories.add(s);
        seenAuthors.add(authorKey);
      }
    }
    
    final hasMyStories = myStories.isNotEmpty;

    final double barHeight = isCompact ? 40 : 116;
    final double avatarSize = isCompact ? 34 : 72;
    final double avatarRadius = isCompact ? 16 : 35;
    final double ringPadding = isCompact ? 1.5 : 2.5;
    final double itemGap = isCompact ? 8 : 14;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      height: barHeight,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: groupedOtherStories.length + 1,
        separatorBuilder: (_, _) => SizedBox(width: itemGap),
        itemBuilder: (context, index) {
          if (index == 0) {
            // "My Story" button: tap opens full-screen story viewer; long press opens status details
            return GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                if (hasMyStories) {
                  StoryViewerModalV2.show(
                    context,
                    customStories: myStories,
                    initialIndex: 0,
                  );
                } else {
                  context.push('/create');
                }
              },
              onLongPress: () {
                if (hasMyStories) {
                  HapticFeedback.mediumImpact();
                  MyStatusModal.show(context, myStories: myStories);
                }
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        width: avatarSize,
                        height: avatarSize,
                        padding: EdgeInsets.all(ringPadding),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: hasMyStories
                                ? context.colors.questBlue
                                : context.colors.border,
                            width: isCompact ? 1.5 : (hasMyStories ? 2.5 : 2.0),
                          ),
                          boxShadow: hasMyStories && !isCompact
                              ? [
                                  BoxShadow(
                                    color: context.colors.questBlue.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.colors.surface,
                            shape: BoxShape.circle,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Center(
                            child: hasMyStories
                                ? _buildMyStoryAvatar(myStories.first, context, currentUser?.name, radius: avatarRadius)
                                : AppAvatar(
                                    name: currentUser?.name ?? 'You',
                                    avatarUrl: currentUser?.avatarUrl,
                                    radius: avatarRadius,
                                  ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: EdgeInsets.all(isCompact ? 1 : 2),
                          decoration: BoxDecoration(
                            color: context.colors.questBlue,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: context.colors.background,
                              width: isCompact ? 1.2 : 2,
                            ),
                          ),
                          child: Icon(
                            hasMyStories ? LucideIcons.camera : LucideIcons.plus,
                            color: Colors.white,
                            size: isCompact ? 8 : (hasMyStories ? 13 : 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!isCompact) ...[
                    const SizedBox(height: 6),
                    Text(
                      'My Story',
                      style: TextStyle(
                        color: hasMyStories
                            ? context.colors.questBlue
                            : context.colors.textSecondary,
                        fontSize: 11,
                        fontWeight: hasMyStories
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }

          final story = groupedOtherStories[index - 1];
          final hasSeen = story.isSeen;

          return GestureDetector(
            onTap: () {
              final firstStoryIndex = otherStories.indexOf(story);
              StoryViewerModalV2.show(
                context,
                customStories: otherStories, // Pass all flat stories
                initialIndex: firstStoryIndex,
              );
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: avatarSize,
                  height: avatarSize,
                  padding: EdgeInsets.all(ringPadding),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasSeen
                        ? null
                        : LinearGradient(
                            colors: [
                              story.ringColor,
                              context.colors.auroraPurple,
                              context.colors.questBlue,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    border: hasSeen
                        ? Border.all(color: context.colors.border, width: isCompact ? 1.5 : 2)
                        : null,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: context.colors.background,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child:
                        story.authorAvatar != null &&
                            story.authorAvatar!.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: story.authorAvatar!,
                            fit: BoxFit.cover,
                            memCacheWidth: 160,
                            maxWidthDiskCache: 240,
                            errorWidget: (context, url, error) =>
                                _buildFallbackIcon(story, context, radius: avatarRadius),
                          )
                        : _buildFallbackIcon(story, context, radius: avatarRadius),
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 74,
                    child: Text(
                      story.authorName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasSeen ? context.colors.textMuted : Colors.white,
                        fontSize: 11,
                        fontWeight: hasSeen ? FontWeight.normal : FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFallbackIcon(StoryItem story, BuildContext context, {double radius = 35}) {
    return AppAvatar(
      name: story.authorName,
      avatarUrl: story.authorAvatar,
      radius: radius,
    );
  }

  Widget _buildMyStoryAvatar(StoryItem story, BuildContext context, String? currentUserName, {double radius = 35}) {
    final effectiveName = currentUserName ?? story.authorName;
    if (story.muxPlaybackId != null && story.muxPlaybackId!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: 'https://image.mux.com/${story.muxPlaybackId}/thumbnail.jpg?width=240',
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        memCacheWidth: 160,
        maxWidthDiskCache: 240,
        errorWidget: (_, _, _) => AppAvatar(name: effectiveName, radius: radius),
      );
    } else if (story.content != null && story.content!.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: story.content!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        memCacheWidth: 160,
        maxWidthDiskCache: 240,
        errorWidget: (_, _, _) => AppAvatar(name: effectiveName, radius: radius),
      );
    } else if (story.authorAvatar != null && story.authorAvatar!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: story.authorAvatar!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        memCacheWidth: 160,
        maxWidthDiskCache: 240,
        errorWidget: (_, _, _) => AppAvatar(name: effectiveName, radius: radius),
      );
    }
    return AppAvatar(name: effectiveName, radius: radius);
  }
}
