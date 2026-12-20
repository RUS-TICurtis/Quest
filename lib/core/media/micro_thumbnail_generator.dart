import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Generates tiny (~16×16 JPEG) Base64 micro-thumbnails for instant offline
/// blurred previews stored directly inside `ChatMessageMetadata`.
abstract final class MicroThumbnailGenerator {
  static Future<String?> fromFile(String filePath) async {
    if (kIsWeb) return null;
    try {
      final file = File(filePath);
      if (!file.existsSync()) return null;
      final bytes = await FlutterImageCompress.compressWithFile(
        filePath,
        minWidth: 16,
        minHeight: 16,
        quality: 35,
        format: CompressFormat.jpeg,
      );
      if (bytes == null || bytes.isEmpty) return null;
      return base64Encode(bytes);
    } catch (e) {
      debugPrint('[MicroThumbnailGenerator] Error: $e');
      return null;
    }
  }

  static Future<String?> fromBytes(Uint8List rawBytes) async {
    try {
      final bytes = await FlutterImageCompress.compressWithList(
        rawBytes,
        minWidth: 16,
        minHeight: 16,
        quality: 35,
        format: CompressFormat.jpeg,
      );
      if (bytes.isEmpty) return null;
      return base64Encode(bytes);
    } catch (e) {
      debugPrint('[MicroThumbnailGenerator] Error: $e');
      return null;
    }
  }
}
