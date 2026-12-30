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
import 'package:quest/core/shell/widgets/singularity_nav_bar.dart';
import 'package:quest/core/widgets/quest_brand_mark.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_pillar_switcher_pill.dart';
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
    final currentIdx = _selectedIndex(context);

    if (index == 3) {
      if (currentIdx == 3) {
        // Re-tapping Connect while already on Connect toggles the floating
        // pillar switcher pill (Chats | Guilds | Events | Radar).
        HapticFeedback.selectionClick();
        ref.read(connectSwitcherPillOpenProvider.notifier).toggle();
      } else {
        // Return to the last active Connect pillar (Chats, Guilds, Events, or Radar).
        ref.read(connectSwitcherPillOpenProvider.notifier).close();
        context.go(_tabRoutes[index]);
      }
      return;
    }

    ref.read(connectSwitcherPillOpenProvider.notifier).close();
    context.go(_tabRoutes[index]);
  }

  void _onLongPress(BuildContext context, int index) {
    if (index != 3) return;
    HapticFeedback.mediumImpact();
    if (_selectedIndex(context) != 3) {
      context.go(_tabRoutes[3]);
    }
    ref.read(connectSwitcherPillOpenProvider.notifier).open();
  }

  void _onVerticalStep(BuildContext context, int index, int delta) {
    if (index != 3) return;
    if (_selectedIndex(context) != 3) {
      context.go(_tabRoutes[3]);
    }
    HapticFeedback.selectionClick();
    ref.read(connectSwitcherPillOpenProvider.notifier).close();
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
    final activeConnectTab = ref.watch(connectActiveTabProvider);
    final isConnectPillOpen =
        idx == 3 && ref.watch(connectSwitcherPillOpenProvider);

    Widget wrapWithConnectPillOverlay(Widget content, {required bool isWide}) {
      return Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                if (isConnectPillOpen) {
                  ref.read(connectSwitcherPillOpenProvider.notifier).close();
                }
                return null;
              },
            ),
          },
          child: Stack(
        children: [
          content,
          if (isConnectPillOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => ref
                    .read(connectSwitcherPillOpenProvider.notifier)
                    .close(),
                child: const SizedBox.expand(),
              ),
            ),
          Positioned(
            right: isWide ? null : 12,
            left: isWide ? 88 : null,
            bottom: 10,
            child: IgnorePointer(
              ignoring: !isConnectPillOpen,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                offset: isConnectPillOpen
                    ? Offset.zero
                    : const Offset(0, 0.35),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: isConnectPillOpen ? 1.0 : 0.0,
                  child: ConnectPillarSwitcherPill(
                    activeIndex: activeConnectTab,
                    unreadChatsCount: unreadCount,
                    onSelect: (pillarIdx) {
                      ref
                          .read(connectActiveTabProvider.notifier)
                          .select(pillarIdx);
                      ref
                          .read(connectSwitcherPillOpenProvider.notifier)
                          .close();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
        ),
      );
    }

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

    if (isWide) {
      // Desktop/tablet: side navigation rail
      return Scaffold(
        backgroundColor: context.colors.background,
        body: wrapWithConnectPillOverlay(
          bodyWithOfflineBanner(
            Row(
            children: [
              NavigationRail(
                backgroundColor: context.colors.surface,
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
                    icon: Icon(CupertinoIcons.house),
                    selectedIcon: Icon(CupertinoIcons.house_fill),
                    label: Text('Home'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(CupertinoIcons.compass),
                    selectedIcon: Icon(CupertinoIcons.compass_fill),
                    label: Text('Explore'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(CupertinoIcons.camera, size: 26),
                    selectedIcon: Icon(CupertinoIcons.camera_fill, size: 26),
                    label: Text('Create'),
                  ),
                  NavigationRailDestination(
                    icon: _buildConnectIcon(context, unreadCount, filled: false),
                    selectedIcon:
                        _buildConnectIcon(context, unreadCount, filled: true),
                    label: const Text('Connect'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(CupertinoIcons.person),
                    selectedIcon: Icon(CupertinoIcons.person_fill),
                    label: Text('You'),
                  ),
                ],
              ),
              Expanded(child: widget.child),
            ],
          ),
          ),
          isWide: true,
        ),
      );
    }

    // Mobile: bottom navigation bar (hidden on Create screen for immersive camera)
    return Scaffold(
      backgroundColor: context.colors.background,
      body: wrapWithConnectPillOverlay(
        bodyWithOfflineBanner(widget.child),
        isWide: false,
      ),
      bottomNavigationBar: idx == 2
          ? null
          : SingularityNavBar(
              currentIndex: idx,
              onTap: (i) => _onTap(context, i),
              onLongPress: (i) => _onLongPress(context, i),
              onVerticalStep: (i, delta) => _onVerticalStep(context, i, delta),
              items: [
                const SingularityNavItem(
                  icon: CupertinoIcons.house,
                  activeIcon: CupertinoIcons.house_fill,
                  label: 'Home',
                ),
                const SingularityNavItem(
                  icon: CupertinoIcons.compass,
                  activeIcon: CupertinoIcons.compass_fill,
                  label: 'Explore',
                ),
                const SingularityNavItem(
                  icon: CupertinoIcons.camera,
                  activeIcon: CupertinoIcons.camera_fill,
                  label: 'Create',
                ),
                SingularityNavItem(
                  icon: CupertinoIcons.person_2,
                  activeIcon: CupertinoIcons.person_2_fill,
                  label: 'Connect',
                  badgeCount: unreadCount,
                ),
                const SingularityNavItem(
                  icon: CupertinoIcons.person,
                  activeIcon: CupertinoIcons.person_fill,
                  label: 'You',
                ),
              ],
            ),
    );
  }

  Widget _buildConnectIcon(
    BuildContext context,
    int unreadCount, {
    bool filled = false,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(filled ? CupertinoIcons.person_2_fill : CupertinoIcons.person_2),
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
