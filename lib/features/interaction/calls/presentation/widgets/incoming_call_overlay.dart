import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/router/app_router.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_shortcuts.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_screen.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Contextual dual-mode incoming call overlay mounted above all routes:
/// - Rich Warm Satin Glass floating heads-up banner (with caller avatar, Silence,
///   Decline, Answer, and tap-to-expand) while actively browsing/chatting in-app.
/// - Expandable full-screen Atmospheric Ambient Glow [IncomingCallScreen] with
///   Quick-Reply messages.
/// - Synchronizes native Android ringtone, TelecomManager reporting, callee 45s
///   timeout, pending cold-start notification actions, and focus-safe shortcuts.
class IncomingCallOverlay extends ConsumerStatefulWidget {
  const IncomingCallOverlay({super.key});

  @override
  ConsumerState<IncomingCallOverlay> createState() =>
      _IncomingCallOverlayState();
}

class _IncomingCallOverlayState extends ConsumerState<IncomingCallOverlay> {
  static const IconData _phoneIcon = LucideIcons.phone;
  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _declineIcon = LucideIcons.phoneOff;
  static const IconData _bellOffIcon = LucideIcons.bellOff;
  static const IconData _bellRingIcon = LucideIcons.bellRing;

  Timer? _ringHapticTimer;
  Timer? _calleeTimeoutTimer;
  String? _ringingCallId;
  String? _notifiedCallId;
  CallSession? _currentRingingSession;
  bool _isSilenced = false;
  bool _expandedFullScreen = false;
  StreamSubscription<CallSideKeyAction>? _sideKeySub;
  StreamSubscription<CallNotificationAction>? _notifActionSub;
  StreamSubscription<String>? _launchRouteSub;

  @override
  void initState() {
    super.initState();
    _sideKeySub = CallHardwareService.instance.sideKeyActions.listen(_onSideKey);
    _notifActionSub =
        AppNotificationService().callActionStream.listen(_onNotificationAction);
    _launchRouteSub =
        CallHardwareService.instance.launchRoutes.listen(_openLaunchRoute);
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);

    // Drain any cold-start Decline / Accept / End actions or native call_route intents
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      for (final action in AppNotificationService().consumePendingCallActions()) {
        _onNotificationAction(action);
      }
      final nativeRoute =
          await CallHardwareService.instance.consumePendingCallRoute();
      if (mounted && nativeRoute != null) {
        _openLaunchRoute(nativeRoute);
      }
    });
  }

  void _openLaunchRoute(String route) {
    if (!mounted || !route.startsWith('/call/')) return;
    ref.read(appRouterProvider).push(route);
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    final session = _currentRingingSession;
    if (session == null || !mounted) return false;
    final action = DesktopCallShortcuts.resolveIncomingCallKey(event);
    if (action == null) return false;
    switch (action) {
      case DesktopCallShortcutAction.answerIncoming:
        unawaited(_acceptSession(session));
        return true;
      case DesktopCallShortcutAction.declineIncoming:
        _declineSession(session);
        return true;
      case DesktopCallShortcutAction.silenceIncoming:
        _silenceRing();
        return true;
      default:
        return false;
    }
  }

  void _onSideKey(CallSideKeyAction action) {
    final session = _currentRingingSession;
    if (session == null || !mounted) return;
    switch (action) {
      case CallSideKeyAction.answer:
        unawaited(_acceptSession(session));
      case CallSideKeyAction.silence:
        _silenceRing();
      case CallSideKeyAction.decline:
        _declineSession(session);
      case CallSideKeyAction.toggleMute:
      case CallSideKeyAction.end:
        break;
    }
  }

  void _onNotificationAction(CallNotificationAction action) {
    if (!mounted) return;
    switch (action.action) {
      case 'accept':
        final session = _currentRingingSession;
        if (session != null && session.id == action.callId) {
          unawaited(_acceptSession(session));
        } else if (action.callId.isNotEmpty) {
          ref
              .read(appRouterProvider)
              .push('/call/${action.callId}?action=accept');
        }
      case 'decline':
        _declineById(action.callId);
      case 'mute':
        unawaited(ref.read(callControllerProvider.notifier).toggleMute());
      case 'end':
        unawaited(ref.read(callControllerProvider.notifier).endCall());
    }
  }

  void _silenceRing() {
    _ringHapticTimer?.cancel();
    _ringHapticTimer = null;
    unawaited(CallHardwareService.instance.silenceRingtone());
    if (mounted && !_isSilenced) {
      setState(() => _isSilenced = true);
    }
  }

  void _declineSession(CallSession session) {
    HapticFeedback.mediumImpact();
    _stopAllRingingState();
    unawaited(
      ref.read(callControllerProvider.notifier).declineIncomingCall(session),
    );
  }

  void _declineById(String callId) {
    HapticFeedback.mediumImpact();
    _stopAllRingingState();
    unawaited(
      ref.read(callControllerProvider.notifier).declineIncomingCall(callId),
    );
  }

  Future<void> _acceptSession(CallSession session) async {
    HapticFeedback.mediumImpact();
    _stopAllRingingState();
    await ref.read(callControllerProvider.notifier).acceptIncomingCall(session);
    if (mounted) {
      ref.read(appRouterProvider).push('/call/${session.id}');
    }
  }

  void _stopAllRingingState() {
    _ringHapticTimer?.cancel();
    _ringHapticTimer = null;
    _calleeTimeoutTimer?.cancel();
    _calleeTimeoutTimer = null;
    unawaited(CallHardwareService.instance.silenceRingtone());
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(
      CallHardwareService.instance.setSideKeyInterceptMode(CallSideKeyMode.none),
    );
    if (mounted && (_isSilenced || _expandedFullScreen)) {
      setState(() {
        _isSilenced = false;
        _expandedFullScreen = false;
      });
    }
  }

  void _syncRingAndNotification({
    required CallSession? session,
    required String callerName,
    String? callerAvatarUrl,
  }) {
    _currentRingingSession = session;
    final callId = session?.id;
    if (callId == _ringingCallId) {
      if (callId != null &&
          _notifiedCallId != '$callId:$callerName' &&
          callerName != 'Explorer') {
        _notifiedCallId = '$callId:$callerName';
        unawaited(
          AppNotificationService().showIncomingCallNotification(
            callId: callId,
            callerName: callerName,
            isVideo: session!.callType == CallType.video,
          ),
        );
      }
      return;
    }

    _ringHapticTimer?.cancel();
    _ringHapticTimer = null;
    _calleeTimeoutTimer?.cancel();
    _calleeTimeoutTimer = null;
    _ringingCallId = callId;
    _isSilenced = false;
    _expandedFullScreen = false;

    if (callId != null && session != null) {
      HapticFeedback.heavyImpact();
      unawaited(
        CallHardwareService.instance.reportIncomingCall(
          callId: callId,
          callerName: callerName,
          isVideo: session.callType == CallType.video,
          callerAvatarUrl: callerAvatarUrl,
        ),
      );
      unawaited(CallHardwareService.instance.startRingtone());
      unawaited(
        CallHardwareService.instance
            .setSideKeyInterceptMode(CallSideKeyMode.ringing),
      );
      _ringHapticTimer =
          Timer.periodic(const Duration(milliseconds: 1600), (_) {
        if (mounted && !_isSilenced) HapticFeedback.mediumImpact();
      });

      // Callee-side ring timeout prevents indefinite ringing if caller crashes offline
      final timeout = ref.read(callRingTimeoutProvider);
      _calleeTimeoutTimer = Timer(timeout, () {
        if (!mounted || _currentRingingSession?.id != callId) return;
        _stopAllRingingState();
        unawaited(
          ref.read(callControllerProvider.notifier).declineIncomingCall(
                session,
                reason: CallDiscardReason.missed,
              ),
        );
      });

      _notifiedCallId = '$callId:$callerName';
      unawaited(
        AppNotificationService().showIncomingCallNotification(
          callId: callId,
          callerName: callerName,
          isVideo: session.callType == CallType.video,
        ),
      );
    } else {
      _notifiedCallId = null;
      _stopAllRingingState();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    _sideKeySub?.cancel();
    _notifActionSub?.cancel();
    _launchRouteSub?.cancel();
    _ringHapticTimer?.cancel();
    _calleeTimeoutTimer?.cancel();
    unawaited(CallHardwareService.instance.silenceRingtone());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final incomingAsync = ref.watch(incomingCallProvider);
    final activeCall = ref.watch(callControllerProvider);

    final incoming = incomingAsync.whenOrNull(data: (session) => session);
    final isAlreadyInCallScreen =
        activeCall.session?.id == incoming?.id && activeCall.isIncomingRinging;
    final hasOtherActiveCall = activeCall.session != null &&
        activeCall.phase != CallPhase.idle &&
        activeCall.phase != CallPhase.ended &&
        !activeCall.awaitingPostCallRating &&
        activeCall.session!.id != incoming?.id;

    final visibleSession =
        (incoming == null || isAlreadyInCallScreen || hasOtherActiveCall)
            ? null
            : incoming;

    if (visibleSession == null) {
      if (_ringingCallId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncRingAndNotification(session: null, callerName: '');
        });
      }
      return const SizedBox.shrink();
    }

    final peerAsync = ref.watch(callPeerInfoProvider(visibleSession.callerId));
    final callerName =
        peerAsync.whenOrNull(data: (p) => p.displayName) ?? 'Explorer';
    final callerAvatar = peerAsync.whenOrNull(data: (p) => p.avatarUrl);
    final isVideo = visibleSession.callType == CallType.video;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(callControllerProvider.notifier)
            .acknowledgeIncomingCall(visibleSession),
      );
      _syncRingAndNotification(
        session: visibleSession,
        callerName: callerName,
        callerAvatarUrl: callerAvatar,
      );
    });

    if (_expandedFullScreen) {
      return Positioned.fill(
        child: IncomingCallScreen(
          callerName: callerName,
          callerAvatarUrl: callerAvatar,
          isVideo: isVideo,
          isSilenced: _isSilenced,
          onAnswer: () => unawaited(_acceptSession(visibleSession)),
          onDecline: () => _declineSession(visibleSession),
          onSilence: _silenceRing,
          onMinimizeToBanner: () => setState(() => _expandedFullScreen = false),
          onQuickReply: visibleSession.roomId == null
              ? null
              : (replyText) {
                  unawaited(
                    ref.read(chatProvider.notifier).sendMessage(
                          threadId: visibleSession.roomId!,
                          text: replyText,
                        ),
                  );
                  _declineSession(visibleSession);
                },
        ),
      );
    }

    final hasAvatar = callerAvatar != null && callerAvatar.trim().isNotEmpty;
    final initial = callerName.isNotEmpty ? callerName[0].toUpperCase() : 'Q';

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _expandedFullScreen = true);
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141B2D).withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.36),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: const Color(0xFF1E293B),
                                backgroundImage: hasAvatar
                                    ? NetworkImage(callerAvatar)
                                    : null,
                                child: !hasAvatar
                                    ? Text(
                                        initial,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 17,
                                        ),
                                      )
                                    : null,
                              ),
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: AppColors.emerald,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF141B2D),
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    isVideo ? _videoIcon : _phoneIcon,
                                    color: Colors.white,
                                    size: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  callerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isSilenced
                                      ? 'Silenced · Tap to expand'
                                      : (isVideo
                                          ? 'Incoming video call'
                                          : 'Incoming voice call'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _isSilenced
                                        ? AppColors.amber
                                        : Colors.white.withValues(alpha: 0.72),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _BannerCircleBtn(
                            icon: _isSilenced ? _bellOffIcon : _bellRingIcon,
                            color: Colors.white.withValues(alpha: 0.14),
                            iconColor:
                                _isSilenced ? AppColors.amber : Colors.white,
                            tooltip: 'Silence',
                            onTap: _silenceRing,
                          ),
                          const SizedBox(width: 8),
                          _BannerCircleBtn(
                            icon: _declineIcon,
                            color: AppColors.crimson,
                            iconColor: Colors.white,
                            tooltip: 'Decline',
                            onTap: () => _declineSession(visibleSession),
                          ),
                          const SizedBox(width: 8),
                          _BannerCircleBtn(
                            icon: isVideo ? _videoIcon : _phoneIcon,
                            color: AppColors.emerald,
                            iconColor: Colors.white,
                            tooltip: 'Answer',
                            onTap: () => unawaited(_acceptSession(visibleSession)),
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
    );
  }
}

class _BannerCircleBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;
  final String tooltip;
  final VoidCallback onTap;

  const _BannerCircleBtn({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 19),
          ),
        ),
      ),
    );
  }
}
