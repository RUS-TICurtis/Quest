import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/services/windows_toast_helper_stub.dart'
    if (dart.library.io) 'package:quest/core/services/windows_toast_helper.dart';

class InAppChatNotification {
  final String? roomId;
  final String senderName;
  final String preview;

  const InAppChatNotification({
    this.roomId,
    required this.senderName,
    required this.preview,
  });
}

/// Central service for dispatching device-level local notifications.
///
/// Channels:
/// - `quest_uploads`  – video upload progress and completion
/// - `quest_chat`     – chat message alerts
/// - `quest_general`  – quests, level-ups, general updates
class AppNotificationService {
  static final AppNotificationService _instance =
      AppNotificationService._internal();

  factory AppNotificationService() => _instance;
  AppNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<InAppChatNotification> _inAppChatController =
      StreamController<InAppChatNotification>.broadcast();
  final StreamController<String> _notificationTapController =
      StreamController<String>.broadcast();
  String? _pendingLaunchRoute;

  Stream<InAppChatNotification> get inAppChatStream =>
      _inAppChatController.stream;
  Stream<String> get notificationTapStream =>
      _notificationTapController.stream;

  /// Consumes any cold-start route captured when the app was launched from a
  /// local notification tap.
  String? consumePendingLaunchRoute() {
    final route = _pendingLaunchRoute;
    _pendingLaunchRoute = null;
    return route;
  }

  /// Normalizes a raw local-notification payload into a safe GoRouter route.
  ///
  /// Supports internal paths (`/connect/:id`, `/call/:id`, `/notifications`),
  /// JSON-encoded [PushPayload] strings, and legacy bare `roomId` strings.
  static String? normalizeTapPayload(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('{')) {
      final parsed = PushPayload.tryParseJson(trimmed);
      if (parsed != null) {
        return parsed.resolveRoute();
      }
      return null;
    }

    if (PushPayload.isSafeAppRoute(trimmed)) {
      return trimmed;
    }

    if (trimmed.startsWith('//') ||
        trimmed.contains('://') ||
        trimmed.contains('\\')) {
      return null;
    }

    // Legacy bare roomId payload passed by earlier showChatMessage versions.
    return '/connect/$trimmed';
  }

  /// Handles tap responses from [FlutterLocalNotificationsPlugin].
  void handleNotificationResponse(NotificationResponse response) {
    final route = normalizeTapPayload(response.payload);
    if (route != null && !_notificationTapController.isClosed) {
      _notificationTapController.add(route);
    }
  }

  bool _initialized = false;

  // ─── Notification Channel IDs ────────────────────────────────────────────
  static const String _uploadChannelId = 'quest_uploads';
  static const String _chatChannelId = 'quest_chat';
  static const String _generalChannelId = 'quest_general';

  // ─── Notification IDs ────────────────────────────────────────────────────
  static const int uploadProgressId = 1;
  static const int uploadCompleteId = 2;
  static const int chatId = 3;
  static const int generalId = 4;

  /// Must be called once during [main] before [runApp].
  Future<void> initialize() async {
    if (_initialized) return;

    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
      _initialized = true;
      debugPrint('[AppNotificationService] Skipped for web / Windows platform.');
      return;
    }

    const androidInit = AndroidInitializationSettings('@drawable/ic_stat_quest');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: handleNotificationResponse,
    );

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final launchRoute = normalizeTapPayload(
        launchDetails?.notificationResponse?.payload,
      );
      if (launchRoute != null) {
        _pendingLaunchRoute = launchRoute;
      }
    }

    // Create Android notification channels
    if (!kIsWeb) {
      final androidPlugin =
          _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _uploadChannelId,
          'Uploads',
          description: 'Video upload progress and completion alerts',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _chatChannelId,
          'Messages',
          description: 'Incoming chat message alerts',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _generalChannelId,
          'General',
          description: 'Quests, level-ups, and general updates',
          importance: Importance.defaultImportance,
          playSound: false,
        ),
      );

      // Request POST_NOTIFICATIONS permission (Android 13+)
      await androidPlugin?.requestNotificationsPermission();
    }

    _initialized = true;
    debugPrint('[AppNotificationService] Initialized.');
  }

  // ─── Upload Notifications ─────────────────────────────────────────────────

  /// Shows an indeterminate progress notification while uploading.
  Future<void> showUploadProgress(String statusText) async {
    if (!_initialized || kIsWeb || defaultTargetPlatform == TargetPlatform.windows) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _uploadChannelId,
        'Uploads',
        channelDescription: 'Video upload progress',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        showProgress: true,
        maxProgress: 100,
        progress: 0,
        indeterminate: true,
        icon: '@drawable/ic_stat_quest',
        ticker: statusText,
      ),
    );
    await _plugin.show(uploadProgressId, 'Quest Upload', statusText, details);
  }

  /// Explicitly requests notification permissions on supported platforms.
  Future<bool> requestPermissions() async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
      return true;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      return granted ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final granted = await iosPlugin?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final macPlugin = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final granted = await macPlugin?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return false;
  }

  /// Replaces the progress notification with a completion alert.
  Future<void> showUploadComplete({bool usedFallback = false}) async {
    if (kIsWeb) return;
    final body = usedFallback
        ? 'Your video is live!'
        : 'Your video is ready on Quest!';
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await showWindowsToast(title: 'Upload Complete', body: body);
      return;
    }
    if (!_initialized) return;
    await _plugin.cancel(uploadProgressId);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _uploadChannelId,
        'Uploads',
        channelDescription: 'Upload complete',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_stat_quest',
      ),
    );
    await _plugin.show(uploadCompleteId, '🎉 Upload Complete', body, details);
  }

  /// Shows a notification when an upload fails.
  Future<void> showUploadFailed() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await showWindowsToast(
        title: 'Upload Failed',
        body: 'Something went wrong. Please try again.',
      );
      return;
    }
    if (!_initialized) return;
    await _plugin.cancel(uploadProgressId);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _uploadChannelId,
        'Uploads',
        channelDescription: 'Upload failed',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_stat_quest',
      ),
    );
    await _plugin.show(
      uploadProgressId,
      '⚠️ Upload Failed',
      'Something went wrong. Please try again.',
      details,
    );
  }

  // ─── Chat Notifications ───────────────────────────────────────────────────

  /// Minimal initialization for headless background isolates (no permission
  /// prompts or launch-details lookups) so silent pushes can cancel alerts.
  Future<void> initializeForBackground() async {
    if (_initialized ||
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows) {
      return;
    }
    const androidInit = AndroidInitializationSettings('@drawable/ic_stat_quest');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );
    await _plugin.initialize(initSettings);
    _initialized = true;
  }

  /// Dispatches a chat message notification (mobile system tray, Windows
  /// Notification Area toast, and in-app banner stream).
  Future<void> showChatMessage({
    required String senderName,
    required String preview,
    String? roomId,
    String? payload,
  }) async {
    if (!_inAppChatController.isClosed) {
      _inAppChatController.add(
        InAppChatNotification(
          roomId: roomId,
          senderName: senderName,
          preview: preview,
        ),
      );
    }

    if (kIsWeb) return;

    if (defaultTargetPlatform == TargetPlatform.windows) {
      await showWindowsToast(title: senderName, body: preview);
      return;
    }

    if (!_initialized) return;
    final notifId = roomId != null ? (roomId.hashCode & 0x7fffffff) : chatId;
    final tag = roomId != null ? 'room_$roomId' : null;
    final groupKey = roomId != null ? 'chat_$roomId' : null;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _chatChannelId,
        'Messages',
        channelDescription: 'New message',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_stat_quest',
        tag: tag,
        groupKey: groupKey,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        threadIdentifier: roomId,
      ),
      macOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        threadIdentifier: roomId,
      ),
    );
    final resolvedPayload =
        payload ?? (roomId != null ? '/connect/$roomId' : null);
    await _plugin.show(
      notifId,
      senderName,
      preview,
      details,
      payload: resolvedPayload,
    );
  }

  /// Cancels any active notification for [roomId] when the user opens the chat.
  Future<void> cancelChatNotification(String roomId) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows || !_initialized) {
      return;
    }
    await _plugin.cancel(roomId.hashCode & 0x7fffffff, tag: 'room_$roomId');
    await _plugin.cancel(0, tag: 'room_$roomId');
  }

  // ─── General Notifications ────────────────────────────────────────────────

  /// Shows a general in-app event notification (quests, level-ups, etc.)
  Future<void> showGeneral({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await showWindowsToast(title: title, body: body);
      return;
    }
    if (!_initialized) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _generalChannelId,
        'General',
        channelDescription: 'General updates',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: '@drawable/ic_stat_quest',
      ),
    );
    await _plugin.show(generalId, title, body, details, payload: payload);
  }

  /// Cancels all active notifications.
  Future<void> cancelAll() {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) return Future.value();
    return _plugin.cancelAll();
  }
}
