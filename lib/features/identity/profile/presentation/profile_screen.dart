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
import 'package:quest/features/interaction/create/data/draft_uploads_provider.dart';
import 'package:quest/core/models/creator_video.dart';

part 'parts/profile_videos_part.dart';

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

}
