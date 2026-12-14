import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Displays the 4-emoji E2E encryption verification fingerprint in [CallScreen].
class CallE2eBadge extends StatelessWidget {
  final List<String> emojis;
  final bool isVerified;
  final String peerName;

  const CallE2eBadge({
    super.key,
    required this.emojis,
    required this.isVerified,
    required this.peerName,
  });

  void _showVerificationDialog(BuildContext context) {
    final colors = context.colors;
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        title: Row(
          children: [
            Icon(
              LucideIcons.shieldCheck,
              color: isVerified ? colors.emerald : colors.questBlue,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'End-to-End Encrypted',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                emojis.join('  '),
                style: const TextStyle(fontSize: 28),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'If these 4 emojis match on $peerName\'s screen, your call is secured with end-to-end encryption.',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 13.5,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text('Done', style: TextStyle(color: colors.questBlue)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;

    return GestureDetector(
      onTap: () => _showVerificationDialog(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: (isVerified ? colors.emerald : colors.questBlue)
                .withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.lock,
              size: 13,
              color: isVerified ? colors.emerald : colors.questBlue,
            ),
            const SizedBox(width: 6),
            Text(
              emojis.join(' '),
              style: const TextStyle(fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
