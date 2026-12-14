import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/push_device_service.dart';
import 'package:quest/core/services/push_payload.dart';
import 'package:quest/core/shell/widgets/singularity_nav_bar.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_notification_banner.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class MainShell extends ConsumerStatefulWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  StreamSubscription<String>? _localTapSub;
  StreamSubscription<String>? _fcmTapSub;

  @override
  void initState() {
    super.initState();
    _localTapSub =
        AppNotificationService().notificationTapStream.listen(_handleDeepLink);
    try {
      _fcmTapSub =
          ref.read(pushDeviceServiceProvider).tapRouteStream.listen(_handleDeepLink);
    } catch (_) {
      // Safe fallback in tests without LocalStorageService override.
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumePendingLinks());
  }

  Future<void> _consumePendingLinks() async {
    if (!mounted) return;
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
  void dispose() {
    _localTapSub?.cancel();
    _fcmTapSub?.cancel();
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
    if (index >= 0 && index < _tabRoutes.length) {
      context.go(_tabRoutes[index]);
    }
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
          const IncomingCallOverlay(),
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
        body: bodyWithOfflineBanner(
          Row(
            children: [
              NavigationRail(
                backgroundColor: context.colors.surface,
                selectedIndex: idx,
                onDestinationSelected: (i) => _onTap(context, i),
                labelType: NavigationRailLabelType.all,
                selectedIconTheme:
                    IconThemeData(color: context.colors.questBlue),
                selectedLabelTextStyle: TextStyle(
                  color: context.colors.questBlue,
                  fontWeight: FontWeight.w600,
                ),
                unselectedIconTheme: IconThemeData(
                  color: context.colors.textMuted,
                ),
                unselectedLabelTextStyle: TextStyle(
                  color: context.colors.textMuted,
                ),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: context.colors.questBlue,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: context.colors.questBlue.withValues(
                                alpha: 0.4,
                              ),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(LucideIcons.zap, color: Colors.white, size: 22),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Quest',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.house),
                    label: Text('Home'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.compass),
                    label: Text('Explore'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.camera, size: 24),
                    label: Text('Create'),
                  ),
                  NavigationRailDestination(
                    icon: _buildConnectIcon(unreadCount),
                    label: const Text('Connect'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(LucideIcons.user),
                    label: Text('You'),
                  ),
                ],
              ),
              Expanded(child: widget.child),
            ],
          ),
        ),
      );
    }

    // Mobile: bottom navigation bar (hidden on Create screen for immersive camera)
    return Scaffold(
      backgroundColor: context.colors.background,
      body: bodyWithOfflineBanner(widget.child),
      bottomNavigationBar: idx == 2
          ? null
          : SingularityNavBar(
              currentIndex: idx,
              onTap: (i) => _onTap(context, i),
              items: [
                const SingularityNavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Home',
                ),
                const SingularityNavItem(
                  icon: Icons.explore_outlined,
                  activeIcon: Icons.explore_rounded,
                  label: 'Explore',
                ),
                const SingularityNavItem(
                  icon: Icons.camera_alt_outlined,
                  activeIcon: Icons.camera_alt_rounded,
                  label: 'Create',
                ),
                SingularityNavItem(
                  icon: Icons.chat_bubble_outline_rounded,
                  activeIcon: Icons.chat_bubble_rounded,
                  label: 'Connect',
                  badgeCount: unreadCount,
                ),
                const SingularityNavItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: 'You',
                ),
              ],
            ),
    );
  }

  Widget _buildConnectIcon(int unreadCount) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(LucideIcons.users),
        if (unreadCount > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: Text(
                unreadCount > 9 ? '9+' : unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
