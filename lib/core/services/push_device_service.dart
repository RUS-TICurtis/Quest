import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/push_notification_processor.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Top-level FCM background message handler.
///
/// Guarded so missing Firebase config or uninitialized plugins never crash.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    final ready = await PushDeviceService.ensureFirebaseInitialized();
    if (!ready) return;

    final prefs = await SharedPreferences.getInstance();
    final storage = LocalStorageService(prefs);
    final notifications = AppNotificationService();
    await notifications.initializeForBackground();
    final processor = PushNotificationProcessor(
      localStorage: storage,
      getCurrentUserId: () =>
          storage.getString(LocalStorageService.keyPushLastUserId) ??
          storage.getString(LocalStorageService.keyProfileUserId),
      showIncomingCallNotification: ({
        required String callId,
        required String callerName,
        required bool isVideo,
        String? callerAvatarUrl,
        String? callerId,
      }) async {
        await notifications.showIncomingCallNotification(
          callId: callId,
          callerName: callerName,
          isVideo: isVideo,
        );
      },
      cancelIncomingCallNotification: (_) async {
        await notifications.cancelCallNotification();
      },
      cancelChatNotification: notifications.cancelChatNotification,
      setThreadMutedLocally: (roomId, muted) =>
          storage.setThreadMuted(roomId, muted),
    );
    final payload = PushPayload.fromMap(
      message.data,
      fallbackTitle: message.notification?.title,
      fallbackBody: message.notification?.body,
    );
    if (payload.isSilent ||
        payload.type == PushNotificationType.phoneCallRequest ||
        payload.type == PushNotificationType.messageAnnouncement) {
      await processor.process(payload);
    }
  } catch (e) {
    debugPrint('[PushDeviceService] Background handler error: $e');
  }
}

/// Manages guarded Firebase initialization, 24-hour throttled device token
/// registration (`register_push_device`), sign-out unregistration
/// (`unregister_push_device`), and FCM foreground/tap listeners.
class PushDeviceService {
  static const Duration registrationThrottle = Duration(hours: 24);
  static String get _defaultAppVersion => '1.0.0+1-${Env.flavor}';

  static bool _firebaseAvailable = false;
  static bool get isFirebaseAvailable => _firebaseAvailable;

  static bool get isFcmPlatformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Safely initializes Firebase if supported and native platform configuration
  /// (`google-services.json` / `GoogleService-Info.plist`) is present.
  static Future<bool> ensureFirebaseInitialized({
    bool? platformSupportedOverride,
    Future<bool> Function()? initializer,
  }) async {
    final supported = platformSupportedOverride ?? isFcmPlatformSupported;
    if (!supported) {
      _firebaseAvailable = false;
      return false;
    }

    if (initializer != null) {
      try {
        _firebaseAvailable = await initializer();
        return _firebaseAvailable;
      } catch (e) {
        debugPrint('[PushDeviceService] Firebase init failed: $e');
        _firebaseAvailable = false;
        return false;
      }
    }

    try {
      if (Firebase.apps.isNotEmpty) {
        _firebaseAvailable = true;
        return true;
      }
      await Firebase.initializeApp();
      _firebaseAvailable = Firebase.apps.isNotEmpty;
      return _firebaseAvailable;
    } catch (e) {
      debugPrint(
        '[PushDeviceService] Firebase unavailable (missing native config?): $e',
      );
      _firebaseAvailable = false;
      return false;
    }
  }

  final LocalStorageService _localStorage;
  final Future<void> Function(String fnName, Map<String, dynamic> params)
      _callRpc;
  final PushNotificationProcessor? _processor;
  final Future<bool> Function()? _ensureFirebaseOverride;
  final Future<String?> Function()? _getTokenOverride;
  final PushTokenType Function()? _tokenTypeOverride;
  final String? Function()? _deviceModelOverride;
  final String? Function()? _appVersionOverride;

  final StreamController<String> _tapRouteController =
      StreamController<String>.broadcast();
  Stream<String> get tapRouteStream => _tapRouteController.stream;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  String? _boundUserId;
  bool _initialMessageChecked = false;
  bool _disposed = false;
  int _sessionGeneration = 0;

  PushDeviceService({
    required this._localStorage,
    required this._callRpc,
    this._processor,
    this._ensureFirebaseOverride,
    this._getTokenOverride,
    this._tokenTypeOverride,
    this._deviceModelOverride,
    this._appVersionOverride,
  });

  Future<bool> _checkFirebaseReady() async {
    if (_ensureFirebaseOverride != null) {
      try {
        return await _ensureFirebaseOverride();
      } catch (_) {
        return false;
      }
    }
    return ensureFirebaseInitialized();
  }

  PushTokenType _resolveTokenType() {
    if (_tokenTypeOverride != null) return _tokenTypeOverride();
    if (kIsWeb) return PushTokenType.webpush;
    return PushTokenType.fcm;
  }

  String _resolveDeviceModel() {
    if (_deviceModelOverride != null) {
      return _deviceModelOverride() ?? 'unknown';
    }
    if (kIsWeb) return 'web';
    return defaultTargetPlatform.name;
  }

  String _resolveAppVersion() {
    return _appVersionOverride?.call() ?? _defaultAppVersion;
  }

  Future<String?> _fetchToken() async {
    if (_getTokenOverride != null) {
      return _getTokenOverride();
    }
    if (!isFcmPlatformSupported || Firebase.apps.isEmpty) {
      return null;
    }
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('[PushDeviceService] Failed to fetch FCM token: $e');
      return null;
    }
  }

  /// Registers the device push token with Supabase and binds FCM listeners.
  Future<void> syncForUser({
    required String userId,
    bool isGuest = false,
    bool force = false,
    DateTime? now,
  }) async {
    if (_disposed || isGuest || userId.isEmpty) return;
    if (_ensureFirebaseOverride == null && isFcmPlatformSupported) {
      unawaited(AppNotificationService().requestMobilePermissions());
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        unawaited(
          FirebaseMessaging.instance
              .requestPermission(alert: true, badge: true, sound: true)
              .catchError((_) => const NotificationSettings(
                    authorizationStatus: AuthorizationStatus.notDetermined,
                    alert: AppleNotificationSetting.notSupported,
                    announcement: AppleNotificationSetting.notSupported,
                    badge: AppleNotificationSetting.notSupported,
                    carPlay: AppleNotificationSetting.notSupported,
                    criticalAlert: AppleNotificationSetting.notSupported,
                    lockScreen: AppleNotificationSetting.notSupported,
                    notificationCenter: AppleNotificationSetting.notSupported,
                    providesAppNotificationSettings:
                        AppleNotificationSetting.notSupported,
                    showPreviews: AppleShowPreviewSetting.notSupported,
                    sound: AppleNotificationSetting.notSupported,
                    timeSensitive: AppleNotificationSetting.notSupported,
                  )),
        );
      }
    }
    await registerDeviceIfNeeded(
      userId: userId,
      isGuest: isGuest,
      force: force,
      now: now,
    );
    await bindListeners(userId: userId, isGuest: isGuest);
  }

  /// Calls `register_push_device` RPC unless the same `(userId, tokenType, token)`
  /// was already registered within the last 24 hours.
  Future<bool> registerDeviceIfNeeded({
    required String userId,
    bool isGuest = false,
    bool force = false,
    DateTime? now,
  }) async {
    if (_disposed || isGuest || userId.isEmpty) return false;
    final generation = _sessionGeneration;
    final ready = await _checkFirebaseReady();
    if (!ready || _disposed || generation != _sessionGeneration) return false;

    final token = await _fetchToken();
    if (token == null ||
        token.trim().isEmpty ||
        _disposed ||
        generation != _sessionGeneration) {
      return false;
    }
    final trimmedToken = token.trim();
    final tokenType = _resolveTokenType();
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;

    final existing = _localStorage.getPushRegistrationState();
    final withinThrottle = !force &&
        existing.userId == userId &&
        existing.token == trimmedToken &&
        existing.tokenType == tokenType.wireName &&
        existing.registeredAtMs != null &&
        (nowMs - existing.registeredAtMs!) <
            registrationThrottle.inMilliseconds;

    if (withinThrottle) {
      return false;
    }

    try {
      await _callRpc('register_push_device', {
        'p_token_type': tokenType.wireName,
        'p_token': trimmedToken,
        'p_device_model': _resolveDeviceModel(),
        'p_app_version': _resolveAppVersion(),
      });
      await _localStorage.savePushRegistrationState(
        userId: userId,
        tokenType: tokenType.wireName,
        token: trimmedToken,
        now: now ?? DateTime.fromMillisecondsSinceEpoch(nowMs),
      );
      return true;
    } catch (e) {
      debugPrint('[PushDeviceService] register_push_device failed: $e');
      return false;
    }
  }

  /// Deactivates the currently cached push token while `auth.uid()` is active.
  Future<bool> unregisterCurrentDevice() async {
    _sessionGeneration++;
    final existing = _localStorage.getPushRegistrationState();
    String? token = existing.token;
    final tokenType = existing.tokenType ?? _resolveTokenType().wireName;

    if ((token == null || token.trim().isEmpty) &&
        (_getTokenOverride != null ||
            (isFcmPlatformSupported && Firebase.apps.isNotEmpty))) {
      token = await _fetchToken();
    }

    final hasToken = token != null && token.trim().isNotEmpty;
    if (hasToken) {
      try {
        await _callRpc('unregister_push_device', {
          'p_token_type': tokenType,
          'p_token': token.trim(),
        });
      } catch (e) {
        debugPrint('[PushDeviceService] unregister_push_device failed: $e');
      }
    }

    // Also delete the local FCM token so background pushes stop even if the
    // server RPC failed while offline.
    if (isFcmPlatformSupported && Firebase.apps.isNotEmpty) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (e) {
        debugPrint('[PushDeviceService] deleteToken failed: $e');
      }
    }

    await _localStorage.clearPushRegistrationState();
    await _cancelSubscriptions();
    _boundUserId = null;
    return hasToken;
  }

  /// Binds FCM runtime listeners (`onTokenRefresh`, `onMessage`, `onMessageOpenedApp`).
  Future<void> bindListeners({
    required String userId,
    bool isGuest = false,
  }) async {
    if (_disposed || isGuest || userId.isEmpty) return;
    if (_boundUserId == userId) return;
    if (!isFcmPlatformSupported || Firebase.apps.isEmpty) return;

    final generation = _sessionGeneration;
    await _cancelSubscriptions();

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (_disposed || generation != _sessionGeneration) return;

      // Suppress native OS foreground banners on iOS/macOS because onMessage
      // routes foreground alerts through PushNotificationProcessor.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      if (_disposed || generation != _sessionGeneration) return;

      _boundUserId = userId;

      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
        if (_disposed || generation != _sessionGeneration) return;
        if (newToken.trim().isEmpty) return;
        await registerDeviceIfNeeded(userId: userId, force: true);
      });

      _onMessageSub = FirebaseMessaging.onMessage.listen((message) async {
        if (_disposed || generation != _sessionGeneration) return;
        final payload = _payloadFromMessage(message);
        await _processor?.process(payload);
      });

      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((message) async {
        if (_disposed || generation != _sessionGeneration) return;
        final route = await _resolveTapRouteFromMessage(message);
        if (route != null && !_disposed && !_tapRouteController.isClosed) {
          _tapRouteController.add(route);
        }
      });
    } catch (e) {
      _boundUserId = null;
      debugPrint('[PushDeviceService] Failed to bind FCM listeners: $e');
    }
  }

  /// Checks any cold-start FCM message once and returns its resolved route.
  Future<String?> consumeInitialMessageRoute() async {
    if (_initialMessageChecked ||
        !isFcmPlatformSupported ||
        Firebase.apps.isEmpty) {
      return null;
    }
    _initialMessageChecked = true;
    try {
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (_disposed || initialMessage == null) return null;
      return await _resolveTapRouteFromMessage(initialMessage);
    } catch (e) {
      debugPrint('[PushDeviceService] getInitialMessage failed: $e');
      return null;
    }
  }

  PushPayload _payloadFromMessage(RemoteMessage message) {
    return PushPayload.fromMap(
      message.data,
      fallbackTitle: message.notification?.title,
      fallbackBody: message.notification?.body,
    );
  }

  Future<String?> _resolveTapRouteFromMessage(RemoteMessage message) async {
    final payload = _payloadFromMessage(message);
    if (payload.isSilent) return null;
    final currentUserId = _processor?.getCurrentUserId();
    if (payload.userId != null &&
        payload.userId!.isNotEmpty &&
        currentUserId != null &&
        payload.userId != currentUserId) {
      return null;
    }
    return payload.resolveRoute();
  }

  Future<void> _cancelSubscriptions() async {
    await _tokenRefreshSub?.cancel();
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    _tokenRefreshSub = null;
    _onMessageSub = null;
    _onMessageOpenedSub = null;
  }

  void dispose() {
    _disposed = true;
    unawaited(_cancelSubscriptions());
    if (!_tapRouteController.isClosed) {
      unawaited(_tapRouteController.close());
    }
  }
}

final pushDeviceServiceProvider = Provider<PushDeviceService>((ref) {
  final localStorage = ref.watch(localStorageServiceProvider);
  final processor = ref.watch(pushNotificationProcessorProvider);

  final service = PushDeviceService(
    localStorage: localStorage,
    processor: processor,
    callRpc: (fnName, params) async {
      await Supabase.instance.client.rpc(fnName, params: params);
    },
  );
  ref.onDispose(service.dispose);
  return service;
});
