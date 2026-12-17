import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';
import 'package:quest/core/models/creator_video.dart';

/// Instagram-style horizontal feed preview strip on HomeScreen.
/// Caches only compact thumbnails via CachedNetworkImage and deep-links to /feed?index=i.
class HomeFeedPreviewStrip extends ConsumerWidget {
  const HomeFeedPreviewStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedController = ref.watch(feedControllerProvider);

    return ValueListenableBuilder<List<CreatorVideo>>(
      valueListenable: feedController.videos,
      builder: (context, videos, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.circlePlay,
                        color: context.colors.questBlue,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Experience Feed',
                        style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      context.push('/feed');
                    },
                    child: Text(
                      'Watch All →',
                      style: TextStyle(
                        color: context.colors.questBlue,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (videos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/feed');
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.colors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.colors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.play,
                          color: context.colors.questBlue,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Open Community Video Stream',
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: context.colors.textMuted,
                          size: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 184,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: videos.length > 10 ? 10 : videos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final video = videos[index];
                    final thumbUrl = video.effectiveThumbnailUrl;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        context.push('/feed?index=$index');
                      },
                      child: Container(
                        width: 118,
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: context.colors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (thumbUrl.startsWith('http'))
                              CachedNetworkImage(
                                imageUrl: thumbUrl,
                                fit: BoxFit.cover,
                                memCacheWidth: 280,
                                maxWidthDiskCache: 360,
                                errorWidget: (_, _, _) => Container(
                                  color: context.colors.card,
                                  child: Icon(
                                    LucideIcons.video,
                                    color: context.colors.textMuted,
                                  ),
                                ),
                              )
                            else
                              Container(
                                color: context.colors.card,
                                child: Icon(
                                  LucideIcons.video,
                                  color: context.colors.textMuted,
                                ),
                              ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.78),
                                  ],
                                  stops: const [0.45, 1.0],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  LucideIcons.play,
                                  color: Colors.white,
                                  size: 14,
                                ),
                              ),
                            ),
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              child: Row(
                                children: [
                                  AppAvatar(
                                    name: video.creatorUsername ?? 'Explorer',
                                    avatarUrl: video.creatorAvatarUrl,
                                    radius: 10,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      video.title.isNotEmpty
                                          ? video.title
                                          : '@${video.creatorUsername ?? "creator"}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
