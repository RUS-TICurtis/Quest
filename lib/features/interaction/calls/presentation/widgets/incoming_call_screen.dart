import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_ambient_backdrop.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_avatar_pulse.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_quick_reply_sheet.dart';

/// Full-screen Atmospheric Ambient Glow incoming call screen used when
/// woken from lockscreen, launched via notification body, or expanded from
/// the in-app heads-up banner.
class IncomingCallScreen extends StatelessWidget {
  final String callerName;
  final String? callerAvatarUrl;
  final bool isVideo;
  final bool isSilenced;
  final VoidCallback onAnswer;
  final VoidCallback onDecline;
  final VoidCallback onSilence;
  final ValueChanged<String>? onQuickReply;
  final VoidCallback? onMinimizeToBanner;

  const IncomingCallScreen({
    super.key,
    required this.callerName,
    this.callerAvatarUrl,
    required this.isVideo,
    required this.isSilenced,
    required this.onAnswer,
    required this.onDecline,
    required this.onSilence,
    this.onQuickReply,
    this.onMinimizeToBanner,
  });

  static const IconData _phoneIcon = LucideIcons.phone;
  static const IconData _videoIcon = LucideIcons.video;
  static const IconData _declineIcon = LucideIcons.phoneOff;
  static const IconData _bellOffIcon = LucideIcons.bellOff;
  static const IconData _bellRingIcon = LucideIcons.bellRing;
  static const IconData _messageIcon = LucideIcons.messageSquareText;
  static const IconData _chevronDownIcon = LucideIcons.chevronDown;

  void _openQuickReply(BuildContext context) {
    final cb = onQuickReply;
    if (cb == null) return;
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CallQuickReplySheet(onSendQuickReply: cb),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: CallAmbientBackdrop(
        avatarUrl: callerAvatarUrl,
        phase: isSilenced
            ? CallPhase.incomingSilenced
            : CallPhase.incomingRinging,
        isPeerSpeaking: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              children: [
                Row(
                  children: [
                    if (onMinimizeToBanner != null)
                      IconButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          onMinimizeToBanner!();
                        },
                        icon: const Icon(
                          _chevronDownIcon,
                          color: Colors.white,
                          size: 24,
                        ),
                        tooltip: 'Minimize',
                      )
                    else
                      const SizedBox(width: 48),
                    const Spacer(),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isVideo ? _videoIcon : _phoneIcon,
                                size: 14,
                                color: AppColors.emerald,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isVideo
                                    ? 'Incoming video call'
                                    : 'Incoming voice call',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(width: 48),
                  ],
                ),
                const Spacer(flex: 2),
                CallAvatarPulse(
                  displayName: callerName,
                  avatarUrl: callerAvatarUrl,
                  isPulsing: !isSilenced,
                  haloColor:
                      isSilenced ? AppColors.amber : AppColors.questBlue,
                  radius: 62,
                ),
                const SizedBox(height: 22),
                Text(
                  callerName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isSilenced
                      ? 'Ringer silenced'
                      : 'End-to-end encrypted · Press volume to silence',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(flex: 3),
                // Secondary actions row: Silence & Quick-Reply
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _SecondaryChipButton(
                      icon: isSilenced ? _bellOffIcon : _bellRingIcon,
                      label: isSilenced ? 'Silenced' : 'Silence',
                      active: isSilenced,
                      onTap: onSilence,
                    ),
                    if (onQuickReply != null) ...[
                      const SizedBox(width: 14),
                      _SecondaryChipButton(
                        icon: _messageIcon,
                        label: 'Message',
                        active: false,
                        onTap: () => _openQuickReply(context),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 30),
                // Primary Decline & Answer buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _LargeCallAction(
                      icon: _declineIcon,
                      label: 'Decline',
                      color: AppColors.crimson,
                      onTap: onDecline,
                    ),
                    _LargeCallAction(
                      icon: isVideo ? _videoIcon : _phoneIcon,
                      label: 'Answer',
                      color: AppColors.emerald,
                      onTap: onAnswer,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SecondaryChipButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? AppColors.amber.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: active
                ? AppColors.amber.withValues(alpha: 0.48)
                : Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? AppColors.amber : Colors.white,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: active ? AppColors.amber : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LargeCallAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _LargeCallAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.mediumImpact();
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.36),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
