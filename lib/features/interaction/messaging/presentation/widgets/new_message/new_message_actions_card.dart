import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class NewMessageActionsCard extends StatelessWidget {
  final VoidCallback onAddContact;

  const NewMessageActionsCard({
    super.key,
    required this.onAddContact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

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
        child: Column(
          children: [
            // 1. New Group
          _ActionRow(
            icon: LucideIcons.users,
            iconColor: colors.questBlue,
            iconBg: colors.questBlue.withValues(alpha: 0.15),
            title: 'New Group',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/connect/create_group');
            },
          ),
          _Divider(color: colors.border),

          // 2. New Channel
          _ActionRow(
            icon: LucideIcons.megaphone,
            iconColor: AppColors.emerald,
            iconBg: AppColors.emerald.withValues(alpha: 0.15),
            title: 'New Channel',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/connect/create_channel');
            },
          ),
          _Divider(color: colors.border),

          // 3. New Contact
          _ActionRow(
            icon: LucideIcons.userPlus,
            iconColor: colors.questBlue,
            iconBg: colors.questBlue.withValues(alpha: 0.15),
            title: 'New Contact',
            onTap: () {
              HapticFeedback.lightImpact();
              onAddContact();
            },
          ),
          _Divider(color: colors.border),

          // 4. New Community
          _ActionRow(
            icon: LucideIcons.network,
            iconColor: AppColors.gold,
            iconBg: AppColors.gold.withValues(alpha: 0.15),
            title: 'New Community',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/communities');
            },
          ),
          _Divider(color: colors.border),

          // 5. New Event
          _ActionRow(
            icon: LucideIcons.calendarCheck,
            iconColor: const Color(0xFF8B5CF6),
            iconBg: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
            title: 'New Event',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/events');
            },
          ),
          _Divider(color: colors.border),

          // 6. New Status
          _ActionRow(
            icon: LucideIcons.circleDot,
            iconColor: const Color(0xFFF97316),
            iconBg: const Color(0xFFF97316).withValues(alpha: 0.15),
            title: 'New Status',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/create-story');
            },
          ),
        ],
      ),
    ),
  );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: iconBg,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _Divider extends StatelessWidget {
  final Color color;

  const _Divider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 68,
      color: color.withValues(alpha: 0.5),
    );
  }
}
