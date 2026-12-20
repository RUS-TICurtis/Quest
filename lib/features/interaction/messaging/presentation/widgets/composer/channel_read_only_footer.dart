import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Read-only bottom bar shown in broadcast channels for non-admin viewers.
/// Shows a full-width **JOIN** / **APPLY TO JOIN** button for non-members,
/// and **MUTE / UNMUTE** for subscribed members.
class ChannelReadOnlyFooter extends StatelessWidget {
  final bool isMuted;
  final bool isMember;
  final bool requiresApproval;
  final VoidCallback onToggleMute;
  final VoidCallback? onJoin;

  const ChannelReadOnlyFooter({
    super.key,
    required this.isMuted,
    this.isMember = true,
    this.requiresApproval = false,
    required this.onToggleMute,
    this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (!isMember && onJoin != null) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(
              top: BorderSide(
                color: colors.border.withValues(alpha: 0.45),
                width: 0.5,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SizedBox(
            height: 42,
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.questBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                onJoin!();
              },
              child: Text(
                requiresApproval ? 'APPLY TO JOIN' : 'JOIN',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        height: 48,
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(
              color: colors.border.withValues(alpha: 0.45),
              width: 0.5,
            ),
          ),
        ),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onToggleMute();
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isMuted ? LucideIcons.bell : LucideIcons.bellOff,
                size: 16,
                color: colors.questBlue,
              ),
              const SizedBox(width: 8),
              Text(
                isMuted ? 'UNMUTE' : 'MUTE',
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
