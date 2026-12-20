import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

final questMediaStorageProvider = Provider<QuestMediaStorageService>((ref) {
  throw UnimplementedError(
    'questMediaStorageProvider must be overridden in ProviderScope',
  );
});

/// Metadata returned when a media file is persisted or deduplicated on disk.
class StoredMediaRecord {
  final String sha256;
  final String localPath;
  final QuestMediaCategory category;
  final bool isPrivate;
  final int sizeBytes;
  final bool wasDeduplicated;

  const StoredMediaRecord({
    required this.sha256,
    required this.localPath,
    required this.category,
    required this.isPrivate,
    required this.sizeBytes,
    required this.wasDeduplicated,
  });
}

/// Manages content-addressed SHA-256 media persistence, deduplication, Gallery
/// visibility routing, and soft-deletion to `Quest/.trash/`.
class QuestMediaStorageService {
  final QuestStorageDirectories _dirs;
  final QuestDatabase _db;
  final LocalStorageService prefs;

  QuestMediaStorageService({
    required QuestStorageDirectories directories,
    required QuestDatabase database,
    required this.prefs,
  })  : _dirs = directories,
        _db = database;

  /// Computes a streaming SHA-256 hex digest for [file] without buffering huge videos in RAM.
  Future<String> computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Saves [sourceFile] into the appropriate `Quest/Media/...` folder with SHA-256 deduplication.
  Future<StoredMediaRecord?> saveFile({
    required File sourceFile,
    required QuestMediaCategory category,
    required String ownerType,
    required String ownerId,
    String? roomId,
    bool isOutgoing = false,
    String? remoteUrl,
    String? preferredExtension,
    DateTime? timestamp,
  }) async {
    if (kIsWeb || !await sourceFile.exists()) return null;
    await _dirs.ensureInitialized();

    final hash = await computeFileSha256(sourceFile);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // 1. Check SHA-256 index for an existing non-trashed physical file
    final existing = await (_db.select(_db.mediaIndex)
          ..where((t) => t.sha256.equals(hash)))
        .getSingleOrNull();

    if (existing != null &&
        existing.trashedAtMs == null &&
        await File(existing.localPath).exists()) {
      await _attachReference(
        sha256: hash,
        ownerType: ownerType,
        ownerId: ownerId,
        roomId: roomId,
        nowMs: nowMs,
      );
      return StoredMediaRecord(
        sha256: hash,
        localPath: existing.localPath,
        category: QuestMediaCategory.fromDbKey(existing.category),
        isPrivate: existing.isPrivate,
        sizeBytes: existing.sizeBytes,
        wasDeduplicated: true,
      );
    }

    // 2. Determine Gallery visibility (Private by default for Images/Video)
    final galleryVisible = !isOutgoing &&
        (category == QuestMediaCategory.images ||
            category == QuestMediaCategory.video) &&
        prefs.shouldShowMediaInGallery(roomId: roomId);
    final isPrivate = !galleryVisible;

    final targetDir = await _dirs.resolveTargetDirectory(
      category: category,
      isOutgoing: isOutgoing,
      isPrivate: isPrivate,
      timestamp: timestamp,
    );

    final ext = _resolveExtension(sourceFile.path, preferredExtension, category);
    final shortHash = hash.substring(0, 12);
    final safePrefix = category.dbKey.toUpperCase();
    final fileName = 'QUEST_${safePrefix}_$shortHash$ext';
    final destPath = p.join(targetDir.path, fileName);

    if (sourceFile.path != destPath) {
      await sourceFile.copy(destPath);
    }

    final sizeBytes = await File(destPath).length();

    await _db.transaction(() async {
      await _db.into(_db.mediaIndex).insertOnConflictUpdate(
            MediaIndexCompanion(
              sha256: Value(hash),
              localPath: Value(destPath),
              remoteUrl: Value(remoteUrl),
              category: Value(category.dbKey),
              isPrivate: Value(isPrivate),
              sizeBytes: Value(sizeBytes),
              refCount: const Value(1),
              createdAtMs: Value(nowMs),
              lastAccessedAtMs: Value(nowMs),
              trashedAtMs: const Value(null),
            ),
          );
      await _db.into(_db.mediaRefs).insert(
            MediaRefsCompanion(
              sha256: Value(hash),
              ownerType: Value(ownerType),
              ownerId: Value(ownerId),
              roomId: Value(roomId),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    });

    await _dirs.notifyGalleryIfVisible(destPath, isVisible: galleryVisible);

    return StoredMediaRecord(
      sha256: hash,
      localPath: destPath,
      category: category,
      isPrivate: isPrivate,
      sizeBytes: sizeBytes,
      wasDeduplicated: false,
    );
  }

  /// Looks up a previously downloaded file by [remoteUrl], or downloads it into
  /// `Quest/.Shared/` first, hashes it, and commits it via [saveFile].
  Future<StoredMediaRecord?> downloadAndStore({
    required String remoteUrl,
    required QuestMediaCategory category,
    required String ownerType,
    required String ownerId,
    String? roomId,
    String? preferredExtension,
    Map<String, String>? headers,
  }) async {
    if (kIsWeb || remoteUrl.isEmpty) return null;
    await _dirs.ensureInitialized();

    // Fast path: already indexed by remoteUrl and present on disk
    final byUrl = await (_db.select(_db.mediaIndex)
          ..where((t) => t.remoteUrl.equals(remoteUrl))
          ..limit(1))
        .getSingleOrNull();
    if (byUrl != null &&
        byUrl.trashedAtMs == null &&
        await File(byUrl.localPath).exists()) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await _attachReference(
        sha256: byUrl.sha256,
        ownerType: ownerType,
        ownerId: ownerId,
        roomId: roomId,
        nowMs: nowMs,
      );
      return StoredMediaRecord(
        sha256: byUrl.sha256,
        localPath: byUrl.localPath,
        category: QuestMediaCategory.fromDbKey(byUrl.category),
        isPrivate: byUrl.isPrivate,
        sizeBytes: byUrl.sizeBytes,
        wasDeduplicated: true,
      );
    }

    // Download into `.Shared/` staging file first
    final stagingFile = File(
      p.join(
        _dirs.sharedDir.path,
        'dl_${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    try {
      final client = HttpClient();
      try {
        final req = await client.getUrl(Uri.parse(remoteUrl));
        headers?.forEach((k, v) => req.headers.set(k, v));
        final res = await req.close();
        if (res.statusCode != 200) return null;
        final sink = stagingFile.openWrite();
        await res.pipe(sink);
      } finally {
        client.close();
      }

      if (!await stagingFile.exists() || await stagingFile.length() == 0) {
        return null;
      }

      return await saveFile(
        sourceFile: stagingFile,
        category: category,
        ownerType: ownerType,
        ownerId: ownerId,
        roomId: roomId,
        isOutgoing: false,
        remoteUrl: remoteUrl,
        preferredExtension: preferredExtension ?? _extFromUrl(remoteUrl),
      );
    } catch (e) {
      debugPrint('[QuestMediaStorageService] downloadAndStore failed: $e');
      return null;
    } finally {
      try {
        if (await stagingFile.exists()) {
          await stagingFile.delete();
        }
      } catch (_) {}
    }
  }

  /// Releases a logical owner reference. When `ref_count` hits 0, moves the
  /// physical file into `Quest/.trash/` for 30-day soft-delete retention.
  Future<void> releaseMediaRef({
    required String ownerType,
    required String ownerId,
  }) async {
    if (kIsWeb) return;
    final refs = await (_db.select(_db.mediaRefs)
          ..where((t) =>
              t.ownerType.equals(ownerType) & t.ownerId.equals(ownerId)))
        .get();
    if (refs.isEmpty) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final refRow in refs) {
      await (_db.delete(_db.mediaRefs)
            ..where((t) =>
                t.sha256.equals(refRow.sha256) &
                t.ownerType.equals(ownerType) &
                t.ownerId.equals(ownerId)))
          .go();

      final remaining = await (_db.select(_db.mediaRefs)
            ..where((t) => t.sha256.equals(refRow.sha256)))
          .get();

      if (remaining.isEmpty) {
        await _moveToTrash(refRow.sha256, nowMs);
      } else {
        await (_db.update(_db.mediaIndex)
              ..where((t) => t.sha256.equals(refRow.sha256)))
            .write(MediaIndexCompanion(refCount: Value(remaining.length)));
      }
    }
  }

  Future<void> _attachReference({
    required String sha256,
    required String ownerType,
    required String ownerId,
    required String? roomId,
    required int nowMs,
  }) async {
    await _db.transaction(() async {
      await _db.into(_db.mediaRefs).insert(
            MediaRefsCompanion(
              sha256: Value(sha256),
              ownerType: Value(ownerType),
              ownerId: Value(ownerId),
              roomId: Value(roomId),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      final count = (await (_db.select(_db.mediaRefs)
                ..where((t) => t.sha256.equals(sha256)))
              .get())
          .length;
      await (_db.update(_db.mediaIndex)..where((t) => t.sha256.equals(sha256)))
          .write(
        MediaIndexCompanion(
          refCount: Value(count),
          lastAccessedAtMs: Value(nowMs),
        ),
      );
    });
  }

  Future<void> _moveToTrash(String hash, int nowMs) async {
    final entry = await (_db.select(_db.mediaIndex)
          ..where((t) => t.sha256.equals(hash)))
        .getSingleOrNull();
    if (entry == null) return;

    String newPath = entry.localPath;
    try {
      await _dirs.ensureInitialized();
      final src = File(entry.localPath);
      if (await src.exists()) {
        final trashPath = p.join(_dirs.trashDir.path, p.basename(entry.localPath));
        try {
          await src.rename(trashPath);
        } catch (_) {
          await src.copy(trashPath);
          await src.delete();
        }
        newPath = trashPath;
      }
    } catch (e) {
      debugPrint('[QuestMediaStorageService] moveToTrash failed: $e');
    }

    await (_db.update(_db.mediaIndex)..where((t) => t.sha256.equals(hash)))
        .write(
      MediaIndexCompanion(
        localPath: Value(newPath),
        refCount: const Value(0),
        trashedAtMs: Value(nowMs),
      ),
    );
  }

  String _resolveExtension(
    String sourcePath,
    String? preferred,
    QuestMediaCategory category,
  ) {
    if (preferred != null && preferred.trim().isNotEmpty) {
      return preferred.startsWith('.') ? preferred : '.$preferred';
    }
    final raw = p.extension(sourcePath).toLowerCase();
    if (raw.isNotEmpty && raw != '.tmp') return raw;
    switch (category) {
      case QuestMediaCategory.images:
      case QuestMediaCategory.profilePhotos:
      case QuestMediaCategory.wallpaper:
      case QuestMediaCategory.thumbs:
      case QuestMediaCategory.links:
        return '.jpg';
      case QuestMediaCategory.video:
      case QuestMediaCategory.stories:
        return '.mp4';
      case QuestMediaCategory.voiceNotes:
        return '.m4a';
      case QuestMediaCategory.audio:
        return '.mp3';
      case QuestMediaCategory.gifs:
        return '.gif';
      case QuestMediaCategory.stickers:
        return '.webp';
      default:
        return '.bin';
    }
  }

  String? _extFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final ext = p.extension(uri.path).toLowerCase();
    if (ext.isEmpty || ext.length > 6) return null;
    return ext;
  }
}
