import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/sheets/hybrid_attachment_sheet.dart';

/// Entry point wrapper delegating to [HybridAttachmentSheet] while preserving
/// clean backward-compatible helper signatures.
class ChatAttachmentSheet {
  const ChatAttachmentSheet._();

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onOpenCamera,
    required VoidCallback onPickGallery,
    required VoidCallback onPickFile,
    required VoidCallback onShareLocation,
    required VoidCallback onCreatePoll,
    required VoidCallback onShareProfile,
    VoidCallback? onPlayGame,
    required ValueChanged<HybridMediaSelectionPayload> onSendMedia,
  }) {
    return HybridAttachmentSheet.show(
      context: context,
      onOpenCamera: onOpenCamera,
      onPickSystemGallery: onPickGallery,
      onSendMedia: onSendMedia,
      onSelectCategory: (cat) {
        switch (cat) {
          case HybridAttachmentCategory.file:
            onPickFile();
          case HybridAttachmentCategory.location:
            onShareLocation();
          case HybridAttachmentCategory.poll:
            onCreatePoll();
          case HybridAttachmentCategory.profile:
            onShareProfile();
          case HybridAttachmentCategory.game:
            if (onPlayGame != null) {
              onPlayGame();
            } else {
              _showChatGamesPicker(context);
            }
          case HybridAttachmentCategory.gallery:
            break;
        }
      },
    );
  }

  static Future<void> _showChatGamesPicker(BuildContext context) {
    final colors = context.colors;
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(LucideIcons.target, color: colors.questBlue),
              title: Text(
                'Quest HQ',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/quests');
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.flame, color: colors.crimson),
              title: Text(
                'Truth or Dare',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/tod');
              },
            ),
          ],
        ),
      ),
    );
  }
}
