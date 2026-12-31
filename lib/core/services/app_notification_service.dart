import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/services/notification_avatar_cache.dart';
import 'package:quest/core/services/notification_stack_store.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/services/windows_toast_helper_stub.dart'
    if (dart.library.io) 'package:quest/core/services/windows_toast_helper.dart';

/// Top-level background callback for Android/iOS notification actions
/// (inline Reply / Dismiss) invoked when the app is backgrounded or terminated.
@pragma('vm:entry-point')
void questNotificationBackgroundHandler(NotificationResponse response) {
  final service = AppNotificationService();
  service.handleNotificationResponse(response);
}

class CallNotificationAction {
  final String callId;
  final String action; // 'accept' | 'decline' | 'end' | 'mute'

  const CallNotificationAction({
    required this.callId,
    required this.action,
  });
}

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
  final StreamController<NotificationReply> _replyController =
      StreamController<NotificationReply>.broadcast();
  final StreamController<String> _markReadController =
      StreamController<String>.broadcast();
  final StreamController<CallNotificationAction> _callActionController =
      StreamController<CallNotificationAction>.broadcast();
  final List<NotificationReply> _pendingReplies = [];
  final List<String> _pendingMarkReads = [];
  final List<CallNotificationAction> _pendingCallActions = [];
  final NotificationStackStore _store = NotificationStackStore.instance;
  String? _pendingLaunchRoute;
  GoRouter? _boundRouter;
  String? _lastRoute;

  /// Room currently open in the foreground; its alerts are suppressed.
  static String? activeRoomId;

  /// Inline replies typed from a notification action.
  Stream<NotificationReply> get replyStream => _replyController.stream;

  /// Room IDs marked as read from a notification action.
  Stream<String> get markReadStream => _markReadController.stream;

  List<NotificationReply> consumePendingReplies() {
    final out = List<NotificationReply>.of(_pendingReplies);
    _pendingReplies.clear();
    return out;
  }

  List<String> consumePendingMarkReads() {
    final out = List<String>.of(_pendingMarkReads);
    _pendingMarkReads.clear();
    return out;
  }

  List<CallNotificationAction> consumePendingCallActions() {
    final out = List<CallNotificationAction>.of(_pendingCallActions);
    _pendingCallActions.clear();
    return out;
  }

  /// Call notification actions (Answer / Decline / Mute / End).
  Stream<CallNotificationAction> get callActionStream =>
      _callActionController.stream;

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

  static String? _extractCallIdFromRoute(String? route) {
    if (route == null || !route.startsWith('/call/')) return null;
    final uri = Uri.tryParse(route);
    if (uri != null && uri.pathSegments.length >= 2 && uri.pathSegments[0] == 'call') {
      return uri.pathSegments[1].trim();
    }
    final withoutPrefix = route.substring('/call/'.length);
    final qIdx = withoutPrefix.indexOf('?');
    return (qIdx >= 0 ? withoutPrefix.substring(0, qIdx) : withoutPrefix).trim();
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
    final roomId = route == null ? null : _roomIdFromRoute(route);

    if (response.actionId == _replyActionId) {
      final text = response.input?.trim() ?? '';
      if (roomId != null && text.isNotEmpty) {
        final reply = NotificationReply(roomId: roomId, text: text);
        if (_replyController.hasListener) {
          _replyController.add(reply);
        } else {
          _pendingReplies.add(reply);
        }
        unawaited(cancelChatNotification(roomId));
      }
      return;
    }
    if (response.actionId == _markReadActionId) {
      if (roomId != null) {
        if (_markReadController.hasListener) {
          _markReadController.add(roomId);
        } else {
          _pendingMarkReads.add(roomId);
        }
        unawaited(cancelChatNotification(roomId));
      }
      return;
    }

    if (response.actionId == _dismissActionId) {
      if (roomId != null) unawaited(cancelChatNotification(roomId));
      return;
    }
    if (response.actionId == _callAcceptActionId ||
        response.actionId == _callDeclineActionId ||
        response.actionId == _callEndActionId ||
        response.actionId == _callMuteActionId) {
      final callId = _extractCallIdFromRoute(route) ?? '';
      if (callId.isNotEmpty) {
        final callAction = CallNotificationAction(
          callId: callId,
          action: response.actionId!,
        );
        if (_callActionController.hasListener &&
            !_callActionController.isClosed) {
          _callActionController.add(callAction);
        } else {
          _pendingCallActions.add(callAction);
        }
      }
      if (response.actionId == _callAcceptActionId && callId.isNotEmpty) {
        final acceptRoute = '/call/$callId?action=accept';
        if (_notificationTapController.hasListener &&
            !_notificationTapController.isClosed) {
          _notificationTapController.add(acceptRoute);
        } else {
          _pendingLaunchRoute = acceptRoute;
        }
      }
      return;
    }

    if (route != null && !_notificationTapController.isClosed) {
      _notificationTapController.add(route);
    }
  }

  bool _initialized = false;

  // ─── Notification Channel IDs ────────────────────────────────────────────
  static const String _uploadChannelId = 'quest_uploads';
  static const String _chatChannelId = 'quest_chat';
  static const String _generalChannelId = 'quest_general';
  static const String _callChannelId = 'quest_calls';

  // ─── Notification IDs ────────────────────────────────────────────────────
  static const int uploadProgressId = 1;
  static const int uploadCompleteId = 2;
  static const int chatId = 3;
  static const int generalId = 4;
  static const int activeCallId = 5;
  static const int _chatSummaryId = 0x7ffffff0;
  static const int _generalSummaryId = 0x7fffffef;

  static const String _chatGroupKey = 'quest_chat_all';
  static const String _generalGroupKey = 'quest_general_all';
  static const String _replyActionId = 'reply';
  static const String _markReadActionId = 'mark_read';
  static const String _dismissActionId = 'dismiss';
  static const String _callAcceptActionId = 'accept';
  static const String _callDeclineActionId = 'decline';
  static const String _callEndActionId = 'end';
  static const String _callMuteActionId = 'mute';

  /// Initializes notification channels and tap handling without requesting permission.
  /// Permission should be requested later in a user-facing context.
  Future<void> initialize() async {
    if (_initialized) return;

    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
      _initialized = true;
      debugPrint('[AppNotificationService] Skipped for web / Windows platform.');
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

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          questNotificationBackgroundHandler,
    );

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final launchResponse = launchDetails?.notificationResponse;
      final actionId = launchResponse?.actionId;
      if (actionId == _replyActionId ||
          actionId == _markReadActionId ||
          actionId == _dismissActionId ||
          actionId == _callAcceptActionId ||
          actionId == _callDeclineActionId ||
          actionId == _callEndActionId ||
          actionId == _callMuteActionId) {
        handleNotificationResponse(launchResponse!);
      } else {
        final launchRoute = normalizeTapPayload(launchResponse?.payload);
        if (launchRoute != null) {
          _pendingLaunchRoute = launchRoute;
        }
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

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _callChannelId,
          'Calls',
          description: 'Incoming and ongoing voice and video calls',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
    }

    _initialized = true;
    debugPrint('[AppNotificationService] Initialized.');
  }

  /// Requests OS notification permission on Android 13+ (`POST_NOTIFICATIONS`)
  /// and iOS/macOS when triggered in a user-facing context (e.g. post-login).
  Future<bool> requestMobilePermissions() async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
      return true;
    }
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await androidPlugin?.requestNotificationsPermission() ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        return await iosPlugin?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            true;
      }
    } catch (e) {
      debugPrint('[AppNotificationService] requestMobilePermissions: $e');
    }
    return false;
  }

  // ─── Call Notifications (Android Call Category & Full-Screen Intent) ────

  /// Displays a high-priority incoming call notification on Android/iOS
  /// using `AndroidNotificationCategory.call` and `fullScreenIntent: true`.
  Future<void> showIncomingCallNotification({
    required String callId,
    required String callerName,
    required bool isVideo,
  }) async {
    final subtitle = isVideo ? 'Incoming video call' : 'Incoming voice call';
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      unawaited(showWindowsToast(title: callerName, body: subtitle));
      return;
    }
    if (!_initialized || kIsWeb) {
      return;
    }
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _callChannelId,
          'Calls',
          channelDescription: 'Incoming and ongoing voice and video calls',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: false,
          visibility: NotificationVisibility.public,
          icon: '@drawable/ic_stat_quest',
          ticker: '$callerName • $subtitle',
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(
              _callDeclineActionId,
              'Decline',
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              _callAcceptActionId,
              'Answer',
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );
      await _plugin.show(
        activeCallId,
        callerName,
        subtitle,
        details,
        payload: '/call/$callId?action=incoming',
      );
    } catch (e) {
      debugPrint('[AppNotificationService] showIncomingCallNotification: $e');
    }
  }

  /// Displays an ongoing in-call status notification so users can tap back
  /// into `/call/:id` or mute/end from the system shade.
  Future<void> showOngoingCallNotification({
    required String callId,
    required String peerName,
    required bool isVideo,
  }) async {
    if (!_initialized ||
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows) {
      return;
    }
    try {
      final subtitle = isVideo ? 'Ongoing video call' : 'Ongoing voice call';
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _callChannelId,
          'Calls',
          channelDescription: 'Incoming and ongoing voice and video calls',
          importance: Importance.low,
          priority: Priority.low,
          category: AndroidNotificationCategory.call,
          ongoing: true,
          autoCancel: false,
          playSound: false,
          enableVibration: false,
          usesChronometer: true,
          icon: '@drawable/ic_stat_quest',
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(
              _callMuteActionId,
              'Mute',
            ),
            AndroidNotificationAction(
              _callEndActionId,
              'End Call',
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: false,
          presentSound: false,
        ),
      );
      await _plugin.show(
        activeCallId,
        peerName,
        subtitle,
        details,
        payload: '/call/$callId',
      );
    } catch (e) {
      debugPrint('[AppNotificationService] showOngoingCallNotification: $e');
    }
  }

  /// Dismisses any active incoming or ongoing call notification.
  Future<void> cancelCallNotification() async {
    if (!_initialized ||
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows) {
      return;
    }
    try {
      await _plugin.cancel(activeCallId);
    } catch (_) {}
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
    String? roomTitle,
    String roomType = 'dm',
    String? senderAvatarUrl,
  }) async {
    if (roomId != null && roomId == activeRoomId) return;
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
    final isGroupChat = roomType != 'dm';
    final title =
        isGroupChat ? ((roomTitle ?? '').isNotEmpty ? roomTitle! : senderName) : senderName;
    final body = isGroupChat ? '$senderName: $preview' : preview;
    final avatarPath = await NotificationAvatarCache.resolve(senderAvatarUrl);

    MessagingStyleInformation? style;
    if (roomId != null) {
      // A cleared/swiped notification must not resurrect its old lines.
      if (!await _isActive(notifId, tag)) _store.clear(roomId);
      _store.add(
        roomId,
        sender: senderName,
        text: preview,
        avatarPath: avatarPath,
      );
      style = _store.buildStyle(roomId, title: title, isGroup: isGroupChat);
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _chatChannelId,
        'Messages',
        channelDescription: 'New message',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_stat_quest',
        largeIcon:
            avatarPath != null ? FilePathAndroidBitmap(avatarPath) : null,
        tag: tag,
        groupKey: _chatGroupKey,
        category: AndroidNotificationCategory.message,
        styleInformation: style,
        actions: roomId == null
            ? null
            : const [
                AndroidNotificationAction(
                  _markReadActionId,
                  'Mark as read',
                  cancelNotification: true,
                ),
                AndroidNotificationAction(
                  _replyActionId,
                  'Reply',
                  showsUserInterface: false,
                  inputs: [AndroidNotificationActionInput(label: 'Reply')],
                ),
                AndroidNotificationAction(
                  _dismissActionId,
                  'Dismiss',
                  cancelNotification: true,
                ),
              ],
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
      title,
      body,
      details,
      payload: resolvedPayload,
    );
    await _postSummary(
      id: _chatSummaryId,
      channelId: _chatChannelId,
      channelName: 'Messages',
      groupKey: _chatGroupKey,
      payload: '/connect',
    );
  }

  /// Cancels any active notification for [roomId] when the user opens the chat.
  Future<void> cancelChatNotification(String roomId) async {
    _store.clear(roomId);
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows || !_initialized) {
      return;
    }
    await _plugin.cancel(roomId.hashCode & 0x7fffffff, tag: 'room_$roomId');
    await _plugin.cancel(0, tag: 'room_$roomId');
    await _cleanupSummaries();
  }

  /// Binds route changes so opening any screen in-app dismisses its alerts.
  void bindRouter(GoRouter router) {
    if (identical(_boundRouter, router)) return;
    _boundRouter?.routerDelegate.removeListener(_onRouteChanged);
    _boundRouter = router;
    router.routerDelegate.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    final router = _boundRouter;
    if (router == null) return;
    final route = router.routerDelegate.currentConfiguration.uri.toString();
    if (route == _lastRoute) return;
    _lastRoute = route;
    unawaited(cancelForRoute(route));
  }

  /// Cancels every tray notification (chat, call, general) whose tap target is
  /// [route], then removes orphaned group summaries.
  Future<void> cancelForRoute(String route) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows || !_initialized) {
      return;
    }
    try {
      final roomId = _roomIdFromRoute(route);
      if (roomId != null) await cancelChatNotification(roomId);
      final active = await _plugin.getActiveNotifications();
      for (final n in active) {
        final id = n.id;
        if (id == null) continue;
        if (id == _chatSummaryId || id == _generalSummaryId) continue;
        if (normalizeTapPayload(n.payload) == route) {
          await _plugin.cancel(id, tag: n.tag);
        }
      }
      await _cleanupSummaries();
    } catch (e) {
      debugPrint('[AppNotificationService] cancelForRoute failed: $e');
    }
  }

  static String? _roomIdFromRoute(String route) {
    final segments = Uri.tryParse(route)?.pathSegments ?? const <String>[];
    if (segments.length >= 2 && segments.first == 'connect') {
      return segments[1];
    }
    return null;
  }

  Future<bool> _isActive(int id, String? tag) async {
    try {
      final active = await _plugin.getActiveNotifications();
      return active.any((n) => n.id == id && n.tag == tag);
    } catch (_) {
      return true;
    }
  }

  Future<void> _postSummary({
    required int id,
    required String channelId,
    required String channelName,
    required String groupKey,
    required String payload,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await _plugin.show(
      id,
      'Quest',
      null,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.low,
          priority: Priority.low,
          icon: '@drawable/ic_stat_quest',
          groupKey: groupKey,
          setAsGroupSummary: true,
          onlyAlertOnce: true,
        ),
      ),
      payload: payload,
    );
  }

  /// Android orphan rule: drop a group summary once its last child is gone.
  Future<void> _cleanupSummaries() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final active = await _plugin.getActiveNotifications();
      final hasChat = active.any(
        (n) => n.channelId == _chatChannelId && n.id != _chatSummaryId,
      );
      final hasGeneral = active.any(
        (n) => n.channelId == _generalChannelId && n.id != _generalSummaryId,
      );
      if (!hasChat) await _plugin.cancel(_chatSummaryId);
      if (!hasGeneral) await _plugin.cancel(_generalSummaryId);
    } catch (_) {}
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
    // One nested card per tap target so different alerts stack instead of
    // replacing each other; re-sends for the same target update in place.
    final key = payload ?? title;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _generalChannelId,
        'General',
        channelDescription: 'General updates',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: '@drawable/ic_stat_quest',
        tag: 'gen_$key',
        groupKey: _generalGroupKey,
        styleInformation: BigTextStyleInformation(body),
      ),
      iOS: DarwinNotificationDetails(threadIdentifier: _generalGroupKey),
    );
    await _plugin.show(
      key.hashCode & 0x7fffffff,
      title,
      body,
      details,
      payload: payload,
    );
    await _postSummary(
      id: _generalSummaryId,
      channelId: _generalChannelId,
      channelName: 'General',
      groupKey: _generalGroupKey,
      payload: '/notifications',
    );
  }

  /// Cancels all active notifications.
  Future<void> cancelAll() {
    _store.clearAll();
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) return Future.value();
    return _plugin.cancelAll();
  }
}
