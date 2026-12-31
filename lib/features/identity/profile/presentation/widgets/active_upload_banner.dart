import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/background_upload_queue.dart';

/// Compact live banner displaying active background upload progress or failure
/// inside Manage Uploads.
class ActiveUploadBanner extends StatelessWidget {
  final BackgroundUploadState state;
  final VoidCallback onDismiss;

  const ActiveUploadBanner({
    super.key,
    required this.state,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = switch (state.status) {
      UploadJobStatus.success => AppColors.emerald,
      UploadJobStatus.failed => colors.crimson,
      _ => colors.questBlue,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          if (state.status == UploadJobStatus.uploading)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: accent),
            )
          else
            Icon(
              state.status == UploadJobStatus.success
                  ? LucideIcons.circleCheck
                  : LucideIcons.circleAlert,
              size: 16,
              color: accent,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              state.label.isNotEmpty ? state.label : 'Uploading…',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (state.status != UploadJobStatus.uploading)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              icon: Icon(LucideIcons.x, size: 16, color: colors.textMuted),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
