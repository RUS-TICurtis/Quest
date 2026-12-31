import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/create/data/background_upload_queue.dart';

/// Non-blocking floating top status pill shown on `CreateScreen` while
/// background uploads run (`Sending...` -> `Sent!` -> auto-fade).
class UploadStatusPill extends ConsumerWidget {
  const UploadStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploadState = ref.watch(backgroundUploadQueueProvider);
    final isVisible = uploadState.status != UploadJobStatus.idle;
    final colors = context.colors;

    final Color accent = switch (uploadState.status) {
      UploadJobStatus.success => const Color(0xFF10B981),
      UploadJobStatus.failed => colors.crimson,
      _ => colors.questBlue,
    };

    return IgnorePointer(
      ignoring: uploadState.status != UploadJobStatus.failed,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        offset: isVisible ? Offset.zero : const Offset(0, -1.2),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: isVisible ? 1.0 : 0.0,
          child: Center(
            child: GestureDetector(
              onTap: uploadState.status == UploadJobStatus.failed
                  ? () {
                      ref
                          .read(backgroundUploadQueueProvider.notifier)
                          .dismiss();
                      context.push('/profile/videos');
                    }
                  : null,
              child: Container(
                margin: const EdgeInsets.only(top: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.55),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (uploadState.status == UploadJobStatus.uploading)
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    else
                      Icon(
                        uploadState.status == UploadJobStatus.success
                            ? LucideIcons.circleCheck
                            : LucideIcons.circleAlert,
                        size: 15,
                        color: accent,
                      ),
                    const SizedBox(width: 8),
                    Text(
                      uploadState.label.isNotEmpty
                          ? uploadState.label
                          : 'Sending...',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
