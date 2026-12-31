import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Host / Community Moderator action sheet for a Stage participant:
/// `Invite to Speak`, `Make Co-Host`, `Mute Mic`, `Move to Audience`, or `Remove`.
class StageModerationSheet extends StatelessWidget {
  final String displayName;
  final bool isSpeaker;
  final bool isCoHost;
  final VoidCallback? onPromote;
  final VoidCallback? onMakeCoHost;
  final VoidCallback? onMute;
  final VoidCallback? onDemote;
  final VoidCallback? onKick;

  const StageModerationSheet({
    super.key,
    required this.displayName,
    required this.isSpeaker,
    this.isCoHost = false,
    this.onPromote,
    this.onMakeCoHost,
    this.onMute,
    this.onDemote,
    this.onKick,
  });

  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _micOffIcon = LucideIcons.micOff;
  static const IconData _shieldIcon = LucideIcons.shieldCheck;
  static const IconData _arrowDownIcon = LucideIcons.arrowDownCircle;
  static const IconData _userXIcon = LucideIcons.userX;

  static Future<void> show(
    BuildContext context, {
    required String displayName,
    required bool isSpeaker,
    bool isCoHost = false,
    VoidCallback? onPromote,
    VoidCallback? onMakeCoHost,
    VoidCallback? onMute,
    VoidCallback? onDemote,
    VoidCallback? onKick,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => StageModerationSheet(
        displayName: displayName,
        isSpeaker: isSpeaker,
        isCoHost: isCoHost,
        onPromote: onPromote,
        onMakeCoHost: onMakeCoHost,
        onMute: onMute,
        onDemote: onDemote,
        onKick: onKick,
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final fg = color ?? context.colors.textPrimary;
    return ListTile(
      leading: Icon(icon, size: 20, color: fg),
      title: Text(
        label,
        style: TextStyle(color: fg, fontWeight: FontWeight.w500),
      ),
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).pop();
        onTap();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      top: false,
      child: Material(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textPrimary.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const Divider(height: 0.5, thickness: 0.5),
            if (!isSpeaker && onPromote != null)
              _tile(
                context,
                icon: _micIcon,
                label: 'Invite to Speak',
                color: AppColors.emerald,
                onTap: onPromote!,
              ),
            if (!isCoHost && onMakeCoHost != null)
              _tile(
                context,
                icon: _shieldIcon,
                label: 'Make Co-Host',
                color: AppColors.skyBlue,
                onTap: onMakeCoHost!,
              ),
            if (isSpeaker && onMute != null)
              _tile(
                context,
                icon: _micOffIcon,
                label: 'Mute Mic',
                onTap: onMute!,
              ),
            if (isSpeaker && onDemote != null)
              _tile(
                context,
                icon: _arrowDownIcon,
                label: 'Move to Audience',
                onTap: onDemote!,
              ),
            if (onKick != null)
              _tile(
                context,
                icon: _userXIcon,
                label: 'Remove from Stage',
                color: AppColors.coral,
                onTap: onKick!,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
