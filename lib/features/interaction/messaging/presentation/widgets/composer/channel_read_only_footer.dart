import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Read-only footer shown in broadcast channels for non-admin subscribers.
class ChannelReadOnlyFooter extends StatelessWidget {
  final bool isMuted;
  final VoidCallback onToggleMute;

  const ChannelReadOnlyFooter({
    super.key,
    required this.isMuted,
    required this.onToggleMute,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.megaphone,
              size: 16,
              color: colors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Broadcast channel • Only admins can post',
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton.icon(
              onPressed: () {
                HapticFeedback.selectionClick();
                onToggleMute();
              },
              icon: Icon(
                isMuted ? LucideIcons.bell : LucideIcons.bellOff,
                size: 16,
                color: colors.questBlue,
              ),
              label: Text(
                isMuted ? 'Unmute' : 'Mute',
                style: TextStyle(
                  color: colors.questBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
