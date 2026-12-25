import 'package:quest/core/widgets/app_avatar.dart';
import 'dart:async';

import 'package:livekit_client/livekit_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_e2e_badge.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_rating_sheet.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_devices_sheet.dart';

class CallScreen extends ConsumerStatefulWidget {
  final String callId;

  const CallScreen({super.key, required this.callId});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with WidgetsBindingObserver {
  Timer? _durationTimer;
  int _elapsedSeconds = 0;
  bool _ratingSheetOpen = false;
  bool _didPopOnTerminal = false;
  bool _pausedVideoOnBackground = false;
  bool _swapLocalAndRemote = false;
  StreamSubscription<CallSideKeyAction>? _sideKeySub;

  VideoTrack? _firstVideoTrack(Participant? participant) {
    if (participant == null) return null;
    for (final pub in participant.videoTrackPublications) {
      if (pub.track is VideoTrack && !pub.muted) {
        return pub.track as VideoTrack;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sideKeySub = CallHardwareService.instance.sideKeyActions.listen((action) {
      if (!mounted) return;
      if (action == CallSideKeyAction.toggleMute) {
        HapticFeedback.selectionClick();
        unawaited(ref.read(callControllerProvider.notifier).toggleMute());
      } else if (action == CallSideKeyAction.end) {
        HapticFeedback.mediumImpact();
        unawaited(ref.read(callControllerProvider.notifier).endCall());
      }
    });
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final active = ref.read(callControllerProvider);
      if (active.remoteParticipantId != null || active.connectedAt != null) {
        _syncElapsedFromState(active);
        _ensureTimerRunning();
      }
      if (active.session?.id != widget.callId) {
        ref.read(callControllerProvider.notifier).joinCallSession(widget.callId);
      }
    });
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      HapticFeedback.selectionClick();
      unawaited(ref.read(callControllerProvider.notifier).toggleMute());
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      HapticFeedback.mediumImpact();
      unawaited(ref.read(callControllerProvider.notifier).endCall());
      return true;
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (!CallHardwareService.isMobile) return;
    final active = ref.read(callControllerProvider);
    if (active.session?.callType != CallType.video || !active.isConnected) {
      return;
    }
    if (lifecycleState == AppLifecycleState.paused &&
        active.isLocalVideoEnabled) {
      _pausedVideoOnBackground = true;
      unawaited(ref.read(callControllerProvider.notifier).toggleCamera());
    } else if (lifecycleState == AppLifecycleState.resumed &&
        _pausedVideoOnBackground) {
      _pausedVideoOnBackground = false;
      if (!active.isLocalVideoEnabled) {
        unawaited(ref.read(callControllerProvider.notifier).toggleCamera());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    _sideKeySub?.cancel();
    _durationTimer?.cancel();
    super.dispose();
  }

  void _syncElapsedFromState(ActiveCallState active) {
    final start = active.connectedAt ?? active.session?.answeredAt;
    if (start != null) {
      final secs = DateTime.now().difference(start).inSeconds;
      _elapsedSeconds = secs < 0 ? 0 : secs;
    }
  }

  void _ensureTimerRunning() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final active = ref.read(callControllerProvider);
      final start = active.connectedAt ?? active.session?.answeredAt;
      setState(() {
        if (start != null) {
          final secs = DateTime.now().difference(start).inSeconds;
          _elapsedSeconds = secs < 0 ? 0 : secs;
        } else {
          _elapsedSeconds++;
        }
      });
    });
  }

  String _formatDuration(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _discardLabel(CallDiscardReason reason) {
    switch (reason) {
      case CallDiscardReason.busy:
        return 'User busy';
      case CallDiscardReason.missed:
        return 'Missed call';
      case CallDiscardReason.disconnect:
        return 'Disconnected';
      case CallDiscardReason.hangup:
        return 'Call ended';
    }
  }

  void _safePopIfPossible() {
    if (_didPopOnTerminal || !mounted) return;
    _didPopOnTerminal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.canPop()) {
        context.pop();
      }
    });
  }

  Future<void> _presentRatingAndExit(bool isVideoCall) async {
    if (_ratingSheetOpen || !mounted) return;
    _ratingSheetOpen = true;
    unawaited(AppNotificationService().cancelCallNotification());
    await CallRatingSheet.show(context, isVideoCall: isVideoCall);
    _ratingSheetOpen = false;
    _safePopIfPossible();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = ref.watch(callControllerProvider);
    final session = state.session;
    final isVideoCall = session?.callType == CallType.video;

    ref.listen<ActiveCallState>(callControllerProvider, (prev, next) {
      if ((next.remoteParticipantId != null &&
              prev?.remoteParticipantId == null) ||
          (next.connectedAt != null && prev?.connectedAt == null)) {
        _syncElapsedFromState(next);
        _ensureTimerRunning();
        if (next.session != null && !CallHardwareService.isAndroid) {
          unawaited(
            AppNotificationService().showOngoingCallNotification(
              callId: next.session!.id,
              peerName: next.peer?.displayName ?? 'Explorer',
              isVideo: next.session!.callType == CallType.video,
            ),
          );
        }
      }
      if (next.awaitingPostCallRating && prev?.awaitingPostCallRating != true) {
        _durationTimer?.cancel();
        _presentRatingAndExit(next.session?.callType == CallType.video);
        return;
      }
      if (next.session?.isTerminal == true &&
          prev?.session?.isTerminal != true &&
          !next.awaitingPostCallRating) {
        unawaited(AppNotificationService().cancelCallNotification());
        _safePopIfPossible();
      }
    });

    final discardReason = state.lastDiscardReason ?? session?.discardReason;
    final statusLabel = state.isReconnecting
        ? 'Reconnecting…'
        : state.isPeerReconnecting
            ? 'Peer reconnecting…'
            : state.errorMessage != null
                ? 'Connection issue'
                : discardReason != null
                    ? _discardLabel(discardReason)
                    : state.remoteParticipantId != null
                        ? _formatDuration(_elapsedSeconds)
                        : (session?.status == CallStatus.accepted
                            ? 'Connecting…'
                            : (session?.receivedAt != null
                                ? 'Ringing…'
                                : 'Calling…'));

    Widget buildBody() {
      final remoteVideoTrack = _firstVideoTrack(
        state.room?.remoteParticipants.values.firstOrNull,
      );
      final localVideoTrack = _firstVideoTrack(state.room?.localParticipant);

      final showRemoteVideo = session != null &&
          remoteVideoTrack != null &&
          state.remoteParticipantId != null &&
          state.isRemoteVideoEnabled;

      final showLocalVideo = isVideoCall &&
          localVideoTrack != null &&
          state.isLocalVideoEnabled;
      final mainIsLocal = _swapLocalAndRemote && showLocalVideo;
      final mainTrack = mainIsLocal
          ? localVideoTrack
          : (showRemoteVideo ? remoteVideoTrack : null);
      final pipTrack = mainIsLocal
          ? (showRemoteVideo ? remoteVideoTrack : null)
          : (showLocalVideo ? localVideoTrack : null);
      final pipIsLocal = !mainIsLocal && showLocalVideo;

      return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (mainTrack != null)
            VideoTrackRenderer(
              mainTrack,
              fit: VideoViewFit.cover,
              mirrorMode: mainIsLocal
                  ? VideoViewMirrorMode.auto
                  : VideoViewMirrorMode.off,
            )
          else
            _AudioCallBackdrop(
              peerName: state.peer?.displayName ?? 'Explorer',
              avatarUrl: state.peer?.avatarUrl,
              statusLabel: statusLabel,
            ),
          if (pipTrack != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 68,
              right: 16,
              width: CallHardwareService.isMobile ? 112 : 192,
              height: CallHardwareService.isMobile ? 156 : 112,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _swapLocalAndRemote = !_swapLocalAndRemote);
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: VideoTrackRenderer(
                    pipTrack,
                    fit: VideoViewFit.cover,
                    mirrorMode: pipIsLocal
                        ? VideoViewMirrorMode.auto
                        : VideoViewMirrorMode.off,
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (context.canPop()) context.pop();
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.72),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.chevronDown,
                            color: colors.textPrimary,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Center(
                          child: state.emojiFingerprint.isNotEmpty
                              ? CallE2eBadge(
                                  emojis: state.emojiFingerprint,
                                  isVerified: state.isE2eVerified,
                                  peerName:
                                      state.peer?.displayName ?? 'Explorer',
                                )
                              : (showRemoteVideo
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        statusLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink()),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                const Spacer(),
                if (state.isReconnecting ||
                    state.isPeerReconnecting ||
                    state.connectionQuality == ConnectionQuality.poor ||
                    state.connectionQuality == ConnectionQuality.lost)
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.wifiOff,
                          color: Colors.black87,
                          size: 15,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          state.isReconnecting
                              ? 'Reconnecting…'
                              : state.isPeerReconnecting
                                  ? 'Waiting for peer to reconnect…'
                                  : 'Weak connection',
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (state.errorMessage != null &&
                    state.errorMessage!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.crimson.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.circleAlert,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: colors.textMuted.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _CallControlButton(
                            icon: state.isMuted
                                ? LucideIcons.micOff
                                : LucideIcons.mic,
                            label: state.isMuted ? 'Unmute' : 'Mute',
                            active: state.isMuted,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(callControllerProvider.notifier)
                                  .toggleMute();
                            },
                          ),
                          if (CallHardwareService.isMobile)
                            _CallControlButton(
                              icon: state.isSpeakerOn
                                  ? LucideIcons.volume2
                                  : LucideIcons.volume1,
                              label: 'Speaker',
                              active: state.isSpeakerOn,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(callControllerProvider.notifier)
                                    .toggleSpeaker();
                              },
                            ),
                          if (isVideoCall) ...[
                            _CallControlButton(
                              icon: state.isLocalVideoEnabled
                                  ? LucideIcons.video
                                  : LucideIcons.videoOff,
                              label: 'Video',
                              active: !state.isLocalVideoEnabled,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(callControllerProvider.notifier)
                                    .toggleCamera();
                              },
                            ),
                            if (CallHardwareService.isMobile)
                              _CallControlButton(
                                icon: LucideIcons.refreshCw,
                                label: 'Flip',
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  ref
                                      .read(callControllerProvider.notifier)
                                      .switchCamera();
                                },
                              ),
                          ],
                          if (!CallHardwareService.isMobile) ...[
                            _CallControlButton(
                              icon: LucideIcons.monitorUp,
                              label: 'Share',
                              active: state.isScreenSharing,
                              onTap: () {
                                ref
                                    .read(callControllerProvider.notifier)
                                    .toggleScreenShare();
                              },
                            ),
                            if (state.room != null)
                              _CallControlButton(
                                icon: LucideIcons.slidersHorizontal,
                                label: 'Devices',
                                onTap: () => DesktopCallDevicesSheet.show(
                                  context,
                                  room: state.room!,
                                  isVideoCall: isVideoCall,
                                ),
                              ),
                          ],
                          _CallControlButton(
                            icon: LucideIcons.phoneOff,
                            label: 'End',
                            backgroundColor: colors.crimson,
                            foregroundColor: Colors.white,
                            onTap: () async {
                              HapticFeedback.mediumImpact();
                              unawaited(
                                AppNotificationService()
                                    .cancelCallNotification(),
                              );
                              await ref
                                  .read(callControllerProvider.notifier)
                                  .endCall();
                              final latest = ref.read(callControllerProvider);
                              if (!latest.awaitingPostCallRating) {
                                _safePopIfPossible();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    }

    final room = state.room;
    return room != null
        ? ListenableBuilder(
            listenable: room,
            builder: (_, _) => buildBody(),
          )
        : buildBody();
  }
}

class _AudioCallBackdrop extends StatelessWidget {
  final String peerName;
  final String? avatarUrl;
  final String statusLabel;

  const _AudioCallBackdrop({
    required this.peerName,
    required this.avatarUrl,
    required this.statusLabel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 52,
            backgroundColor: colors.questBlue.withValues(alpha: 0.18),
            backgroundImage: avatarUrl != null && avatarUrl!.isNotEmpty
                ? AppAvatar.cachedImageProvider(avatarUrl!)
                : null,
            child: (avatarUrl == null || avatarUrl!.isEmpty)
                ? Text(
                    peerName.isNotEmpty ? peerName[0].toUpperCase() : 'E',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: colors.questBlue,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 20),
          Text(
            peerName,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            statusLabel,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _CallControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final VoidCallback onTap;

  const _CallControlButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bg = backgroundColor ??
        (active
            ? colors.questBlue.withValues(alpha: 0.22)
            : colors.surface);
    final fg = foregroundColor ??
        (active ? colors.questBlue : colors.textPrimary);

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Icon(icon, color: fg, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
