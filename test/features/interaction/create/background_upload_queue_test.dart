import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/create/data/background_upload_queue.dart';

void main() {
  group('BackgroundUploadQueueNotifier', () {
    test('transitions uploading -> success and purges temp file in finally', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final tempDir = await Directory.systemTemp.createTemp('quest_upload_q_');
      final tempFile = File('${tempDir.path}/story_export_test.png')
        ..writeAsStringSync('data');

      try {
        final notifier = container.read(backgroundUploadQueueProvider.notifier);
        await notifier.enqueue(
          label: 'Sending...',
          tempExportPath: tempFile.path,
          task: () async {
            expect(
              container.read(backgroundUploadQueueProvider).status,
              UploadJobStatus.uploading,
            );
          },
        );

        expect(
          container.read(backgroundUploadQueueProvider).status,
          UploadJobStatus.success,
        );
        expect(await tempFile.exists(), isFalse);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('transitions uploading -> failed and still purges temp file', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final tempDir = await Directory.systemTemp.createTemp('quest_upload_err_');
      final tempFile = File('${tempDir.path}/story_export_err.png')
        ..writeAsStringSync('data');

      try {
        final notifier = container.read(backgroundUploadQueueProvider.notifier);
        await notifier.enqueue(
          label: 'Sending...',
          tempExportPath: tempFile.path,
          task: () async => throw Exception('network down'),
        );

        expect(
          container.read(backgroundUploadQueueProvider).status,
          UploadJobStatus.failed,
        );
        expect(await tempFile.exists(), isFalse);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
