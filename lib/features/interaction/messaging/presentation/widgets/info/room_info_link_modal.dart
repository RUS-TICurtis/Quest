import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';

/// Clean bottom-sheet modal with a `36×4dp` drag handle pill for copying/sharing
/// a room's public `q.runners/` handle or invite link.
class RoomInfoLinkModal extends StatelessWidget {
  final String roomId;
  final String title;
  final String? avatarUrl;
  final String linkText;
  final bool isAdmin;

  const RoomInfoLinkModal({
    super.key,
    required this.roomId,
    required this.title,
    this.avatarUrl,
    required this.linkText,
    required this.isAdmin,
  });

  static Future<void> show(
    BuildContext context, {
    required String roomId,
    required String title,
    String? avatarUrl,
    required String linkText,
    required bool isAdmin,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RoomInfoLinkModal(
        roomId: roomId,
        title: title,
        avatarUrl: avatarUrl,
        linkText: linkText,
        isAdmin: isAdmin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle pill (36x4dp)
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            AppAvatar(name: title, avatarUrl: avatarUrl, radius: 34),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              linkText,
              style: TextStyle(
                color: colors.questBlue,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  Clipboard.setData(ClipboardData(text: linkText));
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied to clipboard')),
                  );
                },
                icon: const Icon(LucideIcons.copy, size: 17),
                label: const Text(
                  'Copy Link',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (isAdmin) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/connect/room/$roomId/invite-links');
                },
                icon: Icon(LucideIcons.link2, size: 16, color: colors.questBlue),
                label: Text(
                  'Manage Invite Links',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
