import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Destination alias chosen by the user in the Android Share Sheet.
enum ShareDestination { chat, story, post }

/// A single local cached file copied from an inbound Android `content://` URI.
class SharedMediaFile {
  final String path;
  final String name;
  final String mimeType;
  final int sizeBytes;

  const SharedMediaFile({
    required this.path,
    required this.name,
    required this.mimeType,
    this.sizeBytes = 0,
  });

  bool get isImage => mimeType.startsWith('image/');
  bool get isVideo => mimeType.startsWith('video/');
  bool get isAudio => mimeType.startsWith('audio/');

  factory SharedMediaFile.fromMap(Map<Object?, Object?> map) {
    final rawSize = map['sizeBytes'];
    return SharedMediaFile(
      path: (map['path'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'file',
      mimeType: (map['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: rawSize is num ? rawSize.toInt() : 0,
    );
  }
}

/// Typed representation of an inbound Android share payload.
class InboundSharePayload {
  final ShareDestination target;
  final String? directChatId;
  final String? text;
  final String? subject;
  final List<SharedMediaFile> files;
  final int skippedCount;
  final int skippedOversizeCount;

  const InboundSharePayload({
    required this.target,
    this.directChatId,
    this.text,
    this.subject,
    this.files = const [],
    this.skippedCount = 0,
    this.skippedOversizeCount = 0,
  });

  bool get hasText => text != null && text!.trim().isNotEmpty;
  bool get hasFiles => files.isNotEmpty;
  bool get isEmpty => !hasText && !hasFiles;
  bool get hasSkippedFiles => skippedCount > 0 || skippedOversizeCount > 0;

  factory InboundSharePayload.fromMap(Map<Object?, Object?> map) {
    final targetStr = (map['target'] as String?) ?? 'chat';
    final target = switch (targetStr) {
      'story' => ShareDestination.story,
      'post' => ShareDestination.post,
      _ => ShareDestination.chat,
    };

    final rawFiles = (map['files'] as List<Object?>?) ?? const [];
    final parsedFiles = rawFiles
        .whereType<Map<Object?, Object?>>()
        .map(SharedMediaFile.fromMap)
        .where((f) => f.path.isNotEmpty)
        .toList(growable: false);

    final rawSkipped = map['skippedCount'];
    final rawOversize = map['skippedOversizeCount'];

    return InboundSharePayload(
      target: target,
      directChatId: _nonEmpty(map['shortcutId'] as String?),
      text: _nonEmpty(map['text'] as String?),
      subject: _nonEmpty(map['subject'] as String?),
      files: parsedFiles,
      skippedCount: rawSkipped is num ? rawSkipped.toInt() : 0,
      skippedOversizeCount: rawOversize is num ? rawOversize.toInt() : 0,
    );
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Platform bridge for bi-directional Android Share Sheet integration.
///
/// No-ops gracefully on non-Android platforms (iOS, web, desktop).
class AppShareBridge {
  AppShareBridge._();

  static const MethodChannel _methods =
      MethodChannel('com.quest.quest/share_methods');
  static const EventChannel _events =
      EventChannel('com.quest.quest/share_inbound_stream');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;
  static bool get isOutboundSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Fetches any cold-start share payload buffered by Android before Flutter
  /// mounted. Returns `null` if the app was launched normally.
  static Future<InboundSharePayload?> getInitialShare() async {
    if (!isSupported) return null;
    try {
      final raw = await _methods
          .invokeMapMethod<Object?, Object?>('getInitialShare');
      if (raw == null) return null;
      final payload = InboundSharePayload.fromMap(raw);
      return payload.isEmpty && !payload.hasSkippedFiles ? null : payload;
    } catch (e) {
      debugPrint('[AppShareBridge] getInitialShare failed: $e');
      return null;
    }
  }

  /// Broadcast stream of warm/background inbound shares.
  static Stream<InboundSharePayload> get inboundStream {
    if (!isSupported) return const Stream<InboundSharePayload>.empty();
    return _events
        .receiveBroadcastStream()
        .where((e) => e is Map<Object?, Object?>)
        .map((e) => InboundSharePayload.fromMap(e as Map<Object?, Object?>))
        .where((p) => !p.isEmpty || p.hasSkippedFiles);
  }

  /// Purges temporary inbound cached files in `cacheDir/shared_inbound/`.
  static Future<void> clearInboundCache() async {
    if (!isSupported) return;
    try {
      await _methods.invokeMethod<bool>('clearInboundCache');
    } catch (e) {
      debugPrint('[AppShareBridge] clearInboundCache failed: $e');
    }
  }

  /// Opens the native Android Share Sheet with optional `FileProvider` media
  /// attachments and rich `ClipData` preview.
  static Future<bool> shareOutbound({
    String? text,
    String? title,
    List<String> filePaths = const [],
    String mimeType = 'text/plain',
  }) async {
    if (!isOutboundSupported) return false;
    try {
      final result = await _methods.invokeMethod<bool>('shareOutbound', {
        'text': text,
        'title': title,
        'filePaths': filePaths,
        'mimeType': mimeType,
      });
      return result ?? false;
    } catch (e) {
      debugPrint('[AppShareBridge] shareOutbound failed: $e');
      return false;
    }
  }

  /// Pushes a frequent chat contact into Android Direct Share targets.
  static Future<void> pushDirectShareContact({
    required String chatId,
    required String displayName,
    String? localAvatarPath,
  }) async {
    if (!isSupported) return;
    try {
      await _methods.invokeMethod<bool>('pushDirectShareContact', {
        'id': chatId,
        'name': displayName,
        'avatarPath': localAvatarPath,
      });
    } catch (e) {
      debugPrint('[AppShareBridge] pushDirectShareContact failed: $e');
    }
  }

  /// Removes all dynamic Direct Share shortcuts (e.g., on logout).
  static Future<void> clearDirectShareContacts() async {
    if (!isSupported) return;
    try {
      await _methods.invokeMethod<bool>('clearDirectShareContacts');
    } catch (e) {
      debugPrint('[AppShareBridge] clearDirectShareContacts failed: $e');
    }
  }
}
