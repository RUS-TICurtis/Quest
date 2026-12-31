import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/router/app_router.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/floating_video_call_pip.dart';

/// Minimized in-app call presenter mounted globally in QuestApp:
/// - For active video calls: renders draggable 4-corner spring [FloatingVideoCallPip].
/// - For active voice calls: renders a slim floating Satin Glass pill bar with
///   live `tabularFigures` elapsed timer, Mute, and End controls.
class ActiveCallBanner extends ConsumerStatefulWidget {
  const ActiveCallBanner({super.key});

  @override
  ConsumerState<ActiveCallBanner> createState() => _ActiveCallBannerState();
}

class _ActiveCallBannerState extends ConsumerState<ActiveCallBanner> {
  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _phoneOffIcon = LucideIcons.phoneOff;

  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final connectedAt = ref.read(callControllerProvider).connectedAt;
      if (connectedAt != null) {
        setState(() => _elapsed = DateTime.now().difference(connectedAt));
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatDuration(ActiveCallState st) {
    if (st.phase == CallPhase.reconnecting) return 'Reconnecting…';
    if (st.phase == CallPhase.outgoingRinging) return 'Calling…';
    if (st.phase == CallPhase.connecting) return 'Connecting…';
    if (st.connectedAt == null) return 'In call';
    final mins = _elapsed.inMinutes.toString().padLeft(2, '0');
    final secs = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  VideoTrack? _remoteVideo(Room? room) {
    final remote = room?.remoteParticipants.values.firstOrNull;
    if (remote == null) return null;
    for (final pub in remote.videoTrackPublications) {
      if (pub.subscribed && !pub.muted && pub.track is VideoTrack) {
        return pub.track as VideoTrack;
      }
    }
    return null;
  }

  VideoTrack? _localVideo(Room? room) {
    final local = room?.localParticipant;
    if (local == null) return null;
    for (final pub in local.videoTrackPublications) {
      if (!pub.muted && pub.track is VideoTrack) {
        return pub.track as VideoTrack;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(callControllerProvider);
    final session = st.session;
    final hasLiveCall = session != null &&
        !session.isTerminal &&
        st.phase != CallPhase.idle &&
        st.phase != CallPhase.ended &&
        !st.isIncomingRinging &&
        !st.awaitingPostCallRating;

    if (!hasLiveCall) return const SizedBox.shrink();

    final router = ref.watch(appRouterProvider);
    final currentLoc = router.routerDelegate.currentConfiguration.uri.path;
    final onCallRoute = currentLoc.startsWith('/call/');
    if (onCallRoute && !st.isMinimized) {
      return const SizedBox.shrink();
    }

    final ctrl = ref.read(callControllerProvider.notifier);
    final peerName = st.peer?.displayName ?? 'Quest Call';
    final durationText = _formatDuration(st);
    final isDesktop =
        !CallHardwareService.isMobile || MediaQuery.sizeOf(context).width >= 680;

    void openCall() {
      ctrl.setMinimized(false);
      router.push('/call/${session.id}');
    }

    if (st.isVideoCallActive) {
      return Positioned.fill(
        child: FloatingVideoCallPip(
          remoteVideoTrack: _remoteVideo(st.room),
          localVideoTrack: st.isLocalVideoEnabled ? _localVideo(st.room) : null,
          peerName: peerName,
          durationText: durationText,
          isMuted: st.isMuted,
          isDesktop: isDesktop,
          onExpand: openCall,
          onToggleMute: () => unawaited(ctrl.toggleMute()),
          onEndCall: () => unawaited(ctrl.endCall()),
        ),
      );
    }

    // Slim floating Warm Satin Glass voice-call pill positioned cleanly without hiding AppBar back/title
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    openCall();
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppColors.emerald.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.26),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                peerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                unawaited(ctrl.toggleMute());
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: st.isMuted
                                      ? Colors.white
                                      : Colors.black.withValues(alpha: 0.20),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  st.isMuted ? _micOffIcon : _micIcon,
                                  size: 15,
                                  color: st.isMuted
                                      ? const Color(0xFF0F172A)
                                      : Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                unawaited(ctrl.endCall());
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: const BoxDecoration(
                                  color: AppColors.crimson,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  _phoneOffIcon,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
