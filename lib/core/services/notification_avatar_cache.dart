import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Lightweight disk cache for downloading sender avatars used as Android
/// notification `largeIcon` and `MessagingStyle` `Person.icon`.
class NotificationAvatarCache {
  NotificationAvatarCache._();

  static Future<String?> resolve(String? avatarUrl) async {
    if (kIsWeb || avatarUrl == null || avatarUrl.trim().isEmpty) return null;
    final trimmed = avatarUrl.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      final local = File(trimmed);
      return await local.exists() ? local.path : null;
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final dir = Directory('${tempDir.path}/notif_avatars');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final hash = trimmed.hashCode.toUnsigned(32).toRadixString(16);
      final target = File('${dir.path}/$hash.img');
      if (await target.exists() && await target.length() > 0) {
        return target.path;
      }

      final client = HttpClient()
        ..connectionTimeout = const Duration(milliseconds: 1500);
      try {
        final req = await client
            .getUrl(Uri.parse(trimmed))
            .timeout(const Duration(milliseconds: 1500));
        final res = await req.close().timeout(const Duration(milliseconds: 1500));
        if (res.statusCode != 200) return null;
        final bytes = await consolidateHttpClientResponseBytes(res)
            .timeout(const Duration(milliseconds: 1500));
        if (bytes.isEmpty) return null;
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return null;
    }
  }
}
