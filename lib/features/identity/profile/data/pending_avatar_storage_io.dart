import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

Future<String?> savePendingAvatarBytes(Uint8List bytes) async {
  Directory avatarDir;
  try {
    final dirs = QuestStorageDirectories();
    await dirs.ensureInitialized();
    avatarDir = dirs.profilePhotosDir;
  } catch (_) {
    final dir = await getApplicationSupportDirectory();
    avatarDir = Directory(p.join(dir.path, 'avatars'));
    if (!await avatarDir.exists()) {
      await avatarDir.create(recursive: true);
    }
  }
  final file = File(
    p.join(
      avatarDir.path,
      'avatar_${DateTime.now().millisecondsSinceEpoch}.png',
    ),
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Uint8List?> readPendingAvatarBytes(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> deletePendingAvatarFile(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}
