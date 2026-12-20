import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/stories/data/story_cache_manager.dart';

void main() {
  group('StoryStorageManager', () {
    test('sweeps expired story_export_ and CAP_ temp files while keeping fresh ones', () async {
      final tempDir = await Directory.systemTemp.createTemp('quest_story_sweep_');
      try {
        final expiredStory = File('${tempDir.path}/story_export_old.png')
          ..writeAsStringSync('old');
        final expiredCap = File('${tempDir.path}/CAP_old.jpg')
          ..writeAsStringSync('old');
        final freshStory = File('${tempDir.path}/story_export_new.png')
          ..writeAsStringSync('new');
        final unrelatedOld = File('${tempDir.path}/other_file.tmp')
          ..writeAsStringSync('keep');

        final twoDaysAgo = DateTime.now().subtract(const Duration(hours: 48));
        await expiredStory.setLastModified(twoDaysAgo);
        await expiredCap.setLastModified(twoDaysAgo);
        await unrelatedOld.setLastModified(twoDaysAgo);

        final deleted = await StoryStorageManager.sweepExpiredTempExports(
          overrideTempDir: tempDir,
          maxAge: const Duration(hours: 24),
        );

        expect(deleted, 2);
        expect(await expiredStory.exists(), isFalse);
        expect(await expiredCap.exists(), isFalse);
        expect(await freshStory.exists(), isTrue);
        expect(await unrelatedOld.exists(), isTrue);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('purgeTempExport removes target file safely', () async {
      final tempDir = await Directory.systemTemp.createTemp('quest_story_purge_');
      try {
        final target = File('${tempDir.path}/story_export_1.png')
          ..writeAsStringSync('bytes');
        expect(await target.exists(), isTrue);
        await StoryStorageManager.purgeTempExport(target.path);
        expect(await target.exists(), isFalse);
        // Safe when called on non-existent path
        await StoryStorageManager.purgeTempExport('${tempDir.path}/missing.png');
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
