import 'dart:async';
import 'dart:ui';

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Global crash & uncaught async error hooks for release stability.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('[FlutterError] ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('[UncaughtError] $error');
    debugPrintStack(stackTrace: stack);
    return true;
  };

  try {
    VideoPlayerMediaKit.ensureInitialized(
      windows: true,
      linux: true,
      macOS: true,
    );
  } catch (error, stackTrace) {
    // Media playback must not prevent the core application from starting.
    debugPrint('[Startup] MediaKit initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  await _bootstrapQuest();
}

/// Initializes required application services before exposing providers that
/// depend on them. Optional platform services are deliberately best-effort.
Future<void> _bootstrapQuest() async {
  try {
    await Env.init();

    // Supabase client construction is required by authRepositoryProvider.
    // Do not continue into runApp with an uninitialized singleton, and do not
    // apply a timeout that can leave initialization running in the background.
    if (!_hasSupabaseClient()) {
      await Supabase.initialize(
        url: Env.supabaseUrl,
        publishableKey: Env.supabaseAnonKey,
      );
    }

    final storageDirectories = QuestStorageDirectories();
    late final SharedPreferences sharedPreferences;

    await Future.wait<void>([
      SharedPreferences.getInstance().then((prefs) {
        sharedPreferences = prefs;
      }),
      storageDirectories.ensureInitialized(),
    ]);

    // Notifications and FCM are optional. Their native setup must not hold
    // the first frame hostage or prevent offline use of the core app.
    unawaited(
      AppNotificationService()
          .initialize()
          .timeout(const Duration(seconds: 5))
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint('[Startup] Notifications unavailable: $error');
      }),
    );

    unawaited(
      PushDeviceService.ensureFirebaseInitialized().then((ready) {
        if (ready) {
          FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler,
          );
        }
      }).catchError((Object error, StackTrace stackTrace) {
        debugPrint('[Startup] Firebase messaging unavailable: $error');
      }),
    );

    final localStorageService = LocalStorageService(sharedPreferences);

    // The local database is required by several core providers. If it cannot
    // be opened or migrated, show a retry screen instead of building a
    // partially initialized provider graph.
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

    // Maintenance is intentionally deferred and isolated from startup.
    unawaited(
      Future<void>.delayed(const Duration(seconds: 3), () async {
        try {
          await StorageMigrationService(
            directories: storageDirectories,
            prefs: localStorageService,
          ).runIfNeeded();
          await garbageCollector.runMaintenance();
          await StoryStorageManager.sweepExpiredTempExports();
          await backupService.createBackup();
        } catch (error, stackTrace) {
          debugPrint('[Startup] Deferred maintenance failed: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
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
        child: const QuestApp(),
      ),
    );
  } catch (error, stackTrace) {
    debugPrint('[Startup] Required initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    runApp(_StartupFailureApp(onRetry: _bootstrapQuest));
  }
}

bool _hasSupabaseClient() {
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
}

/// A recoverable startup state for required initialization failures. This
/// avoids constructing the app's provider graph with missing dependencies.
class _StartupFailureApp extends StatefulWidget {
  const _StartupFailureApp({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  State<_StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<_StartupFailureApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await widget.onRetry();
    if (mounted) {
      setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      'Quest could not start',
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'A required service did not initialize. Check your '
                      'device and configuration, then try again.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _retrying ? null : _retry,
                      child: Text(_retrying ? 'Retrying…' : 'Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
