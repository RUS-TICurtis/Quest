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
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/core/widgets/expandable_caption.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/media_overlay_layer.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/home/presentation/widgets/story_stream_video_player.dart';
import 'package:quest/features/interaction/stories/data/story_prefetch_service.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';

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
  int _currentUserIndex = 0;
  int _currentStoryIndex = 0;
  bool _isChromeHidden = false;

  @override
  void initState() {
    super.initState();
    final allStories = widget.customStories ?? ref.read(sp.storiesProvider).value ?? [];

    // Group stories by author
    final Map<String, _UserStoryGroup> grouped = {};
    for (var story in allStories) {
      if (!grouped.containsKey(story.authorName)) {
        grouped[story.authorName] = _UserStoryGroup(
          authorId: story.authorId,
          authorName: story.authorName,
          authorAvatar: story.authorAvatar,
          stories: [],
        );
      }
      grouped[story.authorName]!.stories.add(story);
    }

    _userGroups = grouped.values.toList();
    _storyControllers = List.generate(_userGroups.length, (_) => StoryController());
    _storyItemsByGroup = List.generate(
      _userGroups.length,
      (i) => _buildStoryItems(_userGroups[i], i),
    );

    // Find which user group contains the initial story
    if (widget.initialIndex > 0 && widget.initialIndex < allStories.length) {
      final targetStory = allStories[widget.initialIndex];
      _currentUserIndex = _userGroups.indexWhere((g) => g.authorName == targetStory.authorName);
      if (_currentUserIndex == -1) _currentUserIndex = 0;
      
      _currentStoryIndex = _userGroups[_currentUserIndex].stories.indexWhere((s) => s.id == targetStory.id);
      if (_currentStoryIndex == -1) _currentStoryIndex = 0;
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
    if (_currentUserIndex < _userGroups.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      Navigator.pop(context);
    }
  }

  List<sv.StoryItem> _buildStoryItems(_UserStoryGroup group, int groupIndex) {
    final controller = _storyControllers[groupIndex];
    return group.stories.map((s) {
      final hasLocalCopy = s.localMediaPath != null &&
          s.localMediaPath!.isNotEmpty &&
          File(s.localMediaPath!).existsSync();
      final rawMedia = hasLocalCopy
          ? s.localMediaPath!
          : (s.videoUrl ?? s.content ?? '');
      final hasPlaybackId =
          s.muxPlaybackId != null && s.muxPlaybackId!.isNotEmpty;
      final isLocal = rawMedia.isNotEmpty &&
          (!rawMedia.startsWith('http://') && !rawMedia.startsWith('https://'));

      switch (s.mediaType) {
        case sp.StoryMediaType.video:
        case sp.StoryMediaType.audio:
          if (isLocal) {
            return sv.StoryItem(
              _StoryLocalVideoPlayer(
                key: ValueKey(s.id),
                filePath: rawMedia,
                controller: controller,
              ),
              duration: s.resolvedDuration,
            );
          }

          final url = hasPlaybackId
              ? 'https://stream.mux.com/${s.muxPlaybackId!}.m3u8'
              : rawMedia;
          final thumbnailUrl = MuxStreamUrlOptimizer.deriveThumbnailUrl(
            muxPlaybackId: s.muxPlaybackId,
            videoUrl: s.videoUrl ?? s.content,
          );

          return sv.StoryItem(
            StoryStreamVideoPlayer(
              key: ValueKey(s.id),
              streamUrl: url,
              thumbnailUrl: thumbnailUrl,
              controller: controller,
            ),
            duration: s.resolvedDuration,
          );

        case sp.StoryMediaType.image:
          if (isLocal) {
            return sv.StoryItem.localImage(
              key: ValueKey(s.id),
              filePath: rawMedia,
              controller: controller,
              duration: s.resolvedDuration,
            );
          }
          return sv.StoryItem.pageImage(
            key: ValueKey(s.id),
            url: rawMedia,
            controller: controller,
            duration: s.resolvedDuration,
          );

        case sp.StoryMediaType.text:
          return sv.StoryItem.text(
            key: ValueKey(s.id),
            title: s.caption.isNotEmpty ? s.caption : 'No content',
            backgroundColor: (s.gradient != null && s.gradient!.isNotEmpty)
                ? s.gradient!.first
                : s.ringColor,
            duration: s.resolvedDuration,
          );
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_userGroups.isEmpty) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: Colors.black,
      body: StoryCubePageView(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _currentUserIndex = index;
            _currentStoryIndex = 0;
            _isChromeHidden = false;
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
                _showStoryReplySheet(context, group, currentAppStory);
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
                            _showStoryReplySheet(context, group, currentAppStory);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              'Reply to ${group.authorName}…',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ...['🔥', '❤️', '👏', '🎯'].map((emoji) {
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
                                  await ref.read(chatProvider.notifier).sendMessage(
                                    threadId: roomId,
                                    text: emoji,
                                    replyToSender: '${group.authorName} • Story',
                                    replyToText: currentAppStory.caption.isNotEmpty
                                        ? currentAppStory.caption
                                        : 'Story',
                                    mediaUrl: currentAppStory.content,
                                  );
                                }
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Sent $emoji to @${group.authorName}!',
                                    ),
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
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 16),
                              ),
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
    );
  }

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
    );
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

class _StoryLocalVideoPlayer extends StatefulWidget {
  final String filePath;
  final StoryController controller;

  const _StoryLocalVideoPlayer({
    super.key,
    required this.filePath,
    required this.controller,
  });

  @override
  State<_StoryLocalVideoPlayer> createState() => _StoryLocalVideoPlayerState();
}

class _StoryLocalVideoPlayerState extends State<_StoryLocalVideoPlayer> {
  VideoPlayerController? _videoController;
  StreamSubscription<PlaybackState>? _playbackSub;
  bool _isInitialized = false;
  bool _isAutoPaused = true;
  bool _userPaused = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    widget.controller.setExternalClock(true);
    widget.controller.setLoading(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isInitialized) {
        _isAutoPaused = true;
        widget.controller.setExternalClock(true);
        widget.controller.setLoading(true);
      }
    });
    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      final vc = _videoController;
      if (state == PlaybackState.pause) {
        _userPaused = true;
        if (vc != null && _isInitialized) {
          vc.pause();
        }
      } else if (state == PlaybackState.play) {
        _userPaused = false;
        if (vc != null && _isInitialized && !_isAutoPaused) {
          vc.play();
        }
      }
    });
    _initPlayer();
  }

  void _onVideoTick() {
    final vc = _videoController;
    if (vc == null || !mounted || !_isInitialized) return;
    final value = vc.value;
    if (value.duration > Duration.zero) {
      final progress =
          value.position.inMilliseconds / value.duration.inMilliseconds;
      widget.controller.reportMediaProgress(progress);
    }
    if (!_completedNotified &&
        value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(milliseconds: 80) &&
        !value.isPlaying) {
      _completedNotified = true;
      widget.controller.reportMediaProgress(1.0);
      widget.controller.next();
    }
  }

  Future<void> _initPlayer() async {
    try {
      final file = File(widget.filePath);
      if (await file.exists()) {
        final controller = VideoPlayerController.file(file);
        _videoController = controller;
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        await controller.setLooping(false);
        controller.addListener(_onVideoTick);
        _isInitialized = true;
        _isAutoPaused = false;
        widget.controller.setLoading(false);
        if (!_userPaused) {
          await controller.play();
        }
        if (mounted) {
          setState(() {});
        }
      } else {
        _isAutoPaused = true;
        widget.controller.setLoading(true);
      }
    } catch (e) {
      debugPrint('[StoryViewer] Local video init error: $e');
      _isAutoPaused = true;
      if (mounted) {
        widget.controller.setLoading(true);
      }
    }
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _videoController == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: _videoController!.value.aspectRatio,
          child: VideoPlayer(_videoController!),
        ),
      ),
    );
  }
}