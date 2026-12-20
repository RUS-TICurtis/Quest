import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:noto_3d_emoji/noto_3d_emoji.dart';

/// Platform-guarded wrapper around `noto_3d_emoji`.
///
/// Only initializes on COLR-capable platforms (**Android 13+ / API 33+**, **Web**,
/// and **Linux**). iOS, macOS, Windows, and older Android versions fall back cleanly
/// to native system emojis so they never render outline-only glyphs.
abstract final class NotoEmojiService {
  static const String fontFamily = 'NotoEmoji3D';
  static bool _isLoaded = false;
  static bool _attempted = false;

  static bool get isLoaded => _isLoaded;

  static List<String>? get fontFamilyFallback =>
      _isLoaded ? const [fontFamily] : null;

  /// Checks whether the current runtime supports COLR color vector emoji fonts.
  static bool get isPlatformSupported {
    if (kIsWeb) return true;
    if (Platform.isLinux) return true;
    if (Platform.isAndroid) {
      final version = Platform.operatingSystemVersion;
      final match = RegExp(r'Android\s+(\d+)', caseSensitive: false)
          .firstMatch(version);
      if (match != null) {
        final major = int.tryParse(match.group(1) ?? '') ?? 0;
        return major >= 13;
      }
      final apiMatch =
          RegExp(r'SDK\s+(\d+)', caseSensitive: false).firstMatch(version);
      if (apiMatch != null) {
        final sdk = int.tryParse(apiMatch.group(1) ?? '') ?? 0;
        return sdk >= 33;
      }
      return false;
    }
    // iOS, macOS, and Windows lack full COLR support -> use native system emojis.
    return false;
  }

  /// Non-blocking initializer driven by `NOTO_3D_EMOJI_FONT_URL` in `.env`.
  static Future<void> initializeIfSupported() async {
    if (_attempted) return;
    _attempted = true;

    if (!isPlatformSupported) return;
    final url = dotenv.maybeGet('NOTO_3D_EMOJI_FONT_URL')?.trim();
    if (url == null || url.isEmpty) return;

    try {
      await NotoEmoji.initialize(
        url: url,
        fontFamily: fontFamily,
      );
      _isLoaded = true;
    } catch (e) {
      debugPrint('[NotoEmojiService] Failed to initialize 3D emoji font: $e');
      _isLoaded = false;
    }
  }
}
