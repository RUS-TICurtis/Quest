import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/router/app_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';

/// Persistent floating banner shown across all routes when a call is active
/// and minimized (i.e. current route is not `/call/:id`).
class ActiveCallBanner extends ConsumerWidget {
  const ActiveCallBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final callState = ref.watch(callControllerProvider);
    final session = callState.session;
    if (session == null ||
        session.isTerminal ||
        callState.awaitingPostCallRating) {
      return const SizedBox.shrink();
    }

    final router = ref.watch(appRouterProvider);
    final colors = context.colors;
    final peerName = callState.peer?.displayName ?? 'Active Call';
    final isVideo = session.callType == CallType.video;

    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final currentLoc =
            router.routerDelegate.currentConfiguration.uri.path;
        if (currentLoc.startsWith('/call/')) {
          return const SizedBox.shrink();
        }

        return SafeArea(
          bottom: false,
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                router.push('/call/${session.id}');
              },
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: colors.emerald,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      isVideo ? LucideIcons.video : LucideIcons.phoneCall,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            callState.isConnected
                                ? 'Tap to return to call'
                                : 'Connecting…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _BannerCircleAction(
                      icon: callState.isMuted
                          ? LucideIcons.micOff
                          : LucideIcons.mic,
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                      semanticLabel: callState.isMuted ? 'Unmute' : 'Mute',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref.read(callControllerProvider.notifier).toggleMute();
                      },
                    ),
                    const SizedBox(width: 8),
                    _BannerCircleAction(
                      icon: LucideIcons.phoneOff,
                      backgroundColor: colors.crimson,
                      semanticLabel: 'End call',
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        ref.read(callControllerProvider.notifier).endCall();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BannerCircleAction extends StatelessWidget {
  final IconData icon;
  final Color backgroundColor;
  final String semanticLabel;
  final VoidCallback onTap;

  const _BannerCircleAction({
    required this.icon,
    required this.backgroundColor,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 16),
        ),
      ),
    );
  }
}
