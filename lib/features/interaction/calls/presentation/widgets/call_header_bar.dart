import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_e2e_badge.dart';

/// Stationary Warm Satin Glass top call header preserving peer name, live
/// `tabularFigures` status/timer, connection quality dot, and E2EE emoji pill
/// simultaneously (never overwriting timer with E2EE pill).
class CallHeaderBar extends StatelessWidget {
  final String peerName;
  final String statusSubtitle;
  final ConnectionQuality quality;
  final List<String> emojiFingerprint;
  final bool isE2eVerified;
  final bool isHeldBySystemPhone;
  final VoidCallback onMinimize;

  const CallHeaderBar({
    super.key,
    required this.peerName,
    required this.statusSubtitle,
    required this.quality,
    required this.emojiFingerprint,
    required this.isE2eVerified,
    required this.isHeldBySystemPhone,
    required this.onMinimize,
  });

  static const IconData _minimizeIcon = LucideIcons.chevronDown;

  Color _qualityColor() => switch (quality) {
        ConnectionQuality.excellent || ConnectionQuality.good => AppColors.emerald,
        ConnectionQuality.poor => AppColors.amber,
        ConnectionQuality.lost => AppColors.crimson,
        ConnectionQuality.unknown => Colors.white54,
      };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        child: Row(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onMinimize();
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF141B2D).withValues(alpha: 0.72),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: const Icon(
                        _minimizeIcon,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141B2D).withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isHeldBySystemPhone
                                ? AppColors.amber
                                : _qualityColor(),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 9),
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
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isHeldBySystemPhone
                                    ? 'On hold · Phone call active'
                                    : statusSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isHeldBySystemPhone
                                      ? AppColors.amber
                                      : Colors.white.withValues(alpha: 0.74),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isE2eVerified && emojiFingerprint.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          CallE2eBadge(
                            emojis: emojiFingerprint,
                            peerName: peerName,
                            isVerified: isE2eVerified,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
