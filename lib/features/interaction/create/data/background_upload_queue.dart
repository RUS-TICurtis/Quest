import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/stories/data/story_cache_manager.dart';

enum UploadJobStatus { idle, uploading, success, failed }

class BackgroundUploadState {
  final UploadJobStatus status;
  final String label;
  final int activeCount;
  final String? errorMessage;

  const BackgroundUploadState({
    this.status = UploadJobStatus.idle,
    this.label = '',
    this.activeCount = 0,
    this.errorMessage,
  });

  BackgroundUploadState copyWith({
    UploadJobStatus? status,
    String? label,
    int? activeCount,
    String? errorMessage,
  }) {
    return BackgroundUploadState(
      status: status ?? this.status,
      label: label ?? this.label,
      activeCount: activeCount ?? this.activeCount,
      errorMessage: errorMessage,
    );
  }
}

/// Manages instant return-to-camera background uploads with single-upload
/// fan-out, transient top status pill state, and guaranteed temp-export cleanup.
class BackgroundUploadQueueNotifier extends Notifier<BackgroundUploadState> {
  @override
  BackgroundUploadState build() => const BackgroundUploadState();

  /// Enqueues an upload task that executes immediately without blocking the UI.
  /// Any [tempExportPath] is automatically purged inside `finally {}`.
  Future<void> enqueue({
    required String label,
    String? tempExportPath,
    required Future<void> Function() task,
  }) async {
    final nextActive = state.activeCount + 1;
    state = BackgroundUploadState(
      status: UploadJobStatus.uploading,
      label: label,
      activeCount: nextActive,
    );

    try {
      await task();
      await StoryStorageManager.purgeTempExport(tempExportPath);
      final remaining = (state.activeCount - 1).clamp(0, 999);
      if (remaining > 0) {
        state = BackgroundUploadState(
          status: UploadJobStatus.uploading,
          label: 'Uploading ($remaining left)…',
          activeCount: remaining,
        );
      } else {
        state = const BackgroundUploadState(
          status: UploadJobStatus.success,
          label: 'Sent!',
          activeCount: 0,
        );
        Future<void>.delayed(const Duration(seconds: 2), () {
          if (state.status == UploadJobStatus.success &&
              state.activeCount == 0) {
            state = const BackgroundUploadState();
          }
        });
      }
    } catch (e) {
      debugPrint('[BackgroundUploadQueue] job failed: $e');
      final remaining = (state.activeCount - 1).clamp(0, 999);
      state = BackgroundUploadState(
        status: remaining > 0
            ? UploadJobStatus.uploading
            : UploadJobStatus.failed,
        label: remaining > 0
            ? 'Uploading ($remaining left)…'
            : 'Upload failed • Tap to view',
        activeCount: remaining,
        errorMessage: "Couldn't complete upload.",
      );
    }
  }

  void dismiss() {
    state = const BackgroundUploadState();
  }
}

final backgroundUploadQueueProvider =
    NotifierProvider<BackgroundUploadQueueNotifier, BackgroundUploadState>(
  BackgroundUploadQueueNotifier.new,
);
