import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';
import 'package:quest/core/video/presentation/video_feed.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';
import 'package:quest/core/widgets/media_overlay_layer.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';
import 'package:quest/features/interaction/comments/presentation/widgets/comment_bottom_sheet.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/features/interaction/feed/data/feed_repository.dart';
import 'package:quest/features/interaction/feed/presentation/widgets/feed_action_rail.dart';
import 'package:quest/features/interaction/feed/presentation/widgets/feed_creator_overlay.dart';
import 'package:quest/features/interaction/feed/presentation/widgets/feed_options_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FeedScreen extends ConsumerStatefulWidget {
  final int initialIndex;
  final String? initialExperienceId;

  const FeedScreen({
    super.key,
    this.initialIndex = 0,
    this.initialExperienceId,
  });

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  String? _animatingHeartVideoId;

  String? get _currentUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleLike(CreatorVideo video) async {
    HapticFeedback.lightImpact();
    final previousLiked = video.isLiked;
    final previousCount = video.likeCount;
    final nextLiked = !previousLiked;

    // Instant optimistic toggle
    final controller = ref.read(feedControllerProvider);
    controller.toggleLike(video.id);

    try {
      await ref
          .read(feedRepositoryProvider)
          .likeVideo(video.id, liked: nextLiked);
    } catch (e) {
      debugPrint('[FeedScreen] like error: $e');
      // Roll back optimistic state and notify inline
      controller.setLikeState(
        video.id,
        isLiked: previousLiked,
        likeCount: previousCount,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update like. Please try again.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _handleDoubleTapLike(CreatorVideo video) {
    if (!video.isLiked) {
      _handleLike(video);
    }
    HapticFeedback.mediumImpact();
    setState(() => _animatingHeartVideoId = video.id);
    Future.delayed(const Duration(milliseconds: 650), () {
      if (mounted && _animatingHeartVideoId == video.id) {
        setState(() => _animatingHeartVideoId = null);
      }
    });
  }

  void _openProfile(CreatorVideo video) {
    if (video.creatorId.isEmpty) return;
    if (video.creatorId == _currentUserId) {
      context.push('/profile');
    } else {
      context.push('/profile/${video.creatorId}');
    }
  }

  void _messageCreator(CreatorVideo video) {
    if (video.creatorId.isEmpty) return;
    final displayName = Uri.encodeComponent(
      video.creatorUsername ?? 'Explorer',
    );
    context.push('/connect/dm/${video.creatorId}?name=$displayName');
  }

  void _handleComment(CreatorVideo video) {
    CommentBottomSheet.show(
      context,
      target: CommentTarget.video(
        id: video.id,
        creatorId: video.creatorId,
        initialCount: video.commentCount,
      ),
      onCountDelta: (delta) {
        ref
            .read(feedControllerProvider)
            .applyCommentCountDelta(video.id, delta);
      },
    );
  }

  bool _isImageOrGifUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase().split('?').first;
    return lower.contains('/image/upload/') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  void _showShareSheet(CreatorVideo video) {
    final resolvedThumb = MuxStreamUrlOptimizer.deriveThumbnailUrl(
      explicitThumbnail: video.thumbnailUrl,
      muxPlaybackId: video.muxPlaybackId,
      videoUrl: video.videoUrl,
    );
    InAppShareSheet.show(
      context: context,
      title: video.title.isNotEmpty
          ? video.title
          : '@${video.creatorUsername ?? "creator"}\'s experience',
      subtitle: video.description,
      thumbnailUrl: resolvedThumb ?? video.thumbnailUrl,
      shareUrl: 'https://qwst.run/experience/${video.id}',
      authorName: video.creatorUsername,
      authorAvatarUrl: video.creatorAvatarUrl,
      onShared: () {
        ref.read(feedControllerProvider).incrementShareCount(video.id);
        ref.read(feedRepositoryProvider).shareVideo(video.id);
      },
    );
  }

  Future<void> _deleteVideo(CreatorVideo video) async {
    final controller = ref.read(feedControllerProvider);
    controller.removeVideo(video.id);
    try {
      await ref.read(feedRepositoryProvider).deleteVideo(video.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Experience deleted')),
        );
      }
    } catch (e) {
      debugPrint('[FeedScreen] deleteVideo error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete experience')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedController = ref.watch(feedControllerProvider);
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(
          color: Colors.white,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      extendBodyBehindAppBar: true,
      body: ValueListenableBuilder<bool>(
        valueListenable: feedController.isInitialLoading,
        builder: (context, isInitialLoading, _) {
          return ValueListenableBuilder<List<CreatorVideo>>(
            valueListenable: feedController.videos,
            builder: (context, videos, _) {
              if (videos.isEmpty) {
                if (isInitialLoading) {
                  return Center(
                    child: CircularProgressIndicator(
                      color: context.colors.questBlue,
                    ),
                  );
                }
                return _FeedEmptyState(
                  onCreate: () {
                    HapticFeedback.lightImpact();
                    context.push('/create');
                  },
                );
              }

              final targetExpId = widget.initialExperienceId?.trim();
              final matchedExpIndex =
                  (targetExpId != null && targetExpId.isNotEmpty)
                      ? videos.indexWhere((v) => v.id == targetExpId)
                      : -1;
              final resolvedInitialIndex = matchedExpIndex >= 0
                  ? matchedExpIndex
                  : widget.initialIndex.clamp(0, videos.length - 1);

              return ValueListenableBuilder<bool>(
                valueListenable: feedController.isLoadingMore,
                builder: (context, isLoadingMore, _) {
                  return VideoFeed<CreatorVideo>(
                    poolProvider: feedVideoPoolProvider,
                    items: videos,
                    initialIndex: resolvedInitialIndex,
                    urlBuilder: (video) {
                      final rawUrl = video.videoUrl;
                      if (_isImageOrGifUrl(rawUrl)) {
                        return null;
                      }
                      if (video.muxPlaybackId != null &&
                          video.muxPlaybackId!.isNotEmpty) {
                        return 'https://stream.mux.com/${video.muxPlaybackId!}.m3u8';
                      }
                      return rawUrl;
                    },
                    thumbnailBuilder: (video) =>
                        MuxStreamUrlOptimizer.deriveThumbnailUrl(
                      explicitThumbnail: video.thumbnailUrl,
                      muxPlaybackId: video.muxPlaybackId,
                      videoUrl: video.videoUrl,
                    ),
                    onDoubleTap: _handleDoubleTapLike,
                    scrollDirection: Axis.vertical,
                    onPageChanged: (index) {
                      feedController.onPageChanged(index);
                      if (index >= 0 && index < videos.length) {
                        ref
                            .read(feedRepositoryProvider)
                            .markVideoSeen(videos[index].id);
                      }
                    },
                    isLoadingMore: isLoadingMore,
                    fallbackBuilder: (context, video, index) {
                      final imageUrl = _isImageOrGifUrl(video.videoUrl)
                          ? video.videoUrl
                          : (_isImageOrGifUrl(video.thumbnailUrl)
                              ? video.thumbnailUrl
                              : null);
                      if (imageUrl != null && imageUrl.isNotEmpty) {
                        return Container(
                          color: Colors.black,
                          child: Center(
                            child: CachedNetworkImage(
                              memCacheWidth: 720,
                              imageUrl: imageUrl,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                              placeholder: (_, _) => const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white54,
                                  strokeWidth: 2,
                                ),
                              ),
                              errorWidget: (_, _, _) => const Center(
                                child: Icon(
                                  LucideIcons.imageOff,
                                  color: Colors.white54,
                                  size: 40,
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      return Container(
                        color: Colors.black,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                LucideIcons.circleAlert,
                                color: Colors.white54,
                                size: 40,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Video unavailable',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white38),
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  ref
                                      .read(feedVideoPoolProvider.notifier)
                                      .onPageChanged(index);
                                },
                                icon: const Icon(LucideIcons.refreshCw,
                                    size: 16),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    overlayBuilder: (context, video, index) {
                      final isOwn = video.creatorId.isNotEmpty &&
                          video.creatorId == _currentUserId;
                      final overlayBottom = bottomSafe + 34.0;

                      return Stack(
                        children: [
                          if (video.overlayItems.isNotEmpty)
                            Positioned.fill(
                              child: MediaOverlayLayer(
                                items: video.overlayItems,
                              ),
                            ),

                          // Bottom readability scrim (never intercepts gestures)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 220 + bottomSafe,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.68),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Double-tap filled heart burst
                          if (_animatingHeartVideoId == video.id)
                            Center(
                              child: IgnorePointer(
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.4, end: 1.25),
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOut,
                                  builder: (context, scale, child) =>
                                      Transform.scale(
                                    scale: scale,
                                    child: child,
                                  ),
                                  child: const Icon(
                                    Icons.favorite_rounded,
                                    color: Colors.redAccent,
                                    size: 96,
                                    shadows: [
                                      Shadow(
                                        blurRadius: 20,
                                        color: Colors.black54,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                          // Bottom-left creator info & caption
                          Positioned(
                            bottom: overlayBottom,
                            left: 16,
                            right: 84,
                            child: FeedCreatorOverlay(
                              video: video,
                              onProfileTap: () => _openProfile(video),
                            ),
                          ),

                          // Bottom-right vertical action rail
                          Positioned(
                            bottom: overlayBottom,
                            right: 12,
                            child: FeedActionRail(
                              video: video,
                              isOwnVideo: isOwn,
                              onProfileTap: () => _openProfile(video),
                              onMessageCreator: isOwn
                                  ? null
                                  : () => _messageCreator(video),
                              onLike: () => _handleLike(video),
                              onComment: () => _handleComment(video),
                              onShare: () => _showShareSheet(video),
                              onMore: () => FeedOptionsSheet.show(
                                context,
                                video: video,
                                isOwnVideo: isOwn,
                                onViewProfile: () => _openProfile(video),
                                onMessageCreator: isOwn
                                    ? null
                                    : () => _messageCreator(video),
                                onDeleteVideo: isOwn
                                    ? () => _deleteVideo(video)
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _FeedEmptyState extends StatelessWidget {
  final VoidCallback onCreate;

  const _FeedEmptyState({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.video,
                size: 48,
                color: colors.questBlue,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Feed is Quiet',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Be the first explorer to capture, link a quest, and broadcast an experience.',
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onCreate,
              icon: const Icon(LucideIcons.plus, size: 20),
              label: const Text(
                'Create Experience',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
