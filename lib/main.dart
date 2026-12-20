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

  // Non-blocking initialization for offline-first resilience (4s cap)
  try {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseAnonKey,
    ).timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('Supabase offline/timeout initialization fallback: $e');
  }

  // Run independent local & platform initializers in parallel
  late final SharedPreferences sharedPreferences;
  final storageDirectories = QuestStorageDirectories();
  await Future.wait([
    AppNotificationService().initialize(),
    PushDeviceService.ensureFirebaseInitialized().then((ready) {
      if (ready) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }
    }),
    SharedPreferences.getInstance().then((p) => sharedPreferences = p),
    storageDirectories.ensureInitialized(),
  ]);

  final localStorageService = LocalStorageService(sharedPreferences);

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

  // Non-blocking post-startup maintenance (legacy migration, TTL GC, daily backup)
  unawaited(
    Future<void>.delayed(const Duration(seconds: 3), () async {
      await StorageMigrationService(
        directories: storageDirectories,
        prefs: localStorageService,
      ).runIfNeeded();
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
