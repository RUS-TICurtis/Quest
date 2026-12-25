import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/domain/chat_link_config.dart';

/// Full-bleed flat metadata & admin governance section for `RoomInfoScreen`.
class RoomInfoMetadataSection extends StatelessWidget {
  final String roomId;
  final String? description;
  final String? handle;
  final bool isMuted;
  final bool isAdmin;
  final bool isChannel;
  final String mediaVisibilityLabel;
  final VoidCallback onToggleMute;
  final VoidCallback onOpenLinkModal;
  final VoidCallback onOpenMediaVisibility;
  final VoidCallback onClearHistory;
  final VoidCallback onLeave;
  final VoidCallback? onEditDescription;
  final VoidCallback? onEditDetails;

  const RoomInfoMetadataSection({
    super.key,
    required this.roomId,
    this.description,
    this.handle,
    required this.isMuted,
    required this.isAdmin,
    required this.isChannel,
    required this.mediaVisibilityLabel,
    required this.onToggleMute,
    required this.onOpenLinkModal,
    required this.onOpenMediaVisibility,
    required this.onClearHistory,
    required this.onLeave,
    this.onEditDescription,
    this.onEditDetails,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cleanDesc = description?.trim() ?? '';
    final cleanHandle = handle?.trim() ?? '';
    final formattedLink = cleanHandle.isNotEmpty
        ? ChatLinkConfig.containerLink(cleanHandle)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FlatSectionHeader('Info'),
        FlatSection(
          dividerIndent: 16,
          children: [
            if (cleanDesc.isNotEmpty)
              InkWell(
                onTap: onEditDescription,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        cleanDesc,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 15,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        onEditDescription != null
                            ? 'Description · Tap to edit'
                            : 'Description',
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              )
            else if (isAdmin && onEditDescription != null)
              ListTile(
                leading: Icon(
                  LucideIcons.pencil,
                  size: 18,
                  color: colors.questBlue,
                ),
                title: Text(
                  'Add a description',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  onEditDescription!();
                },
              ),
            if (formattedLink != null)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                title: Text(
                  formattedLink,
                  style: TextStyle(
                    color: colors.questBlue,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  'Public Link',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                trailing: IconButton(
                  icon: Icon(
                    LucideIcons.qrCode,
                    color: colors.questBlue,
                    size: 20,
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onOpenLinkModal();
                  },
                ),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Clipboard.setData(ClipboardData(text: formattedLink));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied')),
                  );
                },
                onLongPress: onOpenLinkModal,
              ),
            SwitchListTile.adaptive(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              activeThumbColor: colors.questBlue,
              title: Text(
                'Notifications',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                isMuted ? 'Muted' : 'On',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              value: !isMuted,
              onChanged: (_) {
                HapticFeedback.selectionClick();
                onToggleMute();
              },
            ),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: Text(
                'Media Visibility',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                mediaVisibilityLabel,
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              trailing: Icon(LucideIcons.chevronRight,
                  size: 18, color: colors.textMuted),
              onTap: onOpenMediaVisibility,
            ),
          ],
        ),
        if (isAdmin) ...[
          const FlatSectionBand(height: 12),
          const FlatSectionHeader('Administration'),
          FlatSection(
            dividerIndent: 56,
            children: [
              if (onEditDetails != null)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  leading: Icon(LucideIcons.pencil,
                      color: colors.questBlue, size: 20),
                  title: Text(
                    isChannel ? 'Edit Channel Details' : 'Edit Group Details',
                    style: TextStyle(color: colors.textPrimary, fontSize: 15),
                  ),
                  subtitle: Text(
                    'Name, description, handle & photo',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                  trailing: Icon(LucideIcons.chevronRight,
                      size: 18, color: colors.textMuted),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onEditDetails!();
                  },
                ),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                leading: Icon(LucideIcons.shield,
                    color: colors.questBlue, size: 20),
                title: Text(
                  'Permissions & Governance',
                  style: TextStyle(color: colors.textPrimary, fontSize: 15),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: colors.textMuted),
                onTap: () => context.push('/connect/room/$roomId/permissions'),
              ),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                leading: Icon(LucideIcons.link2,
                    color: colors.questBlue, size: 20),
                title: Text(
                  'Invite Links',
                  style: TextStyle(color: colors.textPrimary, fontSize: 15),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: colors.textMuted),
                onTap: () => context.push('/connect/room/$roomId/invite-links'),
              ),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                leading: Icon(LucideIcons.userCheck,
                    color: colors.questBlue, size: 20),
                title: Text(
                  'Join Requests',
                  style: TextStyle(color: colors.textPrimary, fontSize: 15),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: colors.textMuted),
                onTap: () =>
                    context.push('/connect/room/$roomId/join-requests'),
              ),
            ],
          ),
        ],
        const FlatSectionBand(height: 12),
        FlatSection(
          dividerIndent: 56,
          children: [
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              leading: Icon(LucideIcons.eraser,
                  color: colors.textSecondary, size: 20),
              title: Text(
                'Clear Local History',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              onTap: onClearHistory,
            ),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              leading: Icon(LucideIcons.logOut,
                  color: colors.crimson, size: 20),
              title: Text(
                isChannel ? 'Leave Channel' : 'Leave Group',
                style: TextStyle(
                  color: colors.crimson,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: onLeave,
            ),
          ],
        ),
      ],
    );
  }
}
