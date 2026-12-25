import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/widgets/quest_story_view.dart' as sv;
import 'package:quest/core/widgets/quest_story_view.dart' hide StoryItem;
import 'package:quest/core/widgets/story/story_cube_page_view.dart';
import 'package:quest/core/widgets/story/story_gesture_wrapper.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart' as sp;
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_message_metadata.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/quoted_reference_card.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/core/widgets/expandable_caption.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/media_overlay_layer.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/home/presentation/widgets/story_stream_video_player.dart';
import 'package:quest/features/interaction/stories/data/story_prefetch_service.dart';
import 'package:quest/features/interaction/stories/presentation/widgets/story_desktop_controls.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';

part 'parts/story_viewer_sheets_part.dart';
part 'parts/story_viewer_items_part.dart';
part 'parts/story_local_video_player_part.dart';

class _UserStoryGroup {
  final String? authorId;
  final String authorName;
  final String? authorAvatar;
  final List<sp.StoryItem> stories;

  _UserStoryGroup({
    this.authorId,
    required this.authorName,
    this.authorAvatar,
    required this.stories,
  });
}

class StoryViewerModalV2 extends ConsumerStatefulWidget {
  final int initialIndex;
  final List<sp.StoryItem>? customStories;

  const StoryViewerModalV2({
    super.key,
    this.initialIndex = 0,
    this.customStories,
  });

  static void show(
    BuildContext context, {
    int initialIndex = 0,
    List<sp.StoryItem>? customStories,
  }) {
    HapticFeedback.lightImpact();
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Story Viewer',
      barrierColor: Colors.black.withValues(alpha: 0.92),
      pageBuilder: (context, anim1, anim2) {
        return StoryViewerModalV2(
          initialIndex: initialIndex,
          customStories: customStories,
        );
      },
    );
  }

  @override
  ConsumerState<StoryViewerModalV2> createState() => _StoryViewerModalV2State();
}

class _StoryViewerModalV2State extends ConsumerState<StoryViewerModalV2> {
  late PageController _pageController;
  late List<_UserStoryGroup> _userGroups;
  late List<StoryController> _storyControllers;
  late final List<List<sv.StoryItem>> _storyItemsByGroup;
  late final List<int> _initialStoryIndexByGroup;
  final Set<String> _likedStoryIds = {};
  bool _startedAllSeen = false;
  int _currentUserIndex = 0;
  int _currentStoryIndex = 0;
  bool _isChromeHidden = false;
  bool _isManuallyPaused = false;

  static String _authorKey({String? authorId, required String authorName}) {
    return (authorId != null && authorId.isNotEmpty)
        ? authorId
        : authorName.toLowerCase();
  }

  @override
  void initState() {
    super.initState();
    final allStories = [
      ...(widget.customStories ?? ref.read(sp.storiesProvider).value ?? []),
    ]..sort((a, b) {
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      });

    // Group stories by author identity (stable authorId first, name fallback)
    // and preserve chronological playback order within each author.
    final Map<String, _UserStoryGroup> grouped = {};
    for (final story in allStories) {
      final key = _authorKey(
        authorId: story.authorId,
        authorName: story.authorName,
      );
      grouped.putIfAbsent(
        key,
        () => _UserStoryGroup(
          authorId: story.authorId,
          authorName: story.authorName,
          authorAvatar: story.authorAvatar,
          stories: [],
        ),
      );
      grouped[key]!.stories.add(story);
    }

    _userGroups = grouped.values.toList();
    _storyControllers = List.generate(_userGroups.length, (_) => StoryController());
    _storyItemsByGroup = List.generate(
      _userGroups.length,
      (i) => _buildStoryItemsForGroup(_userGroups[i], i),
    );

    // Find which user group contains the initial story
    if (widget.initialIndex >= 0 && widget.initialIndex < allStories.length) {
      final targetStory = allStories[widget.initialIndex];
      final targetKey = _authorKey(
        authorId: targetStory.authorId,
        authorName: targetStory.authorName,
      );
      _currentUserIndex = _userGroups.indexWhere(
        (g) => _authorKey(authorId: g.authorId, authorName: g.authorName) == targetKey,
      );
      if (_currentUserIndex == -1) _currentUserIndex = 0;

      _currentStoryIndex = _userGroups[_currentUserIndex].stories
          .indexWhere((s) => s.id == targetStory.id);
      if (_currentStoryIndex == -1) _currentStoryIndex = 0;
    }

    _initialStoryIndexByGroup = List<int>.generate(_userGroups.length, (i) {
      if (i == _currentUserIndex) return _currentStoryIndex;
      final firstUnseen =
          _userGroups[i].stories.indexWhere((s) => !s.isSeen);
      return firstUnseen >= 0 ? firstUnseen : 0;
    });
    if (_userGroups.isNotEmpty) {
      _startedAllSeen = _userGroups[_currentUserIndex]
          .stories
          .every((s) => s.isSeen);
    }

    _pageController = PageController(initialPage: _currentUserIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (var controller in _storyControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onStoryComplete() {
    if (_startedAllSeen) {
      Navigator.pop(context);
      return;
    }
    if (_currentUserIndex < _userGroups.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      Navigator.pop(context);
    }
  }

  void _jumpToAuthor(int targetIndex) {
    if (targetIndex < 0 || targetIndex >= _userGroups.length) return;
    _pageController.animateToPage(
      targetIndex,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleManualPause() {
    if (_storyControllers.isEmpty) return;
    final active = _storyControllers[_currentUserIndex];
    if (_isManuallyPaused) {
      active.play();
    } else {
      active.pause();
    }
    setState(() => _isManuallyPaused = !_isManuallyPaused);
  }

  @override
  Widget build(BuildContext context) {
    if (_userGroups.isEmpty) return const SizedBox.shrink();

    final activeController = _storyControllers[_currentUserIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      body: StoryDesktopControls(
        hasPreviousAuthor: _currentUserIndex > 0,
        hasNextAuthor: _currentUserIndex < _userGroups.length - 1,
        onNextSegment: activeController.next,
        onPreviousSegment: activeController.previous,
        onPreviousAuthor: () => _jumpToAuthor(_currentUserIndex - 1),
        onNextAuthor: () => _jumpToAuthor(_currentUserIndex + 1),
        onTogglePlayPause: _toggleManualPause,
        onClose: () => Navigator.pop(context),
        child: StoryCubePageView(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _currentUserIndex = index;
            _currentStoryIndex = 0;
            _isChromeHidden = false;
            _isManuallyPaused = false;
          });
          // Pause all other controllers
          for (int i = 0; i < _storyControllers.length; i++) {
            if (i != index) {
              _storyControllers[i].pause();
            } else {
              _storyControllers[i].play();
            }
          }
        },
        itemCount: _userGroups.length,
        itemBuilder: (context, index) {
          final group = _userGroups[index];
          final storyItems = _storyItemsByGroup[index];
          final controller = _storyControllers[index];
          final currentAppStory = group.stories[
              _currentStoryIndex < group.stories.length
                  ? _currentStoryIndex
                  : 0];

          return StoryGestureWrapper(
            onNext: controller.next,
            onPrevious: controller.previous,
            onPause: controller.pause,
            onResume: controller.play,
            onDismiss: () => Navigator.pop(context),
            onChromeHiddenChanged: (hidden) {
              if (_isChromeHidden != hidden && mounted) {
                setState(() => _isChromeHidden = hidden);
              }
            },
            onSwipeUpReply: () {
              if (!_isStoryOwner(currentAppStory)) {
                _showStoryReplySheet(context, group, currentAppStory, controller);
              } else {
                controller.play();
              }
            },
            overlayChrome: Builder(
              builder: (chromeCtx) {
                final mediaPadding = MediaQuery.paddingOf(chromeCtx);
                final isOwner = _isStoryOwner(currentAppStory);
                return Stack(
                  children: [
                    // Soft top shadowy safe-area scrim (keeps system tray,
                    // progress bar, and story app bar legible over any media)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: mediaPadding.top + 112,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.72),
                                Colors.black.withValues(alpha: 0.34),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.58, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Soft bottom shadowy safe-area scrim (keeps reply bar,
                    // views pill, and system navigation tray legible)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: mediaPadding.bottom + 132,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.74),
                                Colors.black.withValues(alpha: 0.36),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.58, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Top Overlay
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 30.0, left: 16, right: 16),
                        child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(context);
                          if (group.authorId != null && group.authorId!.isNotEmpty) {
                            context.push('/profile/${group.authorId}');
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppAvatar(
                              name: group.authorName,
                              avatarUrl: group.authorAvatar,
                              radius: 18,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  group.authorName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                                  ),
                                ),
                                if (currentAppStory.createdAt != null)
                                  Text(
                                    TimeUtils.formatStoryTime(currentAppStory.createdAt!),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (isOwner)
                        IconButton(
                          icon: const Icon(LucideIcons.trash2, color: Colors.redAccent),
                          tooltip: 'Delete story',
                          onPressed: () {
                            HapticFeedback.heavyImpact();
                            _confirmDeleteStory(context, currentAppStory);
                          },
                        ),
                      IconButton(
                        icon: const Icon(LucideIcons.share2, color: Colors.white),
                        tooltip: 'Share story',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          InAppShareSheet.show(
                            context: context,
                            title: '${group.authorName}\'s Story',
                            subtitle: currentAppStory.caption,
                            shareUrl: 'https://qwst.run/story/${currentAppStory.id}',
                            authorName: group.authorName,
                            authorAvatarUrl: group.authorAvatar,
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(LucideIcons.x, color: Colors.white),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ),
              // Bottom Caption Overlay
              if (currentAppStory.caption.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: mediaPadding.bottom + 84,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ExpandableCaption(
                      text: currentAppStory.caption,
                      textStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                      ),
                    ),
                  ),
                ),

              // Bottom Interaction Bar (Views count for owner, Reactions & Reply for others)
              if (isOwner)
                Positioned(
                  bottom: mediaPadding.bottom + 20,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.eye,
                          color: Colors.white,
                          size: 15,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${currentAppStory.viewsCount} ${currentAppStory.viewsCount == 1 ? "view" : "views"}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Positioned(
                  bottom: mediaPadding.bottom + 20,
                  left: 16,
                  right: 16,
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _showStoryReplySheet(
                              context,
                              group,
                              currentAppStory,
                              controller,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                            ),
                            child: Text(
                              'Reply to ${group.authorName}…',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          setState(() {
                            if (!_likedStoryIds.add(currentAppStory.id)) {
                              _likedStoryIds.remove(currentAppStory.id);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                          ),
                          child: Icon(
                            LucideIcons.heart,
                            size: 17,
                            color: _likedStoryIds.contains(currentAppStory.id)
                                ? const Color(0xFFFF3B5C)
                                : Colors.white,
                          ),
                        ),
                      ),
                      ...['🔥', '👏', '🎯'].map((emoji) {
                        return Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: GestureDetector(
                            onTap: () async {
                              HapticFeedback.lightImpact();
                              final targetId = group.authorId;
                              if (targetId != null && targetId.isNotEmpty) {
                                final roomId = await ref
                                    .read(chatProvider.notifier)
                                    .getOrCreateRoomForUser(targetId);
                                if (roomId.isNotEmpty) {
                                  final meta = _buildStatusQuoteMetadata(
                                    group,
                                    currentAppStory,
                                  );
                                  await ref
                                      .read(chatProvider.notifier)
                                      .sendMessage(
                                        threadId: roomId,
                                        text: emoji,
                                        replyToSender:
                                            '${meta.quotedAuthorName ?? group.authorName} • Status',
                                        replyToText: currentAppStory
                                                .caption.isNotEmpty
                                            ? currentAppStory.caption
                                            : (meta.quotedMediaType == 'video'
                                                ? 'Video'
                                                : 'Photo'),
                                        metadata: meta,
                                      );
                                }
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Sent $emoji to @${group.authorName}!'),
                                    behavior: SnackBarBehavior.floating,
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                              ),
                              child: Text(emoji, style: const TextStyle(fontSize: 16)),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                  ],
                );
              },
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                StoryView(
                  storyItems: storyItems,
                  controller: controller,
                  initialIndex: _initialStoryIndexByGroup[index],
                  handleGestures: false,
                  hideChrome: _isChromeHidden,
                  onStoryShow: (s, pos) {
                    final idx = storyItems.indexOf(s);
                    if (idx != -1 && mounted) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        if (_currentStoryIndex != idx) {
                          setState(() {
                            _currentStoryIndex = idx;
                          });
                        }
                        if (idx < group.stories.length) {
                          final nextGroupStories =
                              index + 1 < _userGroups.length
                                  ? _userGroups[index + 1].stories
                                  : const <sp.StoryItem>[];
                          unawaited(
                            ref
                                .read(storyPrefetchServiceProvider)
                                .prefetchLookahead(
                                  currentAuthorStories: group.stories,
                                  currentIndex: idx,
                                  nextAuthorStories: nextGroupStories,
                                ),
                          );
                        }
                      });
                    }
                  },
                  onStorySeenThreshold: (s, idx) {
                    if (idx >= 0 && idx < group.stories.length) {
                      ref
                          .read(sp.storiesProvider.notifier)
                          .markAsSeen(group.stories[idx].id);
                    }
                  },
                  onComplete: _onStoryComplete,
                ),
                if (currentAppStory.overlayItems.isNotEmpty)
                  Positioned.fill(
                    child:
                        MediaOverlayLayer(items: currentAppStory.overlayItems),
                  ),
              ],
            ),
          );
        },
        ),
      ),
    );
  }
}

