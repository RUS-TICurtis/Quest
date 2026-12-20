import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player_media_kit/video_player_media_kit.dart';

import 'app.dart';
import 'core/env/env.dart';
import 'core/services/app_notification_service.dart';
import 'core/services/push_device_service.dart';
import 'core/storage/database/quest_database.dart';
import 'core/storage/local_database_service.dart';
import 'core/storage/local_storage_service.dart';
import 'core/storage/quest_backup_service.dart';
import 'core/storage/quest_garbage_collector.dart';
import 'core/storage/quest_media_storage_service.dart';
import 'core/storage/quest_storage_directories.dart';
import 'core/storage/storage_migration_service.dart';
import 'features/interaction/stories/data/story_cache_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  VideoPlayerMediaKit.ensureInitialized(
    windows: true,
    linux: true,
    macOS: true,
  );

  await Env.init();

  // Non-blocking initialization for offline-first resilience
  try {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseAnonKey,
    );
  } catch (e) {
    debugPrint('Supabase offline initialization fallback: $e');
  }

  // Initialize device notification channels
  await AppNotificationService().initialize();

  // Guarded Firebase / FCM initialization (no-op when platform config is absent)
  final firebaseReady = await PushDeviceService.ensureFirebaseInitialized();
  if (firebaseReady) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  final sharedPreferences = await SharedPreferences.getInstance();
  final localStorageService = LocalStorageService(sharedPreferences);

  // Bootstrap Quest's structured local directory tree (Android/media/com.quest.quest/Quest/)
  final storageDirectories = QuestStorageDirectories();
  await storageDirectories.ensureInitialized();

  // One-time migration of legacy sandbox media & cleanup of obsolete Hive files
  final migrationService = StorageMigrationService(
    directories: storageDirectories,
    prefs: localStorageService,
  );
  await migrationService.runIfNeeded();

  // Unified Drift (SQLite WAL + FTS5) database
  final questDatabase = QuestDatabase();
  final localDatabaseService = LocalDatabaseService(
    database: questDatabase,
    directories: storageDirectories,
  );
  await localDatabaseService.init();

  final mediaStorageService = QuestMediaStorageService(
    directories: storageDirectories,
    database: questDatabase,
    prefs: localStorageService,
  );

  final backupService = QuestBackupService(
    directories: storageDirectories,
    database: questDatabase,
    prefs: localStorageService,
  );

  final garbageCollector = QuestGarbageCollector(
    directories: storageDirectories,
    database: questDatabase,
  );

  // Non-blocking post-startup maintenance (TTL GC + daily rolling backup)
  unawaited(
    Future<void>.delayed(const Duration(seconds: 3), () async {
      await garbageCollector.runMaintenance();
      await StoryStorageManager.sweepExpiredTempExports();
      await backupService.createBackup();
    }),
  );

  runApp(
    ProviderScope(
      overrides: [
        localStorageServiceProvider.overrideWithValue(localStorageService),
        questStorageDirectoriesProvider.overrideWithValue(storageDirectories),
        questDatabaseProvider.overrideWithValue(questDatabase),
        localDatabaseProvider.overrideWithValue(localDatabaseService),
        questMediaStorageProvider.overrideWithValue(mediaStorageService),
        questBackupServiceProvider.overrideWithValue(backupService),
        questGarbageCollectorProvider.overrideWithValue(garbageCollector),
      ],
      child: QuestApp(),
    ),
  );
}
