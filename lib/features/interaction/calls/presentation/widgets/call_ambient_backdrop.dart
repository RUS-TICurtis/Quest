import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/data/active_call_state.dart';

/// Atmospheric Ambient Glow backdrop blending a softly blurred peer avatar with
/// phase- and voice-reactive radial color blooms beneath warm Satin Glass chrome.
class CallAmbientBackdrop extends StatelessWidget {
  final String? avatarUrl;
  final CallPhase phase;
  final bool isPeerSpeaking;
  final Widget child;

  const CallAmbientBackdrop({
    super.key,
    required this.avatarUrl,
    required this.phase,
    required this.isPeerSpeaking,
    required this.child,
  });

  Color _primaryBloomColor() {
    if (isPeerSpeaking) return AppColors.emerald;
    return switch (phase) {
      CallPhase.incomingRinging || CallPhase.outgoingRinging =>
        AppColors.questBlue,
      CallPhase.incomingSilenced || CallPhase.reconnecting => AppColors.amber,
      CallPhase.connected => AppColors.emerald,
      CallPhase.connecting => AppColors.auroraPurple,
      CallPhase.ended || CallPhase.idle => AppColors.midnightSlate,
    };
  }

  Color _secondaryBloomColor() {
    return switch (phase) {
      CallPhase.incomingRinging || CallPhase.outgoingRinging =>
        AppColors.auroraPurple,
      CallPhase.reconnecting => AppColors.coral,
      CallPhase.connected => AppColors.skyBlue,
      _ => AppColors.questBlue,
    };
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 520);
    final primary = _primaryBloomColor();
    final secondary = _secondaryBloomColor();
    final hasAvatar = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF070B16)),
        if (hasAvatar)
          Opacity(
            opacity: 0.28,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 34, sigmaY: 34),
              child: Image.network(
                avatarUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.35),
              radius: isPeerSpeaking ? 0.92 : 0.78,
              colors: [
                primary.withValues(alpha: isPeerSpeaking ? 0.34 : 0.22),
                Colors.transparent,
              ],
            ),
          ),
        ),
        AnimatedContainer(
          duration: animDuration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.55, 0.55),
              radius: 0.85,
              colors: [
                secondary.withValues(alpha: 0.18),
                Colors.transparent,
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.26),
                Colors.black.withValues(alpha: 0.12),
                Colors.black.withValues(alpha: 0.56),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}
