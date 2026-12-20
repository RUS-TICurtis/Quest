import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/widgets/desktop_permission_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_permission_helper_stub.dart'
    if (dart.library.io) 'desktop_permission_helper_io.dart';

export 'desktop_permission_helper_stub.dart'
    if (dart.library.io) 'desktop_permission_helper_io.dart'
    show DesktopPermissionType;

/// Universal desktop permission prompt & persistence layer.
///
/// Works identically whether Quest is installed (e.g. MSIX / Store package)
/// or running standalone/unpackaged on Windows, macOS, or Linux.
class DesktopPermissionHelper {
  static bool get isDesktop => isDesktopPlatform;

  static String _prefKey(DesktopPermissionType type) =>
      'quest_desktop_perm_${type.name}';

  /// Returns `true` if the user has already granted [type] on desktop
  /// (or always `true` on non-desktop platforms).
  static Future<bool> hasPermission(DesktopPermissionType type) async {
    if (!isDesktop) return true;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey(type)) ?? false;
  }

  /// Persists the desktop permission decision for [type].
  static Future<void> setPermission(
    DesktopPermissionType type, {
    required bool granted,
  }) async {
    if (!isDesktop) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey(type), granted);
  }

  /// Prompts the user on desktop to allow or deny [type], persisting their
  /// choice so it applies whether or not the app was installed.
  ///
  /// Returns `true` if granted, `false` otherwise.
  static Future<bool> requestPermission(
    BuildContext context, {
    required DesktopPermissionType type,
    String? title,
    String? message,
    String? fallbackLabel,
    VoidCallback? onFallbackAction,
    bool forcePrompt = false,
  }) async {
    if (!isDesktop) return true;

    if (!forcePrompt && await hasPermission(type)) {
      return true;
    }

    if (!context.mounted) return false;
    HapticFeedback.selectionClick();

    final result = await showDialog<DesktopPermissionPromptResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DesktopPermissionDialog(
        type: type,
        title: title,
        message: message,
        fallbackLabel: fallbackLabel,
        showAllowAction: true,
      ),
    );

    switch (result) {
      case DesktopPermissionPromptResult.allow:
        await setPermission(type, granted: true);
        return true;
      case DesktopPermissionPromptResult.openSettings:
        await openDesktopPrivacySettings(type);
        return false;
      case DesktopPermissionPromptResult.fallback:
        onFallbackAction?.call();
        return false;
      case DesktopPermissionPromptResult.deny:
      case null:
        await setPermission(type, granted: false);
        return false;
    }
  }

  /// Shows the desktop permission prompt dialog (convenience wrapper).
  static Future<bool> showPermissionDialog(
    BuildContext context, {
    required DesktopPermissionType type,
    String? title,
    String? message,
    String? fallbackLabel,
    VoidCallback? onFallbackAction,
  }) {
    return requestPermission(
      context,
      type: type,
      title: title,
      message: message,
      fallbackLabel: fallbackLabel,
      onFallbackAction: onFallbackAction,
      forcePrompt: true,
    );
  }
}
