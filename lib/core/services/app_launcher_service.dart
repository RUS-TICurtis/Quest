import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:home_widget/home_widget.dart';
import 'package:quick_actions/quick_actions.dart';

/// Unified pure-Dart bridge for long-press app-icon shortcuts (`quick_actions`)
/// and home-screen launcher widgets (`home_widget`).
class AppLauncherService {
  AppLauncherService._();

  static final AppLauncherService instance = AppLauncherService._();

  static const String androidWidgetName = 'QuestQuickLauncherWidget';
  static const String unreadCountKey = 'unread_count';

  static const Map<String, String> _actionRoutes = {
    'new_chat': '/connect/new_message',
    'new_story': '/create',
    'cortex_ai': '/connect/ai_coach',
    'radar': '/radar',
    'home': '/connect',
  };

  bool _initialized = false;
  int? _lastSyncedUnread;
  StreamSubscription<Uri?>? _widgetClickSub;
  final QuickActions _quickActions = const QuickActions();

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void initialize(GoRouter router) {
    if (_initialized || !_isMobile) return;
    _initialized = true;

    _quickActions.initialize((shortcutType) {
      _handleAction(router, shortcutType);
    });
    unawaited(
      _quickActions.setShortcutItems(const <ShortcutItem>[
        ShortcutItem(type: 'new_chat', localizedTitle: 'New Chat'),
        ShortcutItem(type: 'new_story', localizedTitle: 'Story / Camera'),
        ShortcutItem(type: 'cortex_ai', localizedTitle: 'Cortex AI'),
        ShortcutItem(type: 'radar', localizedTitle: 'Radar'),
      ]),
    );

    // Handle home-screen widget cold launch & warm taps
    unawaited(
      HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
        if (uri != null) _handleWidgetUri(router, uri);
      }).catchError((Object error) {
        debugPrint('[AppLauncherService] Initial widget URI error: $error');
      }),
    );
    _widgetClickSub = HomeWidget.widgetClicked.listen(
      (uri) {
        if (uri != null) _handleWidgetUri(router, uri);
      },
      onError: (Object error) {
        debugPrint('[AppLauncherService] Widget click stream error: $error');
      },
    );
  }

  Future<void> syncUnreadCount(int totalUnread) async {
    if (!_isMobile || _lastSyncedUnread == totalUnread) return;
    _lastSyncedUnread = totalUnread;
    try {
      await HomeWidget.saveWidgetData<int>(unreadCountKey, totalUnread);
      await HomeWidget.updateWidget(androidName: androidWidgetName);
    } catch (error) {
      debugPrint('[AppLauncherService] Widget unread sync failed: $error');
    }
  }

  void _handleWidgetUri(GoRouter router, Uri uri) {
    // Expected format: quest://launch/<action>
    final action = uri.pathSegments.isNotEmpty
        ? uri.pathSegments.first
        : uri.host;
    _handleAction(router, action);
  }

  void _handleAction(GoRouter router, String action) {
    final route = _actionRoutes[action];
    if (route == null) return;
    router.go(route);
  }

  void dispose() {
    unawaited(_widgetClickSub?.cancel());
    _widgetClickSub = null;
  }
}
