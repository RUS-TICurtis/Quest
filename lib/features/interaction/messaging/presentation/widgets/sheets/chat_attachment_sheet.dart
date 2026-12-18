import 'package:flutter/material.dart';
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
          case HybridAttachmentCategory.gallery:
            break;
        }
      },
    );
  }
}
