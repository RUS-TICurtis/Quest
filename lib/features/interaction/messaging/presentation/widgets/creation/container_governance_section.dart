import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/domain/chat_permissions.dart';

/// Flat, edge-to-edge governance & default member permission controls
/// following `.agents/skills/messaging-native-ui/SKILL.md`.
class ContainerGovernanceSection extends StatelessWidget {
  final bool showForumTopicsToggle;
  final bool isForumTopics;
  final ValueChanged<bool> onForumTopicsChanged;
  final bool requireAdminApproval;
  final ValueChanged<bool> onRequireApprovalChanged;
  final bool restrictSavingContent;
  final ValueChanged<bool> onRestrictSavingChanged;
  final int? autoDeleteSeconds;
  final ValueChanged<int?> onAutoDeleteChanged;
  final int defaultMemberPermissions;
  final ValueChanged<int> onPermissionsChanged;
  final bool showPermissionsAccordion;

  const ContainerGovernanceSection({
    super.key,
    required this.showForumTopicsToggle,
    required this.isForumTopics,
    required this.onForumTopicsChanged,
    required this.requireAdminApproval,
    required this.onRequireApprovalChanged,
    required this.restrictSavingContent,
    required this.onRestrictSavingChanged,
    required this.autoDeleteSeconds,
    required this.onAutoDeleteChanged,
    required this.defaultMemberPermissions,
    required this.onPermissionsChanged,
    this.showPermissionsAccordion = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FlatSectionHeader('Settings'),
        FlatSection(
          dividerIndent: 56,
          children: [
            if (showForumTopicsToggle)
              SwitchListTile.adaptive(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                activeThumbColor: colors.questBlue,
                title: Text(
                  'Enable Forum Topics',
                  style: TextStyle(color: colors.textPrimary, fontSize: 15),
                ),
                subtitle: Text(
                  'Organize discussions into separate sub-threads',
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                ),
                secondary: Icon(
                  LucideIcons.layoutGrid,
                  color: colors.questBlue,
                  size: 20,
                ),
                value: isForumTopics,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  onForumTopicsChanged(v);
                },
              ),
            SwitchListTile.adaptive(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              activeThumbColor: colors.questBlue,
              title: Text(
                'Approve New Members',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                'Admins must approve join requests before entry',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              secondary: Icon(
                LucideIcons.userCheck,
                color: colors.questBlue,
                size: 20,
              ),
              value: requireAdminApproval,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                onRequireApprovalChanged(v);
              },
            ),
            SwitchListTile.adaptive(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              activeThumbColor: colors.questBlue,
              title: Text(
                'Restrict Saving Content',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              subtitle: Text(
                'Block forwarding messages and saving media',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              secondary: Icon(
                LucideIcons.shield,
                color: colors.questBlue,
                size: 20,
              ),
              value: restrictSavingContent,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                onRestrictSavingChanged(v);
              },
            ),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              leading: Icon(LucideIcons.timer, color: colors.questBlue, size: 20),
              title: Text(
                'Auto-Delete Messages',
                style: TextStyle(color: colors.textPrimary, fontSize: 15),
              ),
              trailing: DropdownButton<int?>(
                dropdownColor: colors.surface,
                value: autoDeleteSeconds,
                underline: const SizedBox.shrink(),
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Off')),
                  DropdownMenuItem(value: 86400, child: Text('24 Hours')),
                  DropdownMenuItem(value: 604800, child: Text('7 Days')),
                  DropdownMenuItem(value: 2592000, child: Text('30 Days')),
                ],
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  onAutoDeleteChanged(v);
                },
              ),
            ),
            if (showPermissionsAccordion)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  leading: Icon(
                    LucideIcons.settings2,
                    color: colors.questBlue,
                    size: 20,
                  ),
                  title: Text(
                    'Default Member Permissions',
                    style: TextStyle(color: colors.textPrimary, fontSize: 15),
                  ),
                  subtitle: Text(
                    'Choose what members can do before creation',
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                  children: [
                    _permTile(context, 'Send messages', ChatPermission.sendText),
                    _permTile(context, 'Send media & files', ChatPermission.sendMedia),
                    _permTile(context, 'Add other members', ChatPermission.addMembers),
                    _permTile(context, 'Pin messages', ChatPermission.pinMessages),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _permTile(BuildContext context, String label, int flag) {
    final colors = context.colors;
    final enabled =
        ChatPermission.hasPermission(defaultMemberPermissions, flag);
    return SwitchListTile.adaptive(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 56, right: 16),
      activeThumbColor: colors.questBlue,
      title: Text(
        label,
        style: TextStyle(color: colors.textSecondary, fontSize: 14),
      ),
      value: enabled,
      onChanged: (val) {
        HapticFeedback.selectionClick();
        onPermissionsChanged(
          ChatPermission.togglePermission(defaultMemberPermissions, flag, val),
        );
      },
    );
  }
}
