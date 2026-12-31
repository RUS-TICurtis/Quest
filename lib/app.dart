import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/services/share/inbound_share_controller.dart';
import 'package:quest/core/services/share/inbound_share_router.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/active_call_banner.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/stage/presentation/widgets/active_room_mini_bar.dart';
import 'core/router/app_router.dart';
import 'core/services/app_launcher_service.dart';
import 'core/services/app_notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/quest_scroll_behavior.dart';
import 'core/theme/theme_mode_provider.dart';

/// Global root ScaffoldMessenger key for dispatching app-wide persistent snackbars.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>(debugLabel: 'rootScaffoldMessenger');

class QuestApp extends ConsumerWidget {
  const QuestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    AppLauncherService.instance.initialize(router);
    AppNotificationService().bindRouter(router);
    unawaited(ref.read(inboundShareProvider.notifier).initialize());

    ref.listen<AuthState>(authProvider, (prev, next) {
      final prevLevel = prev?.accessLevel;
      final nextLevel = next.accessLevel;
      if (prevLevel != AccessLevel.member && nextLevel == AccessLevel.member) {
        ref.read(inboundShareProvider.notifier).resumeDeferredAfterLogin();
      } else if (prevLevel == AccessLevel.member &&
          nextLevel != AccessLevel.member) {
        unawaited(ref.read(inboundShareProvider.notifier).handleLogout());
      }
    });

    ref.listen<InboundShareState>(inboundShareProvider, (_, next) {
      final payload = next.activePayload;
      if (payload == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final navContext = router.routerDelegate.navigatorKey.currentContext;
        if (navContext == null || !navContext.mounted) return;
        unawaited(
          dispatchInboundShare(
            context: navContext,
            ref: ref,
            router: router,
            payload: payload,
            messengerKey: rootScaffoldMessengerKey,
          ),
        );
      });
    });

    ref.listen(chatProvider, (_, next) {
      final threads = next.asData?.value.threads;
      if (threads == null) return;
      final totalUnread = threads.fold<int>(0, (sum, t) => sum + t.unread);
      AppLauncherService.instance.syncUnreadCount(totalUnread);

      final recent = threads
          .where((t) => !t.isAiCoach)
          .take(6)
          .map((t) => (id: t.id, name: t.name))
          .toList();
      ref.read(inboundShareProvider.notifier).syncDirectShareContacts(recent);
    });
    return MaterialApp.router(
      title: 'Quest',
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      scrollBehavior: const QuestScrollBehavior(),
      routerConfig: router,
      builder: (context, child) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            try {
              ref.read(chatProvider.notifier).recordPresenceActivity();
            } catch (error) {
              debugPrint('[QuestApp] Presence activity update failed: $error');
            }
          },
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (_) => Stack(
                  children: [
                    ?child,
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ActiveCallBanner(),
                          ActiveRoomMiniBar(),
                          IncomingCallOverlay(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
