import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/theme/quest_icons.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Header section of [MemberProfileScreen] showing avatar, identity metadata,
/// loop-safe DM button, archetype chips, and optional bio.
class MemberProfileHeader extends StatelessWidget {
  final String memberId;
  final String name;
  final String? avatarUrl;
  final String? username;
  final String bio;
  final int level;
  final List<String> archetypes;
  final bool fromChat;

  const MemberProfileHeader({
    super.key,
    required this.memberId,
    required this.name,
    required this.avatarUrl,
    required this.username,
    required this.bio,
    required this.level,
    required this.archetypes,
    required this.fromChat,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subtitle = (username != null && username!.isNotEmpty)
        ? '@$username'
        : (archetypes.isNotEmpty ? archetypes.join(' • ') : 'Member');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppAvatar(
                avatarUrl: avatarUrl,
                name: name,
                radius: 42,
                fontSize: 28,
                backgroundColor: colors.surface,
                foregroundColor: colors.textPrimary,
                border: Border.all(color: colors.background, width: 3),
              ),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                icon: Icon(
                  fromChat
                      ? LucideIcons.arrowLeft
                      : LucideIcons.messageCircle,
                  size: 16,
                ),
                label: Text(
                  fromChat ? 'Back to Chat' : 'Message',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  if (fromChat) {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/connect');
                    }
                    return;
                  }
                  final encodedName = Uri.encodeComponent(name);
                  context.push('/connect/dm/$memberId?name=$encodedName');
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.gold.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                'LVL $level',
                style: TextStyle(
                  color: colors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(color: colors.textMuted, fontSize: 13),
        ),
        if (archetypes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: archetypes.map((arch) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.questBlue.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      QuestIcons.forArchetype(arch),
                      size: 12,
                      color: colors.questBlue,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      arch,
                      style: TextStyle(
                        color: colors.textPrimary70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
        if (bio.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            bio.trim(),
            style: TextStyle(
              color: colors.textPrimary70,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
  }
}
