import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/notification_stack_store.dart';
import 'package:quest/core/services/push_device_service.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_backup_service.dart';
import 'package:quest/core/storage/quest_garbage_collector.dart';
import 'package:quest/core/shell/widgets/home_nav_icon.dart';
import 'package:quest/core/shell/widgets/singularity_nav_bar.dart';
import 'package:quest/core/widgets/quest_brand_mark.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_notification_banner.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class MainShell extends ConsumerStatefulWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  // Statically analyzable const IconData constants so Flutter's release
  // icon tree-shaker always preserves every navigation glyph.
  static const IconData _homeIcon = CupertinoIcons.house;
  static const IconData _homeActiveIcon = CupertinoIcons.house_fill;
  static const IconData _exploreIcon = CupertinoIcons.compass;
  static const IconData _exploreActiveIcon = CupertinoIcons.compass_fill;
  static const IconData _createIcon = CupertinoIcons.camera;
  static const IconData _createActiveIcon = CupertinoIcons.camera_fill;
  static const IconData _connectIcon = CupertinoIcons.person_2;
  static const IconData _connectActiveIcon = CupertinoIcons.person_2_fill;
  static const IconData _profileIcon = CupertinoIcons.person;
  static const IconData _profileActiveIcon = CupertinoIcons.person_fill;

  StreamSubscription<String>? _localTapSub;
  StreamSubscription<String>? _fcmTapSub;
  StreamSubscription<NotificationReply>? _replySub;
  StreamSubscription<String>? _markReadSub;
  ProviderSubscription<PushDeviceService>? _pushServiceSub;

  void _sendNotificationReply(NotificationReply reply) {
    unawaited(
      ref
          .read(chatProvider.notifier)
          .sendMessage(threadId: reply.roomId, text: reply.text),
    );
  }

  void _markNotificationRead(String roomId) {
    unawaited(ref.read(chatProvider.notifier).markThreadRead(roomId));
  }

  void _bindFcmTapStream(PushDeviceService service) {
    _fcmTapSub?.cancel();
    _fcmTapSub = service.tapRouteStream.listen(_handleDeepLink);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _localTapSub =
        AppNotificationService().notificationTapStream.listen(_handleDeepLink);
    _replySub =
        AppNotificationService().replyStream.listen(_sendNotificationReply);
    _markReadSub =
        AppNotificationService().markReadStream.listen(_markNotificationRead);
    try {
      _bindFcmTapStream(ref.read(pushDeviceServiceProvider));
      _pushServiceSub = ref.listenManual<PushDeviceService>(
        pushDeviceServiceProvider,
        (_, next) {
          if (mounted) _bindFcmTapStream(next);
        },
      );
    } catch (_) {
      // Safe fallback in tests without LocalStorageService override.
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumePendingLinks());
  }

  Future<void> _consumePendingLinks() async {
    if (!mounted) return;
    for (final reply in AppNotificationService().consumePendingReplies()) {
      _sendNotificationReply(reply);
    }
    for (final roomId in AppNotificationService().consumePendingMarkReads()) {
      _markNotificationRead(roomId);
    }
    final localRoute = AppNotificationService().consumePendingLaunchRoute();
    if (localRoute != null) {
      _handleDeepLink(localRoute);
      return;
    }
    try {
      final fcmRoute =
          await ref.read(pushDeviceServiceProvider).consumeInitialMessageRoute();
      if (fcmRoute != null) {
        _handleDeepLink(fcmRoute);
      }
    } catch (_) {}
  }

  void _handleDeepLink(String route) {
    if (!mounted || !PushPayload.isSafeAppRoute(route)) return;
    final currentUri = GoRouterState.of(context).uri.toString();
    if (currentUri == route) return;
    context.push(route);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    unawaited(_runThrottledMaintenance());
  }

  Future<void> _runThrottledMaintenance() async {
    try {
      final prefs = ref.read(localStorageServiceProvider);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final lastMs = prefs.lastMaintenanceAtMs;
      if (lastMs != null &&
          nowMs - lastMs < const Duration(hours: 12).inMilliseconds) {
        return;
      }
      await prefs.setLastMaintenanceAtMs(nowMs);
      await ref.read(questGarbageCollectorProvider).runMaintenance();
      await ref.read(questBackupServiceProvider).createBackup();
    } catch (_) {
      // Optional in minimal widget tests without storage overrides.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _localTapSub?.cancel();
    _replySub?.cancel();
    _markReadSub?.cancel();
    _fcmTapSub?.cancel();
    _pushServiceSub?.close();
    super.dispose();
  }

  int _selectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/explore')) return 1;
    if (location.startsWith('/create')) return 2;
    if (location.startsWith('/connect')) return 3;
    if (location.startsWith('/profile')) return 4;
    return 0;
  }

  static const _tabRoutes = <String>[
    '/home',
    '/explore',
    '/create',
    '/connect',
    '/profile',
  ];

  void _onTap(BuildContext context, int index) {
    if (index < 0 || index >= _tabRoutes.length) return;
    context.go(_tabRoutes[index]);
  }

  void _onVerticalStep(BuildContext context, int index, int delta) {
    if (index != 3) return;
    if (_selectedIndex(context) != 3) {
      context.go(_tabRoutes[3]);
    }
    HapticFeedback.selectionClick();
    ref.read(connectActiveTabProvider.notifier).step(delta);
  }

  @override
  Widget build(BuildContext context) {
    final idx = _selectedIndex(context);
    final isWide = MediaQuery.of(context).size.width >= 768;

    final isOnlineAsync = ref.watch(isOnlineProvider);
    final isOnline = isOnlineAsync.value ?? true;

    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;
    final unreadCount =
        chatState?.threads.fold<int>(0, (sum, t) => sum + t.unreadCount) ?? 0;

    Widget bodyWithOfflineBanner(Widget content) {
      return Column(
        children: [
          const ChatNotificationBanner(),
          if (!isOnline)
            Container(
              width: double.infinity,
              color: context.colors.amber.withValues(alpha: 0.9),
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: SafeArea(
                bottom: false,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(LucideIcons.wifiOff, size: 14, color: Colors.black87),
                    SizedBox(width: 6),
                    Text(
                      'Offline Mode — actions will sync when reconnected',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: content),
        ],
      );
    }

    final isOnHomeRoot = idx == 0 && !GoRouter.of(context).canPop();

    Widget wrapWithHomeFirstBack(Widget scaffold) {
      return PopScope(
        canPop: isOnHomeRoot,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final router = GoRouter.of(context);
          if (router.canPop()) {
            router.pop();
            return;
          }
          if (idx != 0) {
            HapticFeedback.selectionClick();
            context.go('/home');
          }
        },
        child: scaffold,
      );
    }

    if (isWide) {
      // Desktop/tablet: side navigation rail
      return wrapWithHomeFirstBack(Scaffold(
        backgroundColor: context.colors.background,
        body: bodyWithOfflineBanner(
          Row(
            children: [
              NavigationRail(
                backgroundColor: context.colors.surface,
                indicatorColor:
                    context.colors.questBlue.withValues(alpha: 0.16),
                indicatorShape: const StadiumBorder(),
                selectedIndex: idx,
                onDestinationSelected: (i) => _onTap(context, i),
                labelType: NavigationRailLabelType.all,
                selectedIconTheme: IconThemeData(
                  color: context.colors.questBlue,
                  size: 26,
                ),
                selectedLabelTextStyle: TextStyle(
                  color: context.colors.questBlue,
                  fontWeight: FontWeight.w600,
                ),
                unselectedIconTheme: IconThemeData(
                  color: context.colors.textMuted,
                  size: 26,
                ),
                unselectedLabelTextStyle: TextStyle(
                  color: context.colors.textMuted,
                ),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const QuestBrandMark(size: 36, glow: true),
                      const SizedBox(height: 6),
                      Text(
                        'Quest',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: [
                  const NavigationRailDestination(
                    icon: HomeNavIcon(filled: false),
                    selectedIcon: HomeNavIcon(filled: true),
                    label: Text('Home'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(_exploreIcon),
                    selectedIcon: Icon(_exploreActiveIcon),
                    label: Text('Explore'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(_createIcon, size: 26),
                    selectedIcon: Icon(_createActiveIcon, size: 26),
                    label: Text('Create'),
                  ),
                  NavigationRailDestination(
                    icon: _buildConnectIcon(context, unreadCount, filled: false),
                    selectedIcon:
                        _buildConnectIcon(context, unreadCount, filled: true),
                    label: const Text('Connect'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(_profileIcon),
                    selectedIcon: Icon(_profileActiveIcon),
                    label: Text('You'),
                  ),
                ],
              ),
              VerticalDivider(
                width: 1,
                thickness: 0.6,
                color: context.colors.border.withValues(alpha: 0.45),
              ),
              Expanded(child: widget.child),
            ],
          ),
        ),
      ));
    }

    // Mobile: bottom navigation bar (hidden on Create screen for immersive camera)
    return wrapWithHomeFirstBack(Scaffold(
      backgroundColor: context.colors.background,
      body: bodyWithOfflineBanner(widget.child),
      bottomNavigationBar: idx == 2
          ? null
          : SingularityNavBar(
              currentIndex: idx,
              onTap: (i) => _onTap(context, i),
              onVerticalStep: (i, delta) => _onVerticalStep(context, i, delta),
              items: [
                const SingularityNavItem(
                  icon: _homeIcon,
                  activeIcon: _homeActiveIcon,
                  iconWidget: HomeNavIcon(filled: false),
                  activeIconWidget: HomeNavIcon(filled: true),
                  label: 'Home',
                ),
                const SingularityNavItem(
                  icon: _exploreIcon,
                  activeIcon: _exploreActiveIcon,
                  label: 'Explore',
                ),
                const SingularityNavItem(
                  icon: _createIcon,
                  activeIcon: _createActiveIcon,
                  label: 'Create',
                ),
                SingularityNavItem(
                  icon: _connectIcon,
                  activeIcon: _connectActiveIcon,
                  label: 'Connect',
                  badgeCount: unreadCount,
                ),
                const SingularityNavItem(
                  icon: _profileIcon,
                  activeIcon: _profileActiveIcon,
                  label: 'You',
                ),
              ],
            ),
    ));
  }

  Widget _buildConnectIcon(
    BuildContext context,
    int unreadCount, {
    bool filled = false,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(filled ? _connectActiveIcon : _connectIcon),
        if (unreadCount > 0)
          Positioned(
            right: -4,
            top: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: context.colors.questBlue,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                unreadCount > 99 ? '99+' : unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  height: 1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
