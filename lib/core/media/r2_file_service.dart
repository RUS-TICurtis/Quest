import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Headers;

class R2UploadResult {
  final String objectKey;
  final String url;
  final String fileName;
  final int fileSize;

  const R2UploadResult({
    required this.objectKey,
    required this.url,
    required this.fileName,
    required this.fileSize,
  });
}

/// Room-scoped large file upload/download client backed by Cloudflare R2
/// via the `r2-presign` Supabase Edge Function.
///
/// Organizes all files (PDFs, APKs, ZIPs, docs) under:
/// `rooms/<roomId>/<YYYY>/<MM>/<uuid>_<fileName>`
/// for DMs, groups, channels, and communities alike.
class R2FileService {
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(minutes: 10),
      receiveTimeout: const Duration(minutes: 2),
    ),
  );

  static Future<R2UploadResult?> uploadRoomFile({
    required String roomId,
    required File file,
    required String fileName,
    String? contentType,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final fileSize = await file.length();
      final res = await Supabase.instance.client.functions.invoke(
        'r2-presign',
        body: {
          'action': 'put',
          'roomId': roomId,
          'fileName': fileName,
          'fileSize': fileSize,
          'contentType': contentType ?? 'application/octet-stream',
        },
      );

      final data = res.data;
      if (res.status >= 400 || data is! Map) {
        debugPrint('[R2FileService] presign failed: ${res.status}');
        return null;
      }

      final uploadUrl = data['uploadUrl'] as String?;
      final objectKey = data['objectKey'] as String?;
      final publicUrl = data['publicUrl'] as String?;
      if (uploadUrl == null || objectKey == null || publicUrl == null) {
        return null;
      }

      await _dio.put<void>(
        uploadUrl,
        data: file.openRead(),
        options: Options(
          headers: {
            Headers.contentLengthHeader: fileSize,
            Headers.contentTypeHeader:
                contentType ?? 'application/octet-stream',
          },
        ),
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) {
            onProgress((sent / total).clamp(0.0, 1.0));
          }
        },
      );

      return R2UploadResult(
        objectKey: objectKey,
        url: publicUrl,
        fileName: fileName,
        fileSize: fileSize,
      );
    } catch (e) {
      debugPrint('[R2FileService] uploadRoomFile error: $e');
      return null;
    }
  }

  static Future<String?> getDownloadUrl(String objectKey) async {
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'r2-presign',
        body: {'action': 'get', 'objectKey': objectKey},
      );
      final data = res.data;
      if (res.status < 400 && data is Map) {
        return data['downloadUrl'] as String?;
      }
    } catch (e) {
      debugPrint('[R2FileService] getDownloadUrl error: $e');
    }
    return null;
  }
}
