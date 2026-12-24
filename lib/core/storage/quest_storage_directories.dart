import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/platform_storage_channel.dart';

final questStorageDirectoriesProvider = Provider<QuestStorageDirectories>((ref) {
  throw UnimplementedError(
    'questStorageDirectoriesProvider must be overridden in ProviderScope',
  );
});

/// Semantic media & storage categories mapped inside the `Quest/` directory tree.
enum QuestMediaCategory {
  images('Quest Images', 'images'),
  video('Quest Video', 'video'),
  audio('Quest Audio', 'audio'),
  voiceNotes('Quest Voice Notes', 'voice_notes'),
  documents('Quest Documents', 'documents'),
  gifs('Quest Animated Gifs', 'gifs'),
  stickers('Quest Stickers', 'stickers'),
  profilePhotos('Quest Profile Photos', 'profile_photos'),
  stories('.Stories', 'stories'),
  wallpaper('WallPaper', 'wallpaper'),
  thumbs('.Thumbs', 'thumbs'),
  links('.Links', 'links'),
  shared('.Shared', 'shared'),
  trash('.trash', 'trash'),
  backups('Backups', 'backups'),
  databases('Databases', 'databases');

  final String folderName;
  final String dbKey;

  const QuestMediaCategory(this.folderName, this.dbKey);

  static QuestMediaCategory fromDbKey(String key) {
    return QuestMediaCategory.values.firstWhere(
      (c) => c.dbKey == key,
      orElse: () => QuestMediaCategory.documents,
    );
  }
}

/// Manages Quest's structured local directory hierarchy across Android, iOS, and Desktop:
/// - Android: `/storage/emulated/0/Android/media/com.quest.quest/Quest/`
/// - iOS: `<ApplicationDocuments>/Quest/`
/// - Desktop (Windows/macOS/Linux): `<ApplicationSupport>/Quest/`
/// - Web: graceful no-op (`isSupported == false`)
class QuestStorageDirectories {
  final PlatformStorageChannel _channel;
  final Directory? customRootOverride;

  Directory? _rootDir;
  bool _initialized = false;

  QuestStorageDirectories({
    PlatformStorageChannel? channel,
    this.customRootOverride,
  }) : _channel = channel ?? PlatformStorageChannel();

  bool get isSupported => !kIsWeb;
  bool get isInitialized => _initialized;

  /// Root `Quest/` directory. Only valid after [ensureInitialized] on non-Web.
  Directory get rootDir {
    final dir = _rootDir;
    if (dir == null) {
      throw StateError('QuestStorageDirectories.ensureInitialized() not called');
    }
    return dir;
  }

  String get displayRootPath {
    if (kIsWeb || _rootDir == null) return 'Browser Storage (IndexedDB)';
    final raw = _rootDir!.path;
    final androidMarker = 'Android${Platform.pathSeparator}media';
    final idx = raw.indexOf(androidMarker);
    if (idx != -1) return raw.substring(idx);
    return raw;
  }

  /// Bootstraps the full `Quest/` directory tree and `.nomedia` files.
  Future<void> ensureInitialized() async {
    if (kIsWeb) {
      _initialized = true;
      return;
    }
    if (_initialized && _rootDir != null) return;

    _rootDir = await _resolveRootDirectory();
    await _rootDir!.create(recursive: true);

    // Top-level system & backup directories
    final topHiddenDirs = [sharedDir, thumbsDir, trashDir];
    final topVisibleDirs = [backupsDir, databasesDir, mediaDir];

    for (final dir in [...topHiddenDirs, ...topVisibleDirs]) {
      await dir.create(recursive: true);
    }
    for (final dir in topHiddenDirs) {
      await _ensureNomedia(dir);
    }

    // Media subfolders with Sent/ & Private/ (.nomedia)
    final splitMediaDirs = [
      imagesDir,
      videoDir,
      audioDir,
      documentsDir,
      gifsDir,
    ];
    for (final dir in splitMediaDirs) {
      await dir.create(recursive: true);
      final sent = sentSubdir(dir);
      final priv = privateSubdir(dir);
      await sent.create(recursive: true);
      await priv.create(recursive: true);
      await _ensureNomedia(sent);
      await _ensureNomedia(priv);
    }

    // Always-hidden media folders
    final hiddenMediaDirs = [
      linksDir,
      storiesDir,
      stickersDir,
      voiceNotesDir,
    ];
    for (final dir in hiddenMediaDirs) {
      await dir.create(recursive: true);
      await _ensureNomedia(dir);
    }

    // Non-split media folders
    await wallpaperDir.create(recursive: true);
    await profilePhotosDir.create(recursive: true);
    await _ensureNomedia(profilePhotosDir);

    _initialized = true;
  }

  Future<Directory> _resolveRootDirectory() async {
    if (customRootOverride != null) {
      return Directory(p.join(customRootOverride!.path, 'Quest'));
    }
    if (!kIsWeb && Platform.isAndroid) {
      final externalMedia = await _channel.getAndroidExternalMediaDir();
      if (externalMedia != null && externalMedia.isNotEmpty) {
        return Directory(p.join(externalMedia, 'Quest'));
      }
      final docs = await getApplicationDocumentsDirectory();
      return Directory(p.join(docs.path, 'Quest'));
    }
    if (!kIsWeb && Platform.isIOS) {
      final docs = await getApplicationDocumentsDirectory();
      return Directory(p.join(docs.path, 'Quest'));
    }
    // Windows, macOS, Linux — hidden inside ApplicationSupport
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'Quest'));
  }

  Future<void> _ensureNomedia(Directory dir) async {
    try {
      final nomedia = File(p.join(dir.path, '.nomedia'));
      if (!await nomedia.exists()) {
        await nomedia.create(recursive: true);
      }
    } catch (e) {
      debugPrint('[QuestStorageDirectories] Failed creating .nomedia in ${dir.path}: $e');
    }
  }

  // ── Top-level directories ────────────────────────────────────────────────
  Directory get sharedDir => Directory(p.join(rootDir.path, '.Shared'));
  Directory get thumbsDir => Directory(p.join(rootDir.path, '.Thumbs'));
  Directory get trashDir => Directory(p.join(rootDir.path, '.trash'));
  Directory get backupsDir => Directory(p.join(rootDir.path, 'Backups'));
  Directory get databasesDir => Directory(p.join(rootDir.path, 'Databases'));
  Directory get mediaDir => Directory(p.join(rootDir.path, 'Media'));

  // ── Media subdirectories ─────────────────────────────────────────────────
  Directory get linksDir => Directory(p.join(mediaDir.path, '.Links'));
  Directory get storiesDir => Directory(p.join(mediaDir.path, '.Stories'));
  Directory get wallpaperDir => Directory(p.join(mediaDir.path, 'WallPaper'));
  Directory get imagesDir => Directory(p.join(mediaDir.path, 'Quest Images'));
  Directory get videoDir => Directory(p.join(mediaDir.path, 'Quest Video'));
  Directory get audioDir => Directory(p.join(mediaDir.path, 'Quest Audio'));
  Directory get documentsDir =>
      Directory(p.join(mediaDir.path, 'Quest Documents'));
  Directory get gifsDir =>
      Directory(p.join(mediaDir.path, 'Quest Animated Gifs'));
  Directory get stickersDir =>
      Directory(p.join(mediaDir.path, 'Quest Stickers'));
  Directory get profilePhotosDir =>
      Directory(p.join(mediaDir.path, 'Quest Profile Photos'));
  Directory get voiceNotesDir =>
      Directory(p.join(mediaDir.path, 'Quest Voice Notes'));

  Directory sentSubdir(Directory parent) =>
      Directory(p.join(parent.path, 'Sent'));

  Directory privateSubdir(Directory parent) =>
      Directory(p.join(parent.path, 'Private'));

  /// Computes the ISO-8601 week key `YYYYWW` (e.g. `202651`) for voice notes.
  static String isoWeekFolderName([DateTime? date]) {
    final d = (date ?? DateTime.now()).toUtc();
    // ISO week date algorithm: Thursday of the current week determines the ISO year.
    final thursday = d.add(Duration(days: DateTime.thursday - d.weekday));
    final jan4 = DateTime.utc(thursday.year, 1, 4);
    final week1Monday = jan4.subtract(Duration(days: jan4.weekday - 1));
    final weekNumber = (thursday.difference(week1Monday).inDays ~/ 7) + 1;
    final weekStr = weekNumber.toString().padLeft(2, '0');
    return '${thursday.year}$weekStr';
  }

  /// Ensures and returns the weekly subfolder `Quest Voice Notes/YYYYWW/` with `.nomedia`.
  Future<Directory> voiceNotesWeekDir([DateTime? date]) async {
    final weekDir =
        Directory(p.join(voiceNotesDir.path, isoWeekFolderName(date)));
    if (!await weekDir.exists()) {
      await weekDir.create(recursive: true);
    }
    await _ensureNomedia(weekDir);
    return weekDir;
  }

  /// Returns the target directory for a given [category], [isOutgoing], and [isPrivate].
  Future<Directory> resolveTargetDirectory({
    required QuestMediaCategory category,
    bool isOutgoing = false,
    bool isPrivate = true,
    DateTime? timestamp,
  }) async {
    await ensureInitialized();
    switch (category) {
      case QuestMediaCategory.images:
        return _resolveSplitDir(imagesDir, isOutgoing: isOutgoing, isPrivate: isPrivate);
      case QuestMediaCategory.video:
        return _resolveSplitDir(videoDir, isOutgoing: isOutgoing, isPrivate: isPrivate);
      case QuestMediaCategory.audio:
        return _resolveSplitDir(audioDir, isOutgoing: isOutgoing, isPrivate: isPrivate);
      case QuestMediaCategory.documents:
        return _resolveSplitDir(documentsDir, isOutgoing: isOutgoing, isPrivate: isPrivate);
      case QuestMediaCategory.gifs:
        return _resolveSplitDir(gifsDir, isOutgoing: isOutgoing, isPrivate: isPrivate);
      case QuestMediaCategory.voiceNotes:
        return voiceNotesWeekDir(timestamp);
      case QuestMediaCategory.stickers:
        return stickersDir;
      case QuestMediaCategory.profilePhotos:
        return profilePhotosDir;
      case QuestMediaCategory.stories:
        return storiesDir;
      case QuestMediaCategory.wallpaper:
        return wallpaperDir;
      case QuestMediaCategory.thumbs:
        return thumbsDir;
      case QuestMediaCategory.links:
        return linksDir;
      case QuestMediaCategory.shared:
        return sharedDir;
      case QuestMediaCategory.trash:
        return trashDir;
      case QuestMediaCategory.backups:
        return backupsDir;
      case QuestMediaCategory.databases:
        return databasesDir;
    }
  }

  Directory _resolveSplitDir(
    Directory base, {
    required bool isOutgoing,
    required bool isPrivate,
  }) {
    if (isOutgoing) return sentSubdir(base);
    if (isPrivate) return privateSubdir(base);
    return base;
  }

  Directory directoryForCategory(QuestMediaCategory category) {
    switch (category) {
      case QuestMediaCategory.images:
        return imagesDir;
      case QuestMediaCategory.video:
        return videoDir;
      case QuestMediaCategory.audio:
        return audioDir;
      case QuestMediaCategory.voiceNotes:
        return voiceNotesDir;
      case QuestMediaCategory.documents:
        return documentsDir;
      case QuestMediaCategory.gifs:
        return gifsDir;
      case QuestMediaCategory.stickers:
        return stickersDir;
      case QuestMediaCategory.profilePhotos:
        return profilePhotosDir;
      case QuestMediaCategory.stories:
        return storiesDir;
      case QuestMediaCategory.wallpaper:
        return wallpaperDir;
      case QuestMediaCategory.thumbs:
        return thumbsDir;
      case QuestMediaCategory.links:
        return linksDir;
      case QuestMediaCategory.shared:
        return sharedDir;
      case QuestMediaCategory.trash:
        return trashDir;
      case QuestMediaCategory.backups:
        return backupsDir;
      case QuestMediaCategory.databases:
        return databasesDir;
    }
  }

  /// Calculates total bytes stored in each [QuestMediaCategory].
  Future<Map<QuestMediaCategory, int>> calculateStorageBreakdown() async {
    final result = <QuestMediaCategory, int>{
      for (final c in QuestMediaCategory.values) c: 0,
    };
    if (kIsWeb || !_initialized) return result;

    for (final category in QuestMediaCategory.values) {
      result[category] = await directorySizeBytes(directoryForCategory(category));
    }
    return result;
  }

  Future<int> directorySizeBytes(Directory dir) async {
    if (!await dir.exists()) return 0;
    int total = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File && p.basename(entity.path) != '.nomedia') {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  /// Notifies Android's MediaStore if a file was placed in a Gallery-visible folder.
  Future<void> notifyGalleryIfVisible(String filePath, {required bool isVisible}) async {
    if (!isVisible) return;
    await _channel.scanAndroidMediaFile(filePath);
  }
}
