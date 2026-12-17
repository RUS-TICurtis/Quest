import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/presentation/widgets/avatar_preview_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:quest/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/identity/profile/data/creator_videos_provider.dart';
import 'package:quest/core/models/creator_video.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userState = (ref.watch(userProvider).value ?? UserState.initial());

    final stats = [
      {'label': 'Level', 'value': '${userState.level}'},
      {'label': 'XP', 'value': '${userState.currentXp}'},
      {'label': 'Streak', 'value': '${userState.streak}d'},
      {'label': 'Badges', 'value': '${userState.badges.length}'},
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,

        actions: [
          IconButton(
            icon: Icon(LucideIcons.barChart3, color: AppColors.gold),
            tooltip: 'Season Leaderboard',
            onPressed: () => context.push('/leaderboard'),
          ),
          IconButton(
            icon: Icon(LucideIcons.settings, color: AppColors.textPrimary),
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar & Name
            Center(
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => AvatarPreviewScreen.show(context),
                    child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: AppColors.border,
                        backgroundImage: (userState.avatarUrl != null && userState.avatarUrl!.isNotEmpty)
                            ? AppAvatar.cachedImageProvider(userState.avatarUrl!)
                            : null as ImageProvider?,
                        child: (userState.avatarUrl == null || userState.avatarUrl!.isEmpty)
                            ? Text(
                                userState.initials.isNotEmpty ? userState.initials : 'Q',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 24,
                                ),
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 2,
                        right: 2,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: AppColors.emerald,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.background,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    userState.name,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (userState.username != null &&
                      userState.username!.isNotEmpty) ...[
                    SizedBox(height: 2),
                    Text(
                      '@${userState.username}',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  if (userState.bio != null && userState.bio!.isNotEmpty) ...[
                    SizedBox(height: 12),
                    Text(
                      userState.bio!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                  SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'Lvl ${userState.level} ${userState.archetypes.join(" & ")}',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: 28),

            // Stats row
            Container(
              padding: EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: stats
                    .map(
                      (s) => Expanded(
                        child: Column(
                          children: [
                            Text(
                              s['value']!,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              s['label']!,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),

            const SizedBox(height: 28),

            // Creator Uploaded Videos Carousel (Up to 5 + View More)
            _buildUploadedVideosSection(context, ref),

            const SizedBox(height: 28),

            // Archetypes
            Text(
              'Archetypes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 12),
            Row(
              children: [
                _archetypeChip(
                  LucideIcons.brush,
                  userState.archetypes.isNotEmpty
                      ? userState.archetypes.first
                      : 'Creator',
                  AppColors.questBlue,
                ),
                SizedBox(width: 10),
                _archetypeChip(
                  LucideIcons.link,
                  userState.archetypes.length > 1
                      ? userState.archetypes[1]
                      : 'Connector',
                  AppColors.auroraPurple,
                ),
              ],
            ),

            SizedBox(height: 28),

            // Achievements & Badges
            Text(
              'Achievements & Badges',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _badge(
                  LucideIcons.rocket,
                  'Early Adopter',
                  AppColors.auroraPurple,
                  true,
                ),
                _badge(
                  LucideIcons.flame,
                  '${userState.streak}-Day Streak',
                  AppColors.amber,
                  true,
                ),
                _badge(
                  LucideIcons.users,
                  'First Connection',
                  AppColors.emerald,
                  userState.joinedCommunityIds.isNotEmpty,
                ),
                _badge(
                  LucideIcons.trophy,
                  'Event Master',
                  AppColors.gold,
                  userState.rsvpdEventIds.isNotEmpty,
                ),
              ],
            ),

            SizedBox(height: 32),

            // Admin & Hosting
            Text(
              'Admin & Hosting',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 12),
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                HapticFeedback.lightImpact();
                context.push('/organization');
              },
              child: Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.emerald.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        LucideIcons.shieldCheck,
                        color: AppColors.emerald,
                        size: 20,
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Organization Portal',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Manage communities, attendees, and analytics',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(LucideIcons.chevronRight, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
            SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _archetypeChip(IconData icon, String label, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadedVideosSection(BuildContext context, WidgetRef ref) {
    final videosAsync = ref.watch(creatorVideosProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Text(
                  'Uploads',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                videosAsync.maybeWhen(
                  data: (videos) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.questBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${videos.length}',
                      style: const TextStyle(
                        color: AppColors.questBlue,
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
            TextButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push('/profile/videos');
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Manage all',
                    style: TextStyle(
                      color: AppColors.questBlue,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(LucideIcons.chevronRight,
                      size: 16, color: AppColors.questBlue),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        videosAsync.when(
          loading: () => const SizedBox(
            height: 180,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.questBlue),
            ),
          ),
          error: (_, _) => const SizedBox.shrink(),
          data: (videos) {
            if (videos.isEmpty) {
              return Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    const Icon(LucideIcons.film,
                        size: 36, color: AppColors.textMuted),
                    const SizedBox(height: 10),
                    const Text(
                      'No Uploaded Videos Yet',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Share your adventures, short clips, or vlogs directly to the feed.',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.questBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        context.push('/create');
                      },
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Create Video',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              );
            }

            final displayVideos = videos.take(5).toList();
            final hasMore = videos.length > 5;

            return SizedBox(
              height: 195,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: displayVideos.length + (hasMore ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  if (index == displayVideos.length && hasMore) {
                    return _buildViewMoreCard(context, videos.length - 5);
                  }
                  final video = displayVideos[index];
                  return _buildVideoItemCard(context, video);
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildVideoItemCard(BuildContext context, CreatorVideo video) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/profile/videos');
      },
      child: Container(
        width: 130,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Thumbnail or fallback with Mux / local file support
            if (video.effectiveThumbnailUrl.isNotEmpty)
              (video.effectiveThumbnailUrl.startsWith('http')
                  ? Image.network(
                      video.effectiveThumbnailUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFF1E293B),
                        child: const Center(
                          child: Icon(LucideIcons.circlePlay,
                              color: Colors.white54, size: 36),
                        ),
                      ),
                    )
                  : Image.file(
                      File(video.effectiveThumbnailUrl),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFF1E293B),
                        child: const Center(
                          child: Icon(LucideIcons.circlePlay,
                              color: Colors.white54, size: 36),
                        ),
                      ),
                    ))
            else
              Container(
                color: const Color(0xFF1E293B),
                child: const Center(
                  child: Icon(LucideIcons.circlePlay,
                      color: Colors.white54, size: 36),
                ),
              ),

            // Top-to-bottom dark gradient overlay for text readability
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.3),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),

            // Duration Pill Top Left
            if (video.durationSeconds > 0)
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${video.durationSeconds}s',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

            // Bottom Info: Title & Metrics
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    video.title.isNotEmpty ? video.title : 'Experience',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.eye,
                              size: 11, color: Colors.white70),
                          const SizedBox(width: 2.5),
                          Text(
                            '${video.viewCount}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const Icon(LucideIcons.heart,
                              size: 11, color: Colors.redAccent),
                          const SizedBox(width: 2.5),
                          Text(
                            '${video.likeCount}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewMoreCard(BuildContext context, int remainingCount) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/profile/videos');
      },
      child: Container(
        width: 120,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: AppColors.questBlue.withValues(alpha: 0.4), width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.questBlue.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.arrowRight,
                color: AppColors.questBlue,
                size: 22,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'View All',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '+$remainingCount more',
              style: const TextStyle(
                color: AppColors.questBlue,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(IconData icon, String label, Color color, bool unlocked) {
    return Container(
      width: 90,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: unlocked ? color.withValues(alpha: 0.4) : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          Icon(
            unlocked ? icon : LucideIcons.lock,
            color: unlocked ? color : AppColors.textMuted,
            size: 28,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: unlocked ? AppColors.textSecondary : AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
