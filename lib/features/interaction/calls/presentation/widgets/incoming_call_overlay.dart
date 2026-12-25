import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/router/app_router.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/services/call_hardware_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';

/// Global incoming call banner mounted above all routes with cached caller lookup,
/// Android high-priority call notification sync, and periodic tactile ring feedback.
class IncomingCallOverlay extends ConsumerStatefulWidget {
  const IncomingCallOverlay({super.key});

  @override
  ConsumerState<IncomingCallOverlay> createState() =>
      _IncomingCallOverlayState();
}

class _IncomingCallOverlayState extends ConsumerState<IncomingCallOverlay> {
  Timer? _ringHapticTimer;
  String? _ringingCallId;
  String? _notifiedCallId;
  CallSession? _currentRingingSession;
  StreamSubscription<CallSideKeyAction>? _sideKeySub;
  StreamSubscription<CallNotificationAction>? _notifActionSub;

  @override
  void initState() {
    super.initState();
    _sideKeySub = CallHardwareService.instance.sideKeyActions.listen(_onSideKey);
    _notifActionSub =
        AppNotificationService().callActionStream.listen(_onNotificationAction);
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final session = _currentRingingSession;
    if (session == null) return false;
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      unawaited(_acceptSession(session));
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _declineSession(session.id);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      _silenceRing();
      return true;
    }
    return false;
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
        _declineSession(session.id);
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
        }
      case 'decline':
        _declineSession(action.callId);
      case 'mute':
        unawaited(ref.read(callControllerProvider.notifier).toggleMute());
      case 'end':
        unawaited(ref.read(callControllerProvider.notifier).endCall());
    }
  }

  void _silenceRing() {
    _ringHapticTimer?.cancel();
    _ringHapticTimer = null;
  }

  void _declineSession(String callId) {
    HapticFeedback.mediumImpact();
    _silenceRing();
    unawaited(AppNotificationService().cancelCallNotification());
    unawaited(
      CallHardwareService.instance.setSideKeyInterceptMode(CallSideKeyMode.none),
    );
    ref.read(callControllerProvider.notifier).declineIncomingCall(callId);
  }

  Future<void> _acceptSession(CallSession session) async {
    HapticFeedback.mediumImpact();
    _silenceRing();
    unawaited(AppNotificationService().cancelCallNotification());
    await ref.read(callControllerProvider.notifier).acceptIncomingCall(session);
    if (mounted) {
      ref.read(appRouterProvider).push('/call/${session.id}');
    }
  }

  void _syncRingAndNotification({
    required CallSession? session,
    required String callerName,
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
    _ringingCallId = callId;

    if (callId != null && session != null) {
      HapticFeedback.heavyImpact();
      unawaited(
        CallHardwareService.instance
            .setSideKeyInterceptMode(CallSideKeyMode.ringing),
      );
      _ringHapticTimer =
          Timer.periodic(const Duration(milliseconds: 1600), (_) {
        if (mounted) HapticFeedback.mediumImpact();
      });
      _notifiedCallId = '$callId:$callerName';
      unawaited(
        AppNotificationService().showIncomingCallNotification(
          callId: callId,
          callerName: callerName,
          isVideo: session.callType == CallType.video,
        ),
      );
    } else if (_notifiedCallId != null) {
      _notifiedCallId = null;
      unawaited(AppNotificationService().cancelCallNotification());
      if (ref.read(callControllerProvider).session == null) {
        unawaited(
          CallHardwareService.instance
              .setSideKeyInterceptMode(CallSideKeyMode.none),
        );
      }
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    _sideKeySub?.cancel();
    _notifActionSub?.cancel();
    _ringHapticTimer?.cancel();
    unawaited(AppNotificationService().cancelCallNotification());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final incomingAsync = ref.watch(incomingCallProvider);
    final activeCall = ref.watch(callControllerProvider);
    final session = incomingAsync.value;

    final shouldShow = session != null && activeCall.session?.id != session.id;
    final peerAsync = session != null
        ? ref.watch(callPeerInfoProvider(session.callerId))
        : null;
    final callerName = peerAsync?.value?.displayName ?? 'Explorer';

    _syncRingAndNotification(
      session: shouldShow ? session : null,
      callerName: callerName,
    );

    if (!shouldShow) {
      return const SizedBox.shrink();
    }

    if (session.receivedAt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(callControllerProvider.notifier)
              .acknowledgeIncomingCall(session);
        }
      });
    }

    final colors = context.colors;
    final isVideo = session.callType == CallType.video;

    return SafeArea(
      bottom: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colors.questBlue.withValues(alpha: 0.35),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: colors.questBlue.withValues(alpha: 0.2),
                child: Icon(
                  isVideo ? LucideIcons.video : LucideIcons.phoneIncoming,
                  color: colors.questBlue,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      callerName,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      isVideo ? 'Incoming video call' : 'Incoming voice call',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _IncomingCallAction(
                icon: LucideIcons.phoneOff,
                iconColor: colors.crimson,
                backgroundColor: colors.crimson.withValues(alpha: 0.16),
                semanticLabel: 'Decline call',
                onTap: () => _declineSession(session.id),
              ),
              const SizedBox(width: 8),
              _IncomingCallAction(
                icon: LucideIcons.phone,
                iconColor: Colors.white,
                backgroundColor: colors.emerald,
                semanticLabel: 'Accept call',
                onTap: () => _acceptSession(session),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomingCallAction extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final String semanticLabel;
  final VoidCallback onTap;

  const _IncomingCallAction({
    required this.icon,
    required this.iconColor,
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
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
      ),
    );
  }
}
