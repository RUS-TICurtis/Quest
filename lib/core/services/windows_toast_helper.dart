import 'dart:io';

import 'package:flutter/foundation.dart';

DateTime? _lastWindowsToastAt;
const Duration _windowsToastMinGap = Duration(milliseconds: 1200);

/// Displays a native Windows 10/11 Action Center / Notification Area toast
/// using PowerShell's built-in WinRT `ToastNotificationManager`.
///
/// Coalesces rapid bursts (1.2s minimum gap) to avoid spawning multiple
/// PowerShell processes on low-RAM machines, and XML-escapes all fields.
Future<void> showWindowsToast({
  required String title,
  required String body,
}) async {
  if (kIsWeb || !Platform.isWindows) return;

  final now = DateTime.now();
  if (_lastWindowsToastAt != null &&
      now.difference(_lastWindowsToastAt!) < _windowsToastMinGap) {
    return;
  }
  _lastWindowsToastAt = now;

  const script = r'''
$ErrorActionPreference = 'Stop'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$t = [System.Security.SecurityElement]::Escape($env:QUEST_TOAST_TITLE)
$b = [System.Security.SecurityElement]::Escape($env:QUEST_TOAST_BODY)
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml("<toast><visual><binding template='ToastText02'><text id='1'>$t</text><text id='2'>$b</text></binding></visual></toast>")
$toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
$appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
''';

  try {
    await Process.run(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', script],
      environment: {
        'QUEST_TOAST_TITLE': title,
        'QUEST_TOAST_BODY': body,
      },
    );
  } catch (e) {
    debugPrint('[WindowsToastHelper] Toast failed: $e');
  }
}
