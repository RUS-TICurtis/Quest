import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/desktop_permission_helper.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Result of a desktop permission prompt interaction.
enum DesktopPermissionPromptResult {
  allow,
  deny,
  openSettings,
  fallback,
}

/// Clean, native-feeling permission prompt dialog for desktop platforms
/// (Windows, macOS, Linux) that works identically whether Quest is installed
/// (e.g. MSIX) or running standalone/unpackaged.
class DesktopPermissionDialog extends StatelessWidget {
  final DesktopPermissionType type;
  final String? title;
  final String? message;
  final String? fallbackLabel;
  final bool showAllowAction;

  const DesktopPermissionDialog({
    super.key,
    required this.type,
    this.title,
    this.message,
    this.fallbackLabel,
    this.showAllowAction = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final defaultTitle = switch (type) {
      DesktopPermissionType.camera => 'Allow Quest to access your camera?',
      DesktopPermissionType.microphone =>
        'Allow Quest to access your microphone?',
      DesktopPermissionType.location => 'Allow Quest to access your location?',
      DesktopPermissionType.notifications =>
        'Allow Quest to send notifications?',
    };

    final defaultMessage = switch (type) {
      DesktopPermissionType.camera =>
        'Quest uses your camera to capture photos, shorts, and video calls. Your choice is saved for this device whether Quest is installed or running standalone.',
      DesktopPermissionType.microphone =>
        'Quest uses your microphone for voice notes, audio stages, and calls. Your choice is saved for this device whether Quest is installed or running standalone.',
      DesktopPermissionType.location =>
        'Quest uses your location to show nearby events and people on Radar. Your choice is saved for this device whether Quest is installed or running standalone.',
      DesktopPermissionType.notifications =>
        'Quest sends desktop notifications when new messages or mentions arrive. Your choice is saved for this device whether Quest is installed or running standalone.',
    };

    final icon = switch (type) {
      DesktopPermissionType.camera => LucideIcons.camera,
      DesktopPermissionType.microphone => LucideIcons.mic,
      DesktopPermissionType.location => LucideIcons.mapPin,
      DesktopPermissionType.notifications => LucideIcons.bell,
    };

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 6, 24, 16),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.questBlue.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: colors.questBlue, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title ?? defaultTitle,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message ?? defaultMessage,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context)
                  .pop(DesktopPermissionPromptResult.openSettings);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.settings,
                    size: 14,
                    color: colors.questBlue,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Open System Privacy Settings',
                    style: TextStyle(
                      color: colors.questBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).pop(DesktopPermissionPromptResult.deny);
          },
          child: Text(
            showAllowAction ? "Don't Allow" : 'Cancel',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
        if (fallbackLabel != null)
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(DesktopPermissionPromptResult.fallback);
            },
            child: Text(
              fallbackLabel!,
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (showAllowAction)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.questBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.of(context).pop(DesktopPermissionPromptResult.allow);
            },
            child: const Text(
              'Allow',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}
