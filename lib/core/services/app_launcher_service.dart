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
  GoRouter? _router;
  int? _lastSyncedUnread;
  StreamSubscription<Uri?>? _widgetClickSub;
  final QuickActions _quickActions = const QuickActions();

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void initialize(GoRouter router) {
    _router = router;
    if (_initialized || !_isMobile) return;
    _initialized = true;

    _quickActions.initialize((shortcutType) {
      final activeRouter = _router;
      if (activeRouter != null) _handleAction(activeRouter, shortcutType);
    });
    unawaited(
      _quickActions.setShortcutItems(const <ShortcutItem>[
        ShortcutItem(type: 'new_chat', localizedTitle: 'New Chat'),
        ShortcutItem(type: 'new_story', localizedTitle: 'Story / Camera'),
        ShortcutItem(type: 'cortex_ai', localizedTitle: 'Cortex AI'),
        ShortcutItem(type: 'radar', localizedTitle: 'Radar'),
      ]).catchError((Object error) {
        debugPrint('[AppLauncherService] setShortcutItems failed: $error');
      }),
    );

    // Handle home-screen widget cold launch & warm taps
    unawaited(
      HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
        final activeRouter = _router;
        if (uri != null && activeRouter != null) {
          _handleWidgetUri(activeRouter, uri);
        }
      }).catchError((Object error) {
        debugPrint('[AppLauncherService] Initial widget URI error: $error');
      }),
    );
    _widgetClickSub = HomeWidget.widgetClicked.listen(
      (uri) {
        final activeRouter = _router;
        if (uri != null && activeRouter != null) {
          _handleWidgetUri(activeRouter, uri);
        }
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

  static final RegExp _safeIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  void _handleWidgetUri(GoRouter router, Uri uri) {
    // Supports:
    // - quest://launch/<action>
    // - quest://launch/<section>/<id>
    // - https://(qwst.run|questrun-one.vercel.app)/<section>/<id>
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) {
      _handleAction(router, uri.host);
      return;
    }
    final section = segments.first;
    final id = segments.length > 1 ? segments[1] : null;
    if (id != null && _safeIdPattern.hasMatch(id)) {
      switch (section) {
        case 'stage':
          router.go('/stage/$id');
          return;
        case 'communities':
          router.go('/communities/$id');
          return;
        case 'events':
          router.go('/events/$id');
          return;
        case 'profile':
        case 'u':
          router.go('/profile/$id');
          return;
        case 'experience':
          router.go('/feed');
          return;
        case 'story':
        case 'invite':
          router.go('/connect');
          return;
      }
    }
    _handleAction(router, section);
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
