import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_garbage_collector.dart';
import 'package:quest/core/storage/quest_media_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempRoot;
  late QuestStorageDirectories dirs;
  late QuestDatabase db;
  late LocalStorageService prefs;
  late QuestMediaStorageService mediaStorage;
  late QuestGarbageCollector gc;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    prefs = LocalStorageService(sp);

    tempRoot = await Directory.systemTemp.createTemp('quest_media_gc_test_');
    dirs = QuestStorageDirectories(customRootOverride: tempRoot);
    await dirs.ensureInitialized();

    db = QuestDatabase(NativeDatabase.memory());
    mediaStorage = QuestMediaStorageService(
      directories: dirs,
      database: db,
      prefs: prefs,
    );
    gc = QuestGarbageCollector(directories: dirs, database: db);
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('deduplicates identical files via SHA-256 and routes Private by default', () async {
    final sample = File(p.join(tempRoot.path, 'photo_a.jpg'));
    await sample.writeAsBytes([1, 2, 3, 4, 5, 6, 7, 8]);

    // Default global setting is Private -> saved inside Quest Images/Private/
    final first = await mediaStorage.saveFile(
      sourceFile: sample,
      category: QuestMediaCategory.images,
      ownerType: 'chat_message',
      ownerId: 'msg_1',
      roomId: 'room_1',
    );
    expect(first, isNotNull);
    expect(first!.isPrivate, isTrue);
    expect(first.wasDeduplicated, isFalse);
    expect(first.localPath, contains('Private'));

    // Saving the exact same content for a second message deduplicates to 1 physical file
    final second = await mediaStorage.saveFile(
      sourceFile: sample,
      category: QuestMediaCategory.images,
      ownerType: 'chat_message',
      ownerId: 'msg_2',
      roomId: 'room_2',
    );
    expect(second, isNotNull);
    expect(second!.wasDeduplicated, isTrue);
    expect(second.sha256, first.sha256);
    expect(second.localPath, first.localPath);

    // Releasing first ref keeps file intact; releasing second moves file to .trash/
    await mediaStorage.releaseMediaRef(ownerType: 'chat_message', ownerId: 'msg_1');
    expect(await File(first.localPath).exists(), isTrue);

    await mediaStorage.releaseMediaRef(ownerType: 'chat_message', ownerId: 'msg_2');
    expect(await File(first.localPath).exists(), isFalse);
    final trashFiles = await dirs.trashDir
        .list()
        .where((e) => e is File && p.basename(e.path) != '.nomedia')
        .toList();
    expect(trashFiles.length, 1);
  });

  test('per-chat Show in Gallery override routes incoming images out of Private/', () async {
    await prefs.setRoomMediaVisibility('room_public', 'show');

    final sample = File(p.join(tempRoot.path, 'public_photo.jpg'));
    await sample.writeAsBytes([9, 8, 7, 6, 5, 4]);

    final stored = await mediaStorage.saveFile(
      sourceFile: sample,
      category: QuestMediaCategory.images,
      ownerType: 'chat_message',
      ownerId: 'msg_pub',
      roomId: 'room_public',
    );
    expect(stored, isNotNull);
    expect(stored!.isPrivate, isFalse);
    expect(stored.localPath, isNot(contains('Private')));
    expect(stored.localPath, contains('Quest Images'));
  });

  test('garbage collector purges expired .Stories (>24h) and .trash (>30d)', () async {
    final oldStory = File(p.join(dirs.storiesDir.path, 'old_story.mp4'));
    await oldStory.writeAsBytes([1, 2, 3]);
    await oldStory.setLastModified(
      DateTime.now().subtract(const Duration(hours: 30)),
    );

    final oldTrash = File(p.join(dirs.trashDir.path, 'old_deleted.jpg'));
    await oldTrash.writeAsBytes([4, 5, 6, 7]);
    await oldTrash.setLastModified(
      DateTime.now().subtract(const Duration(days: 35)),
    );

    final report = await gc.runMaintenance();
    expect(report.deletedStoriesCount, 1);
    expect(report.purgedTrashCount, 1);
    expect(await oldStory.exists(), isFalse);
    expect(await oldTrash.exists(), isFalse);
  });
}
