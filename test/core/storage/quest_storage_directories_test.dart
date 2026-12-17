import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quest/core/storage/quest_storage_directories.dart';

void main() {
  late Directory tempRoot;
  late QuestStorageDirectories dirs;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('quest_storage_dirs_test_');
    dirs = QuestStorageDirectories(customRootOverride: tempRoot);
    await dirs.ensureInitialized();
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('bootstraps complete Quest/ directory tree with .nomedia files', () async {
    expect(await dirs.rootDir.exists(), isTrue);
    expect(await dirs.sharedDir.exists(), isTrue);
    expect(await dirs.thumbsDir.exists(), isTrue);
    expect(await dirs.trashDir.exists(), isTrue);
    expect(await dirs.backupsDir.exists(), isTrue);
    expect(await dirs.databasesDir.exists(), isTrue);
    expect(await dirs.mediaDir.exists(), isTrue);

    // System hidden folders must have .nomedia
    for (final dir in [dirs.sharedDir, dirs.thumbsDir, dirs.trashDir]) {
      expect(
        await File(p.join(dir.path, '.nomedia')).exists(),
        isTrue,
        reason: 'Missing .nomedia in ${dir.path}',
      );
    }

    // Split media folders have Sent/ and Private/ with .nomedia, while root has no .nomedia
    for (final base in [
      dirs.imagesDir,
      dirs.videoDir,
      dirs.audioDir,
      dirs.documentsDir,
      dirs.gifsDir,
    ]) {
      expect(await base.exists(), isTrue);
      expect(await File(p.join(base.path, '.nomedia')).exists(), isFalse);
      expect(
        await File(p.join(dirs.sentSubdir(base).path, '.nomedia')).exists(),
        isTrue,
      );
      expect(
        await File(p.join(dirs.privateSubdir(base).path, '.nomedia')).exists(),
        isTrue,
      );
    }

    // Always-hidden media folders must have .nomedia
    for (final dir in [
      dirs.linksDir,
      dirs.storiesDir,
      dirs.stickersDir,
      dirs.voiceNotesDir,
      dirs.profilePhotosDir,
    ]) {
      expect(await File(p.join(dir.path, '.nomedia')).exists(), isTrue);
    }
  });

  test('computes ISO-8601 YYYYWW voice note subfolder with .nomedia', () async {
    // 2026-12-17 is ISO week 51 of 2026
    final weekName =
        QuestStorageDirectories.isoWeekFolderName(DateTime.utc(2026, 12, 17));
    expect(weekName, '202651');

    final weekDir = await dirs.voiceNotesWeekDir(DateTime.utc(2026, 12, 17));
    expect(await weekDir.exists(), isTrue);
    expect(p.basename(weekDir.path), '202651');
    expect(await File(p.join(weekDir.path, '.nomedia')).exists(), isTrue);
  });
}
