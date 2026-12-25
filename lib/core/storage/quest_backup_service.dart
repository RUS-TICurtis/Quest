import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/core/storage/database/quest_database_connection.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';

final questBackupServiceProvider = Provider<QuestBackupService>((ref) {
  throw UnimplementedError(
    'questBackupServiceProvider must be overridden in ProviderScope',
  );
});

/// Pluggable codec interface so AES-256 encryption can be swapped in later
/// without modifying the backup or restore pipeline.
abstract class BackupCodec {
  String get dbFileExtension;
  String get settingsFileExtension;
  Future<Uint8List> encode(Uint8List plainBytes);
  Future<Uint8List> decode(Uint8List encodedBytes);
}

/// Unencrypted passthrough codec used during active development.
class PlainBackupCodec implements BackupCodec {
  const PlainBackupCodec();

  @override
  String get dbFileExtension => '.db';

  @override
  String get settingsFileExtension => '.json';

  @override
  Future<Uint8List> encode(Uint8List plainBytes) async => plainBytes;

  @override
  Future<Uint8List> decode(Uint8List encodedBytes) async => encodedBytes;
}

class BackupResult {
  final bool succeeded;
  final bool skipped;
  final String? databaseBackupPath;
  final String? settingsBackupPath;
  final DateTime? timestamp;

  const BackupResult({
    required this.succeeded,
    this.skipped = false,
    this.databaseBackupPath,
    this.settingsBackupPath,
    this.timestamp,
  });
}

/// Creates rolling 7-day SQLite backups in `Quest/Databases/` and settings
/// snapshots in `Quest/Backups/`.
class QuestBackupService {
  static const Duration autoBackupInterval = Duration(hours: 24);
  static const int maxRollingBackups = 7;

  final QuestStorageDirectories _dirs;
  final QuestDatabase _db;
  final LocalStorageService prefs;
  final BackupCodec codec;

  QuestBackupService({
    required QuestStorageDirectories directories,
    required QuestDatabase database,
    required this.prefs,
    this.codec = const PlainBackupCodec(),
  })  : _dirs = directories,
        _db = database;

  Future<({Directory dbDir, Directory settingsDir})> _resolvePrivateDirs() async {
    final privateSupport = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(privateSupport.path, 'Backups', 'db'));
    final settingsDir =
        Directory(p.join(privateSupport.path, 'Backups', 'settings'));
    await dbDir.create(recursive: true);
    await settingsDir.create(recursive: true);
    return (dbDir: dbDir, settingsDir: settingsDir);
  }

  /// Creates a local backup. Skips if [force] is false and a backup already ran
  /// within the last 24 hours.
  Future<BackupResult> createBackup({bool force = false}) async {
    if (kIsWeb) return const BackupResult(succeeded: false, skipped: true);

    final now = DateTime.now();
    if (!force) {
      final lastMs = prefs.lastLocalBackupAtMs;
      if (lastMs != null) {
        final elapsed = now.millisecondsSinceEpoch - lastMs;
        if (elapsed < autoBackupInterval.inMilliseconds) {
          return const BackupResult(succeeded: true, skipped: true);
        }
      }
    }

    try {
      await _dirs.ensureInitialized();
      // Keep unencrypted backups inside app-private storage rather than
      // shared external media folders until AES-256 BackupCodec is active.
      final privateDirs = await _resolvePrivateDirs();
      final privateDbDir = privateDirs.dbDir;
      final privateSettingsDir = privateDirs.settingsDir;

      final ext = codec.dbFileExtension;
      final latestDbPath = p.join(privateDbDir.path, 'queststore$ext');
      final dateStamp = DateFormat('yyyy-MM-dd').format(now);
      final datedDbPath =
          p.join(privateDbDir.path, 'queststore-$dateStamp$ext');

      final copied = await _db.checkpointAndCopyTo(latestDbPath);
      if (copied && await File(latestDbPath).exists()) {
        final rawBytes = await File(latestDbPath).readAsBytes();
        final encoded = await codec.encode(rawBytes);
        await File(latestDbPath).writeAsBytes(encoded, flush: true);
        await File(datedDbPath).writeAsBytes(encoded, flush: true);
      }

      await _pruneOldRollingBackups(privateDbDir, ext);

      // Settings snapshot
      final settingsPath = p.join(
        privateSettingsDir.path,
        'settings_backup${codec.settingsFileExtension}',
      );
      final jsonBytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ')
              .convert(prefs.exportSettingsBackupMap()),
        ),
      );
      final encodedSettings = await codec.encode(jsonBytes);
      await File(settingsPath).writeAsBytes(encodedSettings, flush: true);

      await prefs.setLastLocalBackupAtMs(now.millisecondsSinceEpoch);

      return BackupResult(
        succeeded: true,
        databaseBackupPath: copied ? latestDbPath : null,
        settingsBackupPath: settingsPath,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('[QuestBackupService] createBackup failed: $e');
      return const BackupResult(succeeded: false);
    }
  }

  /// Restores the latest `settings_backup.json` and `queststore.db` snapshot.
  /// Returns true if at least one artifact was restored.
  Future<bool> restoreLatestBackup() async {
    if (kIsWeb) return false;
    bool restoredAny = false;
    try {
      await _dirs.ensureInitialized();
      final privateDirs = await _resolvePrivateDirs();

      // 1. Restore settings (private storage first, legacy fallback)
      final privateSettings = File(
        p.join(
          privateDirs.settingsDir.path,
          'settings_backup${codec.settingsFileExtension}',
        ),
      );
      final legacySettings = File(
        p.join(
          _dirs.backupsDir.path,
          'settings_backup${codec.settingsFileExtension}',
        ),
      );
      final settingsFile =
          await privateSettings.exists() ? privateSettings : legacySettings;
      if (await settingsFile.exists()) {
        final decoded = await codec.decode(await settingsFile.readAsBytes());
        final map = jsonDecode(utf8.decode(decoded));
        if (map is Map<String, dynamic>) {
          await prefs.importSettingsBackupMap(map);
          restoredAny = true;
        }
      }

      // 2. Restore SQLite database file (private storage first, legacy fallback)
      final privateDb = File(
        p.join(privateDirs.dbDir.path, 'queststore${codec.dbFileExtension}'),
      );
      final legacyDb = File(
        p.join(_dirs.databasesDir.path, 'queststore${codec.dbFileExtension}'),
      );
      final dbBackupFile = await privateDb.exists() ? privateDb : legacyDb;
      final liveDbFile = await resolveQuestDatabaseFile();
      if (await dbBackupFile.exists() && liveDbFile != null) {
        final decodedDb = await codec.decode(await dbBackupFile.readAsBytes());
        await _db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
        await liveDbFile.writeAsBytes(decodedDb, flush: true);
        restoredAny = true;
      }
    } catch (e) {
      debugPrint('[QuestBackupService] restoreLatestBackup failed: $e');
    }
    return restoredAny;
  }

  Future<void> _pruneOldRollingBackups(Directory dbDir, String ext) async {
    try {
      final datedFiles = <File>[];
      await for (final entity in dbDir.list(followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path);
          if (name.startsWith('queststore-') && name.endsWith(ext)) {
            datedFiles.add(entity);
          }
        }
      }
      datedFiles.sort(
        (a, b) => p.basename(b.path).compareTo(p.basename(a.path)),
      );
      if (datedFiles.length > maxRollingBackups) {
        for (final stale in datedFiles.sublist(maxRollingBackups)) {
          try {
            await stale.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
