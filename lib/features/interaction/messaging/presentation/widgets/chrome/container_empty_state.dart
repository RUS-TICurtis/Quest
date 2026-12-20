import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

/// Combined Telegram-inspired centered capability card + WhatsApp-style
/// quick-action pills shown on a freshly created Group or Channel before
/// the first message is sent.
class ContainerEmptyState extends StatelessWidget {
  final String roomId;
  final String title;
  final String? avatarUrl;
  final String? handle;
  final bool isChannel;
  final bool isForum;
  final int memberCount;

  const ContainerEmptyState({
    super.key,
    required this.roomId,
    required this.title,
    this.avatarUrl,
    this.handle,
    required this.isChannel,
    this.isForum = false,
    this.memberCount = 1,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cleanHandle = handle?.trim() ?? '';
    final hasPublicHandle = cleanHandle.isNotEmpty;
    final publicLink =
        hasPublicHandle ? ChatLinkConfig.containerLink(cleanHandle) : null;

    final heading = isChannel
        ? 'You created a channel'
        : (isForum ? 'You created a forum' : 'You created a group');

    final bullets = isChannel
        ? const [
            'Channels can have an unlimited number of subscribers',
            'Only admins can broadcast messages',
            'Subscribers see the channel name and photo instead of yours',
          ]
        : const [
            'Persistent chat history across all devices',
            'Invite via permanent or revocable links',
            'Admins can manage permissions and approvals',
            'Switch on Forum Topics anytime for threaded chats',
          ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Centered capability card (Telegram style)
            Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppAvatar(
                    name: title,
                    avatarUrl: avatarUrl,
                    radius: 34,
                    fontSize: 24,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    heading,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isChannel
                        ? '$memberCount ${memberCount == 1 ? 'subscriber' : 'subscribers'}'
                        : '$memberCount ${memberCount == 1 ? 'member' : 'members'}',
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in bullets)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: colors.questBlue,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  line,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (publicLink != null) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Clipboard.setData(ClipboardData(text: publicLink));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Public link copied')),
                        );
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colors.questBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.link2,
                              size: 15,
                              color: colors.questBlue,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                publicLink,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.questBlue,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              LucideIcons.copy,
                              size: 14,
                              color: colors.questBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Quick-Action Deck (WhatsApp style)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickActionChip(
                  icon: LucideIcons.link2,
                  label: 'Invite links',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/connect/room/$roomId/invite-links');
                  },
                ),
                _QuickActionChip(
                  icon: LucideIcons.shield,
                  label: 'Permissions',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/connect/room/$roomId/permissions');
                  },
                ),
                _QuickActionChip(
                  icon: isChannel ? LucideIcons.info : LucideIcons.users,
                  label: isChannel ? 'Channel info' : 'Manage members',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.push('/connect/room/$roomId/info');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: colors.questBlue),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
