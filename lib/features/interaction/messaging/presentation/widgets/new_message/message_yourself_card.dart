import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';

/// Dedicated entry card for the current user's personal space (My Pocket).
/// Displays the user's own avatar so they are excluded from the regular
/// contacts list below.
class MessageYourselfCard extends ConsumerWidget {
  const MessageYourselfCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userProfile = ref.watch(userProvider).value;
    final colors = context.colors;

    final displayName = (userProfile?.name.trim().isNotEmpty ?? false)
        ? userProfile!.name.trim()
        : 'You';
    final avatarUrl = userProfile?.avatarUrl;
    final initial =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'Y';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.border.withValues(alpha: 0.6),
        ),
      ),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: CircleAvatar(
            radius: 22,
            backgroundColor: colors.questBlue.withValues(alpha: 0.16),
            backgroundImage: (avatarUrl != null && avatarUrl.isNotEmpty)
                ? AppAvatar.cachedImageProvider(avatarUrl)
                : null,
            child: (avatarUrl == null || avatarUrl.isEmpty)
                ? Text(
                    initial,
                    style: TextStyle(
                      color: colors.questBlue,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : null,
          ),
          title: Text(
            'My Pocket',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '$displayName (You) • Notes, links & drafts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 13,
            ),
          ),
          trailing: Icon(
            LucideIcons.bookmark,
            color: colors.questBlue,
            size: 18,
          ),
          onTap: () {
            HapticFeedback.lightImpact();
            context.push('/connect/pocket');
          },
        ),
      ),
    );
  }
}
