import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

/// WhatsApp/Telegram-style in-bubble upload overlay for pending and failed
/// media messages.
///
/// - [MessageStatus.pending]: centered circular spinner with an `X` button in
///   the middle to pause/cancel the upload.
/// - [MessageStatus.failed]: centered retry icon so the user can tap to retry.
class MediaUploadStatusOverlay extends StatelessWidget {
  final MessageStatus status;
  final VoidCallback? onCancelUpload;
  final VoidCallback? onRetryUpload;

  const MediaUploadStatusOverlay({
    super.key,
    required this.status,
    this.onCancelUpload,
    this.onRetryUpload,
  });

  @override
  Widget build(BuildContext context) {
    if (status != MessageStatus.pending && status != MessageStatus.error) {
      return const SizedBox.shrink();
    }

    final isPending = status == MessageStatus.pending;

    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.32),
        alignment: Alignment.center,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.lightImpact();
            if (isPending) {
              onCancelUpload?.call();
            } else {
              onRetryUpload?.call();
            }
          },
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.68),
              shape: BoxShape.circle,
            ),
            child: isPending
                ? const Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.x,
                        size: 18,
                        color: Colors.white,
                      ),
                    ],
                  )
                : const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        LucideIcons.rotateCw,
                        size: 20,
                        color: Colors.white,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
