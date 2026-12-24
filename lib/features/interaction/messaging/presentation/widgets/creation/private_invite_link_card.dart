import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

/// Flat, edge-to-edge private invite link row.
///
/// When [inviteCode] is null (during pre-creation wizards), renders a clean
/// informational note instead of a copyable placeholder link so users never
/// copy a dead URL before the server generates the real invite code.
class PrivateInviteLinkCard extends StatelessWidget {
  final String? inviteCode;
  final String? caption;

  const PrivateInviteLinkCard({
    super.key,
    this.inviteCode,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasRealCode = inviteCode != null && inviteCode!.trim().isNotEmpty;
    final formattedLink =
        hasRealCode ? ChatLinkConfig.inviteLink(inviteCode!) : null;

    return Container(
      width: double.infinity,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Private Invite Link',
            style: TextStyle(
              color: colors.questBlue,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(LucideIcons.link2, size: 17, color: colors.questBlue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  formattedLink ?? 'Generated automatically after creation',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: hasRealCode ? colors.textPrimary : colors.textSecondary,
                    fontSize: 14,
                    fontWeight: hasRealCode ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (formattedLink != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Copy link',
                  icon: Icon(LucideIcons.copy, size: 17, color: colors.questBlue),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    Clipboard.setData(ClipboardData(text: formattedLink));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite link copied')),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            caption ??
                'A unique, revocable invite link will be available in Room Settings.',
            style: TextStyle(color: colors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
