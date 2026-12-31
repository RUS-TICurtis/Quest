import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_ambient_backdrop.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_audio_route_sheet.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_avatar_pulse.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_glass_control_dock.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_header_bar.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_rating_sheet.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_video_upgrade_banner.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_devices_popover.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_shortcuts.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/draggable_call_pip_preview.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_screen.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Full-screen 1:1 Voice & Video Call stage with Atmospheric Ambient Glow,
/// Warm Satin Glass controls, dual PiP, mid-call voice→video upgrade, and
/// Telegram Desktop focus-safe keyboard ergonomics.
class CallScreen extends ConsumerStatefulWidget {
  final String callId;
  final CallLaunchAction launchAction;

  const CallScreen({
    super.key,
    required this.callId,
    this.launchAction = CallLaunchAction.inspect,
  });

  static CallLaunchAction parseLaunchAction(String? raw) {
    return switch (raw?.toLowerCase()) {
      'accept' => CallLaunchAction.accept,
      'decline' => CallLaunchAction.decline,
      _ => CallLaunchAction.inspect,
    };
  }

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  Timer? _durationTicker;
  Timer? _hudAutoHideTimer;
  Duration _elapsed = Duration.zero;
  bool _swapVideoStreams = false;
  bool _hudVisible = true;
  bool _ratingSheetOpen = false;
  StreamSubscription<CallSideKeyAction>? _sideKeySub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = ref.read(callControllerProvider.notifier);
      ctrl.setMinimized(false);
      unawaited(
        ctrl.joinCallSession(widget.callId, action: widget.launchAction),
      );
      if (widget.launchAction == CallLaunchAction.decline && mounted) {
        _popSafely();
      }
    });
    _durationTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final connectedAt = ref.read(callControllerProvider).connectedAt;
      if (connectedAt != null) {
        setState(() => _elapsed = DateTime.now().difference(connectedAt));
      }
    });
    _sideKeySub = CallHardwareService.instance.sideKeyActions.listen(_onSideKey);
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
  }

  @override
  void dispose() {
    _durationTicker?.cancel();
    _hudAutoHideTimer?.cancel();
    _sideKeySub?.cancel();
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    super.dispose();
  }

  void _onSideKey(CallSideKeyAction action) {
    if (!mounted) return;
    final ctrl = ref.read(callControllerProvider.notifier);
    final callState = ref.read(callControllerProvider);
    if (callState.isIncomingRinging) {
      switch (action) {
        case CallSideKeyAction.answer:
          if (callState.session != null) {
            unawaited(ctrl.acceptIncomingCall(callState.session!));
          }
        case CallSideKeyAction.silence:
          ctrl.silenceIncomingRing();
        case CallSideKeyAction.decline:
          if (callState.session != null) {
            unawaited(ctrl.declineIncomingCall(callState.session!));
            _popSafely();
          }
        case CallSideKeyAction.toggleMute:
        case CallSideKeyAction.end:
          break;
      }
      return;
    }
    switch (action) {
      case CallSideKeyAction.toggleMute:
        unawaited(ctrl.toggleMute());
      case CallSideKeyAction.end:
        unawaited(_endAndClose());
      case CallSideKeyAction.answer:
      case CallSideKeyAction.silence:
      case CallSideKeyAction.decline:
        break;
    }
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    final callState = ref.read(callControllerProvider);
    final ctrl = ref.read(callControllerProvider.notifier);

    if (callState.isIncomingRinging && callState.session != null) {
      final incomingAction = DesktopCallShortcuts.resolveIncomingCallKey(event);
      if (incomingAction == null) return false;
      switch (incomingAction) {
        case DesktopCallShortcutAction.answerIncoming:
          unawaited(ctrl.acceptIncomingCall(callState.session!));
          return true;
        case DesktopCallShortcutAction.declineIncoming:
          unawaited(ctrl.declineIncomingCall(callState.session!));
          _popSafely();
          return true;
        case DesktopCallShortcutAction.silenceIncoming:
          ctrl.silenceIncomingRing();
          return true;
        default:
          return false;
      }
    }

    final action = DesktopCallShortcuts.resolveActiveCallKey(event);
    if (action == null) return false;
    switch (action) {
      case DesktopCallShortcutAction.toggleMute:
        unawaited(ctrl.toggleMute());
        return true;
      case DesktopCallShortcutAction.toggleVideo:
        unawaited(ctrl.toggleCamera());
        return true;
      case DesktopCallShortcutAction.toggleScreenShare:
        unawaited(ctrl.toggleScreenShare());
        return true;
      case DesktopCallShortcutAction.minimize:
        _minimizeCall();
        return true;
      case DesktopCallShortcutAction.endCall:
        unawaited(_endAndClose());
        return true;
      default:
        return false;
    }
  }

  void _minimizeCall() {
    ref.read(callControllerProvider.notifier).setMinimized(true);
    _popSafely();
  }

  void _popSafely() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/connect');
    }
  }

  Future<void> _endAndClose() async {
    await ref.read(callControllerProvider.notifier).endCall();
    if (!mounted) return;
    final st = ref.read(callControllerProvider);
    if (!st.awaitingPostCallRating) {
      await ref.read(callControllerProvider.notifier).dismissPostCallSummary();
      _popSafely();
    }
  }

  Future<void> _openAudioSelector(ActiveCallState st) async {
    final isDesktop =
        !CallHardwareService.isMobile || MediaQuery.sizeOf(context).width >= 680;
    if (isDesktop) {
      await DesktopCallDevicesPopover.show(
        context,
        room: st.room,
        isVideoCall: st.isVideoCallActive,
      );
      return;
    }
    final ctrl = ref.read(callControllerProvider.notifier);
    await ctrl.refreshAudioRoutes();
    if (!mounted) return;
    final refreshed = ref.read(callControllerProvider);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => CallAudioRouteSheet(
        routes: refreshed.availableAudioRoutes,
        activeRoute: refreshed.activeAudioRoute,
        onSelect: (route) => unawaited(ctrl.setAudioRoute(route)),
      ),
    );
  }

  void _toggleVideoHud() {
    setState(() => _hudVisible = !_hudVisible);
    _hudAutoHideTimer?.cancel();
    if (_hudVisible) {
      _hudAutoHideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && ref.read(callControllerProvider).isVideoCallActive) {
          setState(() => _hudVisible = false);
        }
      });
    }
  }

  String _formatElapsed() {
    final mins = _elapsed.inMinutes.toString().padLeft(2, '0');
    final secs = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    if (_elapsed.inHours > 0) {
      return '${_elapsed.inHours}:$mins:$secs';
    }
    return '$mins:$secs';
  }

  String _statusSubtitle(ActiveCallState st) {
    if (st.phase == CallPhase.outgoingRinging) {
      return st.session?.receivedAt != null ? 'Ringing…' : 'Calling…';
    }
    if (st.phase == CallPhase.connecting) return 'Connecting…';
    if (st.phase == CallPhase.reconnecting) return 'Reconnecting…';
    if (st.isPeerReconnecting) return 'Peer reconnecting…';
    if (st.phase == CallPhase.connected) return _formatElapsed();
    if (st.errorMessage != null) return st.errorMessage!;
    return 'Call ended';
  }

  VideoTrack? _resolveRemoteVideo(Room? room) {
    final remote = room?.remoteParticipants.values.firstOrNull;
    if (remote == null) return null;
    for (final pub in remote.videoTrackPublications) {
      if (pub.subscribed && !pub.muted && pub.track is VideoTrack) {
        return pub.track as VideoTrack;
      }
    }
    return null;
  }

  VideoTrack? _resolveLocalVideo(Room? room) {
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
    final ctrl = ref.read(callControllerProvider.notifier);

    ref.listen<ActiveCallState>(callControllerProvider, (prev, next) {
      if (!mounted) return;
      if (next.phase == CallPhase.ended &&
          next.awaitingPostCallRating &&
          !_ratingSheetOpen) {
        _ratingSheetOpen = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await CallRatingSheet.show(
            context,
            isVideoCall: next.isVideoCallActive,
          );
          _ratingSheetOpen = false;
          if (!mounted) return;
          await ref
              .read(callControllerProvider.notifier)
              .dismissPostCallSummary();
          _popSafely();
        });
      } else if (next.phase == CallPhase.ended &&
          !next.awaitingPostCallRating &&
          prev?.phase != CallPhase.ended) {
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (!mounted) return;
          unawaited(
            ref.read(callControllerProvider.notifier).dismissPostCallSummary(),
          );
          _popSafely();
        });
      }
    });

    final peerName = st.peer?.displayName ?? 'Quest Explorer';
    final peerAvatar = st.peer?.avatarUrl;

    // 1. Full-screen Incoming Ringing mode (e.g. lockscreen / notification body tap)
    if (st.isIncomingRinging && st.session != null) {
      final session = st.session!;
      return IncomingCallScreen(
        callerName: peerName,
        callerAvatarUrl: peerAvatar,
        isVideo: session.callType == CallType.video,
        isSilenced: st.phase == CallPhase.incomingSilenced,
        onAnswer: () => unawaited(ctrl.acceptIncomingCall(session)),
        onDecline: () {
          unawaited(ctrl.declineIncomingCall(session));
          _popSafely();
        },
        onSilence: ctrl.silenceIncomingRing,
        onQuickReply: session.roomId == null
            ? null
            : (replyText) {
                unawaited(
                  ref.read(chatProvider.notifier).sendMessage(
                        threadId: session.roomId!,
                        text: replyText,
                      ),
                );
                unawaited(ctrl.declineIncomingCall(session));
                _popSafely();
              },
      );
    }

    final remoteVideo = _resolveRemoteVideo(st.room);
    final localVideo = st.isLocalVideoEnabled ? _resolveLocalVideo(st.room) : null;
    final hasAnyVideo = remoteVideo != null || localVideo != null;
    final isDesktop =
        !CallHardwareService.isMobile || MediaQuery.sizeOf(context).width >= 680;

    // 2. Android OS Picture-in-Picture mode: edge-to-edge video, zero overlapping HUD
    if (st.isInOsPip) {
      final pipTrack = remoteVideo ?? localVideo;
      return Scaffold(
        backgroundColor: Colors.black,
        body: pipTrack != null
            ? VideoTrackRenderer(pipTrack, fit: VideoViewFit.cover)
            : CallAmbientBackdrop(
                avatarUrl: peerAvatar,
                phase: st.phase,
                isPeerSpeaking: st.isPeerSpeaking,
                child: Center(
                  child: CallAvatarPulse(
                    displayName: peerName,
                    avatarUrl: peerAvatar,
                    isPulsing: st.isPeerSpeaking,
                    radius: 34,
                  ),
                ),
              ),
      );
    }

    final primaryTrack =
        _swapVideoStreams ? (localVideo ?? remoteVideo) : (remoteVideo ?? localVideo);
    final secondaryTrack =
        _swapVideoStreams ? remoteVideo : (remoteVideo != null ? localVideo : null);
    final primaryMirrored = primaryTrack != null && primaryTrack == localVideo;
    final secondaryMirrored =
        secondaryTrack != null && secondaryTrack == localVideo;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _minimizeCall();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: MouseRegion(
          onHover: hasAnyVideo && !_hudVisible
              ? (_) => setState(() => _hudVisible = true)
              : null,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: hasAnyVideo ? _toggleVideoHud : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasAnyVideo && primaryTrack != null)
                  VideoTrackRenderer(
                    primaryTrack,
                    fit: VideoViewFit.cover,
                    mirrorMode: primaryMirrored
                        ? VideoViewMirrorMode.mirror
                        : VideoViewMirrorMode.off,
                  )
                else
                  CallAmbientBackdrop(
                    avatarUrl: peerAvatar,
                    phase: st.phase,
                    isPeerSpeaking: st.isPeerSpeaking,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 70),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CallAvatarPulse(
                              displayName: peerName,
                              avatarUrl: peerAvatar,
                              isPulsing: st.isPeerSpeaking ||
                                  st.phase == CallPhase.outgoingRinging,
                              haloColor: st.phase == CallPhase.reconnecting
                                  ? AppColors.amber
                                  : AppColors.emerald,
                              radius: 62,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              peerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _statusSubtitle(st),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Draggable 4-corner spring preview PiP when both video streams active
                if (secondaryTrack != null)
                  DraggableCallPipPreview(
                    track: secondaryTrack,
                    isMirrored: secondaryMirrored,
                    isMuted: st.isMuted,
                    isDesktop: isDesktop,
                    onSwapStreams: () =>
                        setState(() => _swapVideoStreams = !_swapVideoStreams),
                    onFlipCamera: CallHardwareService.isMobile
                        ? () => unawaited(ctrl.switchCamera())
                        : null,
                  ),

                // Top Satin Glass Header (peer name + live timer + E2EE badge side by side)
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: (!hasAnyVideo || _hudVisible) ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: hasAnyVideo && !_hudVisible,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: CallHeaderBar(
                        peerName: peerName,
                        statusSubtitle: _statusSubtitle(st),
                        quality: st.connectionQuality,
                        emojiFingerprint: st.emojiFingerprint,
                        isE2eVerified: st.isE2eVerified,
                        isHeldBySystemPhone: st.isHeldBySystemPhone,
                        onMinimize: _minimizeCall,
                      ),
                    ),
                  ),
                ),

                // Mid-call voice-to-video upgrade consent card
                if (st.incomingVideoUpgradeRequest)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 128,
                    child: Center(
                      child: CallVideoUpgradeBanner(
                        peerName: peerName,
                        onAccept: () => unawaited(ctrl.acceptVideoUpgrade()),
                        onDecline: () => unawaited(ctrl.declineVideoUpgrade()),
                      ),
                    ),
                  ),

                // Bottom Stationary Satin Glass Control Dock
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: (!hasAnyVideo || _hudVisible) ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: hasAnyVideo && !_hudVisible,
                    child: SafeArea(
                      top: false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                          child: CallGlassControlDock(
                            isMuted: st.isMuted,
                            audioRoute: st.activeAudioRoute,
                            isLocalVideoEnabled: st.isLocalVideoEnabled,
                            isVideoUpgradePending: st.isVideoUpgradePending,
                            isScreenSharing: st.isScreenSharing,
                            isMobile: CallHardwareService.isMobile,
                            onToggleMute: () => unawaited(ctrl.toggleMute()),
                            onAudioRouteOrDevices: () =>
                                unawaited(_openAudioSelector(st)),
                            onToggleVideo: () => unawaited(ctrl.toggleCamera()),
                            onSwitchCamera: CallHardwareService.isMobile
                                ? () => unawaited(ctrl.switchCamera())
                                : null,
                            onToggleScreenShare: !CallHardwareService.isMobile
                                ? () => unawaited(ctrl.toggleScreenShare())
                                : null,
                            onEndCall: () => unawaited(_endAndClose()),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
