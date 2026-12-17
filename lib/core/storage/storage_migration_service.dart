import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

/// One-time idempotent startup migration from legacy sandbox folders & Hive files
/// into the structured `Quest/` hierarchy.
class StorageMigrationService {
  final QuestStorageDirectories _dirs;
  final LocalStorageService prefs;

  StorageMigrationService({
    required QuestStorageDirectories directories,
    required this.prefs,
  }) : _dirs = directories;

  Future<void> runIfNeeded() async {
    if (kIsWeb || prefs.isStorageMigrationV1Done) return;
    try {
      await _dirs.ensureInitialized();
      final supportDir = await getApplicationSupportDirectory();

      // 1. Migrate legacy `<AppSupport>/story_media/*` -> `Quest/Media/.Stories/`
      await _moveDirectoryContents(
        Directory(p.join(supportDir.path, 'story_media')),
        _dirs.storiesDir,
      );

      // 2. Migrate legacy `<AppSupport>/avatars/*` -> `Quest/Media/Quest Profile Photos/`
      final legacyAvatarsDir = Directory(p.join(supportDir.path, 'avatars'));
      final pendingAvatar = prefs.getPendingAvatarPath();
      await _moveDirectoryContents(legacyAvatarsDir, _dirs.profilePhotosDir);
      if (pendingAvatar != null &&
          pendingAvatar.startsWith(legacyAvatarsDir.path)) {
        final migratedPath =
            p.join(_dirs.profilePhotosDir.path, p.basename(pendingAvatar));
        if (await File(migratedPath).exists()) {
          await prefs.setPendingAvatarPath(migratedPath);
        }
      }

      // 3. Remove obsolete `.hive` / `.lock` files from `ApplicationDocumentsDirectory`
      await _cleanupLegacyHiveFiles();

      await prefs.setStorageMigrationV1Done();
    } catch (e) {
      debugPrint('[StorageMigrationService] Migration error: $e');
    }
  }

  Future<void> _moveDirectoryContents(Directory source, Directory target) async {
    if (!await source.exists()) return;
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      if (entity is File) {
        final destPath = p.join(target.path, p.basename(entity.path));
        try {
          if (!await File(destPath).exists()) {
            try {
              await entity.rename(destPath);
            } catch (_) {
              await entity.copy(destPath);
              await entity.delete();
            }
          } else {
            await entity.delete();
          }
        } catch (_) {}
      }
    }
    try {
      if (await source.list().isEmpty) {
        await source.delete();
      }
    } catch (_) {}
  }

  Future<void> _cleanupLegacyHiveFiles() async {
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      if (!await docsDir.exists()) return;
      const legacyPrefixes = [
        'chat_rooms',
        'chat_messages',
        'feed_video_cache',
        'profile_cache',
        'story_cache',
      ];
      await for (final entity in docsDir.list(followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path).toLowerCase();
          final isHiveFile = name.endsWith('.hive') || name.endsWith('.lock');
          if (isHiveFile && legacyPrefixes.any(name.startsWith)) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }
}
