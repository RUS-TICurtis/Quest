import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/models/creator_video.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/feed/data/feed_provider.dart';

/// Instagram-style horizontal feed preview strip on HomeScreen.
/// Caches preview count/IDs and card dimensions (`184 × 118`) to avoid startup
/// layout jumps, showing loading placeholders only for newly added items.
class HomeFeedPreviewStrip extends ConsumerStatefulWidget {
  const HomeFeedPreviewStrip({super.key});

  @override
  ConsumerState<HomeFeedPreviewStrip> createState() =>
      _HomeFeedPreviewStripState();
}

class _HomeFeedPreviewStripState extends ConsumerState<HomeFeedPreviewStrip> {
  static const double _stripHeight = 184;
  static const double _cardWidth = 118;
  static const double _cardSpacing = 10;
  static const int _maxPreviewItems = 10;

  int _cachedCount = 0;
  Set<String> _cachedIds = const <String>{};
  String _lastSavedSignature = '';

  @override
  void initState() {
    super.initState();
    try {
      final cache = ref.read(localStorageServiceProvider).getHomeFeedCache();
      _cachedCount = cache.count;
      _cachedIds = cache.ids.toSet();
      _lastSavedSignature = cache.ids.join(',');
    } catch (_) {
      // Safe fallback when LocalStorageService is not overridden in tests.
    }
  }

  void _persistPreviewCache(List<CreatorVideo> previewVideos) {
    final ids = previewVideos.map((v) => v.id).toList();
    final signature = ids.join(',');
    if (signature == _lastSavedSignature) return;
    _lastSavedSignature = signature;
    try {
      ref.read(localStorageServiceProvider).saveHomeFeedCache(
            count: previewVideos.length,
            ids: ids,
          );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final feedController = ref.watch(feedControllerProvider);

    return ValueListenableBuilder<bool>(
      valueListenable: feedController.isInitialLoading,
      builder: (context, isInitialLoading, _) {
        return ValueListenableBuilder<List<CreatorVideo>>(
          valueListenable: feedController.videos,
          builder: (context, videos, _) {
            final previewVideos = videos.length > _maxPreviewItems
                ? videos.sublist(0, _maxPreviewItems)
                : videos;
            if (!isInitialLoading && previewVideos.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _persistPreviewCache(previewVideos);
              });
            }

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
                if (isInitialLoading && previewVideos.isEmpty && _cachedCount > 0)
                  SizedBox(
                    height: _stripHeight,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _cachedCount,
                      separatorBuilder: (_, _) =>
                          const SizedBox(width: _cardSpacing),
                      itemBuilder: (_, _) => Container(
                        width: _cardWidth,
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: context.colors.border),
                        ),
                      ),
                    ),
                  )
                else if (previewVideos.isEmpty)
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
                    height: _stripHeight,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      scrollDirection: Axis.horizontal,
                      itemCount: previewVideos.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(width: _cardSpacing),
                      itemBuilder: (context, index) {
                        final video = previewVideos[index];
                        final thumbUrl = video.effectiveThumbnailUrl;
                        final isNewItem = _cachedIds.isNotEmpty &&
                            !_cachedIds.contains(video.id);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            context.push('/feed?index=$index');
                          },
                          child: Container(
                            width: _cardWidth,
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
                                    placeholder: isNewItem
                                        ? (_, _) => Container(
                                              color: context.colors.card,
                                            )
                                        : null,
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
                                      color:
                                          Colors.black.withValues(alpha: 0.55),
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
                                        name:
                                            video.creatorUsername ?? 'Explorer',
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
      },
    );
  }
}
