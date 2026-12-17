import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native Android bridge for Scoped-Storage-compliant external media directories
/// (`Android/media/com.quest.quest/`) and MediaScanner indexing.
class PlatformStorageChannel {
  static const MethodChannel _channel = MethodChannel('com.quest.quest/storage');

  /// Returns Android's `/storage/emulated/0/Android/media/com.quest.quest` path
  /// via `Context.getExternalMediaDirs()`, or `null` on non-Android/Web platforms.
  Future<String?> getAndroidExternalMediaDir() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final result = await _channel.invokeMethod<String>('getExternalMediaDir');
      if (result == null || result.trim().isEmpty) return null;
      return result;
    } catch (e) {
      debugPrint('[PlatformStorageChannel] getExternalMediaDir failed: $e');
      return null;
    }
  }

  /// Notifies Android's MediaStore about a newly saved Gallery-visible media file.
  Future<void> scanAndroidMediaFile(String filePath) async {
    if (kIsWeb || !Platform.isAndroid || filePath.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('scanMediaFile', {'path': filePath});
    } catch (e) {
      debugPrint('[PlatformStorageChannel] scanMediaFile failed: $e');
    }
  }
}
