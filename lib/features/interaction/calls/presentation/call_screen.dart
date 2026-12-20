import 'package:quest/core/widgets/app_avatar.dart';
import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_e2e_badge.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_rating_sheet.dart';

class CallScreen extends ConsumerStatefulWidget {
  final String callId;

  const CallScreen({super.key, required this.callId});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  Timer? _durationTimer;
  int _elapsedSeconds = 0;
  bool _ratingSheetOpen = false;
  VideoViewController? _localVideoController;
  RtcEngine? _localControllerEngine;
  VideoViewController? _remoteVideoController;
  RtcEngine? _remoteControllerEngine;
  int? _remoteControllerUid;
  String? _remoteControllerChannelId;

  VideoViewController _getOrCreateLocalController(RtcEngine engine) {
    if (_localVideoController != null && _localControllerEngine == engine) {
      return _localVideoController!;
    }
    _localControllerEngine = engine;
    _localVideoController = VideoViewController(
      rtcEngine: engine,
      canvas: const VideoCanvas(uid: 0),
    );
    return _localVideoController!;
  }

  VideoViewController _getOrCreateRemoteController(
    RtcEngine engine,
    int remoteUid,
    String channelId,
  ) {
    if (_remoteVideoController != null &&
        _remoteControllerEngine == engine &&
        _remoteControllerUid == remoteUid &&
        _remoteControllerChannelId == channelId) {
      return _remoteVideoController!;
    }
    _remoteControllerEngine = engine;
    _remoteControllerUid = remoteUid;
    _remoteControllerChannelId = channelId;
    _remoteVideoController = VideoViewController.remote(
      rtcEngine: engine,
      canvas: VideoCanvas(uid: remoteUid),
      connection: RtcConnection(channelId: channelId),
    );
    return _remoteVideoController!;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final active = ref.read(callControllerProvider);
      if (active.remoteUid != null) {
        _ensureTimerRunning();
      }
      if (active.session?.id != widget.callId) {
        ref.read(callControllerProvider.notifier).joinCallSession(widget.callId);
      }
    });
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    super.dispose();
  }

  void _ensureTimerRunning() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _elapsedSeconds++);
      }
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

  Future<void> _presentRatingAndExit(bool isVideoCall) async {
    if (_ratingSheetOpen || !mounted) return;
    _ratingSheetOpen = true;
    await CallRatingSheet.show(context, isVideoCall: isVideoCall);
    _ratingSheetOpen = false;
    if (mounted && context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = ref.watch(callControllerProvider);
    final session = state.session;
    final isVideoCall = session?.callType == CallType.video;

    ref.listen<ActiveCallState>(callControllerProvider, (prev, next) {
      if (next.remoteUid != null && prev?.remoteUid == null) {
        _ensureTimerRunning();
      }
      if (next.awaitingPostCallRating && prev?.awaitingPostCallRating != true) {
        _durationTimer?.cancel();
        _presentRatingAndExit(next.session?.callType == CallType.video);
        return;
      }
      if (next.session?.isTerminal == true &&
          prev?.session?.isTerminal != true &&
          !next.awaitingPostCallRating) {
        if (context.mounted && context.canPop()) {
          context.pop();
        }
      }
    });

    final showRemoteVideo = isVideoCall &&
        session != null &&
        state.engine != null &&
        state.remoteUid != null &&
        state.isRemoteVideoEnabled;

    final discardReason = state.lastDiscardReason ?? session?.discardReason;
    final statusLabel = state.errorMessage != null
        ? 'Connection issue'
        : discardReason != null
            ? _discardLabel(discardReason)
            : state.remoteUid != null
                ? _formatDuration(_elapsedSeconds)
                : (session?.status == CallStatus.accepted
                    ? 'Connecting...'
                    : (session?.receivedAt != null
                        ? 'Ringing...'
                        : 'Calling...'));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await ref.read(callControllerProvider.notifier).endCall();
        final latest = ref.read(callControllerProvider);
        if (!latest.awaitingPostCallRating && context.mounted && context.canPop()) {
          context.pop();
        }
      },
      child: Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (showRemoteVideo)
            AgoraVideoView(
              controller: _getOrCreateRemoteController(
                state.engine!,
                state.remoteUid!,
                session.channelId,
              ),
            )
          else
            _AudioCallBackdrop(
              peerName: state.peer?.displayName ?? 'Explorer',
              avatarUrl: state.peer?.avatarUrl,
              statusLabel: statusLabel,
            ),
          if (isVideoCall &&
              state.engine != null &&
              state.isLocalVideoEnabled)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              right: 16,
              width: 112,
              height: 156,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AgoraVideoView(
                  controller: _getOrCreateLocalController(state.engine!),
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
                      IconButton(
                        icon: Icon(LucideIcons.chevronDown, color: colors.textPrimary),
                        onPressed: () {
                          if (context.canPop()) context.pop();
                        },
                      ),
                      const Spacer(),
                      if (state.emojiFingerprint.isNotEmpty)
                        CallE2eBadge(
                          emojis: state.emojiFingerprint,
                          isVerified: state.isE2eVerified,
                          peerName: state.peer?.displayName ?? 'Explorer',
                        )
                      else if (showRemoteVideo)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      const Spacer(),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                const Spacer(),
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
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                        icon: state.isMuted ? LucideIcons.micOff : LucideIcons.mic,
                        label: state.isMuted ? 'Unmute' : 'Mute',
                        active: state.isMuted,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          ref.read(callControllerProvider.notifier).toggleMute();
                        },
                      ),
                      _CallControlButton(
                        icon: state.isSpeakerOn
                            ? LucideIcons.volume2
                            : LucideIcons.volume1,
                        label: 'Speaker',
                        active: state.isSpeakerOn,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          ref.read(callControllerProvider.notifier).toggleSpeaker();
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
                      _CallControlButton(
                        icon: LucideIcons.phoneOff,
                        label: 'End',
                        backgroundColor: colors.crimson,
                        foregroundColor: Colors.white,
                        onTap: () async {
                          HapticFeedback.mediumImpact();
                          await ref.read(callControllerProvider.notifier).endCall();
                          final latest = ref.read(callControllerProvider);
                          if (!latest.awaitingPostCallRating &&
                              context.mounted &&
                              context.canPop()) {
                            context.pop();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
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
