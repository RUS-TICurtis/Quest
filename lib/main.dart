import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player_media_kit/video_player_media_kit.dart';
import 'app.dart';
import 'core/env/env.dart';
import 'core/services/app_notification_service.dart';
import 'core/services/push_device_service.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'core/storage/local_storage_service.dart';
import 'core/storage/local_database_service.dart';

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

  final localDatabaseService = LocalDatabaseService();
  await localDatabaseService.init();

  runApp(
    ProviderScope(
      overrides: [
        localStorageServiceProvider.overrideWithValue(
          LocalStorageService(sharedPreferences),
        ),
        localDatabaseProvider.overrideWithValue(localDatabaseService),
      ],
      child: QuestApp(),
    ),
  );
}
