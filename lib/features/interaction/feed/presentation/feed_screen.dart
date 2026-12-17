import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/video/presentation/video_feed.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/features/interaction/feed/data/feed_repository.dart';
import 'package:quest/core/widgets/expandable_caption.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/feed/presentation/widgets/comments_sheet.dart';
import 'package:quest/core/widgets/in_app_share_sheet.dart';

class FeedScreen extends ConsumerStatefulWidget {
  final int initialIndex;

  const FeedScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  String? _animatingHeartVideoId;

  Future<void> _handleLike(CreatorVideo video) async {
    HapticFeedback.lightImpact();
    // Instant optimistic toggle
    ref.read(feedControllerProvider).toggleLike(video.id);

    try {
      await ref.read(feedRepositoryProvider).likeVideo(video.id);
    } catch (e) {
      debugPrint('[FeedScreen] like error: $e');
    }
  }

  void _handleDoubleTapLike(CreatorVideo video) {
    if (!video.isLiked) {
      _handleLike(video);
    }
    HapticFeedback.mediumImpact();
    setState(() => _animatingHeartVideoId = video.id);
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && _animatingHeartVideoId == video.id) {
        setState(() => _animatingHeartVideoId = null);
      }
    });
  }

  void _handleComment(CreatorVideo video) {
    CommentsSheet.show(context, video);
  }

  void _showShareSheet(CreatorVideo video) {
    InAppShareSheet.show(
      context: context,
      title: video.title.isNotEmpty
          ? video.title
          : '@${video.creatorUsername ?? "creator"}\'s experience',
      subtitle: video.description,
      thumbnailUrl: video.thumbnailUrl,
      shareUrl: 'https://qwst.run/experience/${video.id}',
      authorName: video.creatorUsername,
      authorAvatarUrl: video.creatorAvatarUrl,
      onShared: () {
        ref.read(feedControllerProvider).incrementShareCount(video.id);
        ref.read(feedRepositoryProvider).shareVideo(video.id);
      },
    );
  }

  Future<void> _handleShare(CreatorVideo video) async {
    _showShareSheet(video);
  }

  @override
  Widget build(BuildContext context) {
    final feedController = ref.watch(feedControllerProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(color: Colors.white),
      ),
      extendBodyBehindAppBar: true,
      body: ValueListenableBuilder<List<CreatorVideo>>(
        valueListenable: feedController.videos,
        builder: (context, videos, child) {
          if (videos.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.video,
                        size: 48,
                        color: context.colors.questBlue,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Feed is Quiet',
                      style: TextStyle(
                        color: context.colors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Be the first explorer to capture, link a quest, and broadcast an experience.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.questBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        context.push('/create');
                      },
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

          return ValueListenableBuilder<bool>(
            valueListenable: feedController.isLoadingMore,
            builder: (context, isLoadingMore, _) {
              return VideoFeed<CreatorVideo>(
                poolProvider: feedVideoPoolProvider,
                items: videos,
                initialIndex: widget.initialIndex.clamp(0, videos.length - 1),
                urlBuilder: (video) {
                  if (video.muxPlaybackId != null &&
                      video.muxPlaybackId!.isNotEmpty) {
                    return 'https://stream.mux.com/${video.muxPlaybackId!}.m3u8';
                  }
                  return video.videoUrl;
                },
                scrollDirection: Axis.vertical,
                onPageChanged: (index) {
                  feedController.onPageChanged(index);
                  if (index >= 0 && index < videos.length) {
                    ref.read(feedRepositoryProvider).markVideoSeen(videos[index].id);
                  }
                },
                isLoadingMore: isLoadingMore,
            fallbackBuilder: (context, video, index) {
              return Container(
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(LucideIcons.circleAlert, color: Colors.white54, size: 40),
                      const SizedBox(height: 8),
                      const Text(
                        'Video unavailable',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              );
            },
            overlayBuilder: (context, video, index) {
              return Stack(
                children: [
                  // Full-screen double tap layer to like
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onDoubleTap: () => _handleDoubleTapLike(video),
                    ),
                  ),

                  // Animated Pop Heart on Double Tap
                  if (_animatingHeartVideoId == video.id)
                    Center(
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.2, end: 1.3),
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.elasticOut,
                          builder: (context, scale, child) {
                            return Transform.scale(
                              scale: scale,
                              child: const Icon(
                                LucideIcons.heart,
                                color: Colors.redAccent,
                                size: 100,
                                shadows: [
                                  Shadow(
                                    blurRadius: 20,
                                    color: Colors.black54,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                  // Creator info overlay
                  Positioned(
                    bottom: 40,
                    left: 20,
                    right: 80,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (video.creatorId.isNotEmpty) {
                              context.push('/profile/${video.creatorId}');
                            }
                          },
                          child: Row(
                            children: [
                              AppAvatar(
                                name: video.creatorUsername ?? 'Creator',
                                avatarUrl: video.creatorAvatarUrl,
                                radius: 18,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '@${video.creatorUsername ?? 'creator'}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        ExpandableCaption(
                          text: video.description,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                          ),
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),

                  // Right-side action buttons
                  Positioned(
                    bottom: 40,
                    right: 16,
                    child: Column(
                      children: [
                        _buildActionIcon(
                          video.isLiked ? LucideIcons.heart : LucideIcons.heart,
                          '${video.likeCount}',
                          color: video.isLiked ? Colors.redAccent : Colors.white,
                          onTap: () => _handleLike(video),
                        ),
                        const SizedBox(height: 16),
                        _buildActionIcon(
                          LucideIcons.messageCircle,
                          '${video.commentCount}',
                          onTap: () => _handleComment(video),
                        ),
                        const SizedBox(height: 16),
                        _buildActionIcon(
                          LucideIcons.share2,
                          video.shareCount > 0 ? '${video.shareCount}' : 'Share',
                          onTap: () => _handleShare(video),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
            },
          );
        },
      ),
    );
  }

  Widget _buildActionIcon(IconData icon, String label, {VoidCallback? onTap, Color? color}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Icon(icon, color: color ?? Colors.white, size: 32),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
