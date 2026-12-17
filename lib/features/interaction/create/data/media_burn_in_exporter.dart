import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

typedef BurnInResult = ({String? path, Uint8List? bytes});

/// Captures a clean [RepaintBoundary] (photo + overlays, excluding editor chrome)
/// into PNG bytes (for Web & mobile) and a temporary PNG file (on mobile/desktop).
abstract final class MediaBurnInExporter {
  static const double _maxDimensionPx = 1920.0;

  static Future<BurnInResult> exportRepaintBoundary(
    GlobalKey boundaryKey, {
    double pixelRatio = 3.0,
    String? previousTempPath,
  }) async {
    try {
      final renderObj = boundaryKey.currentContext?.findRenderObject();
      if (renderObj is! RenderRepaintBoundary) {
        return (path: null, bytes: null);
      }

      final size = renderObj.size;
      final longestSide = size.width > size.height ? size.width : size.height;
      final clampedRatio = longestSide > 0
          ? (pixelRatio).clamp(1.0, _maxDimensionPx / longestSide)
          : pixelRatio;

      final image = await renderObj.toImage(pixelRatio: clampedRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) return (path: null, bytes: null);

      final bytes = byteData.buffer.asUint8List();

      // Web: return in-memory bytes directly without touching dart:io
      if (kIsWeb) {
        return (path: null, bytes: bytes);
      }

      // Mobile/Desktop: clean up previous temp burn-in if user re-edited
      if (previousTempPath != null &&
          previousTempPath.contains('quest_burned_')) {
        try {
          final prev = File(previousTempPath);
          if (await prev.exists()) await prev.delete();
        } catch (_) {}
      }

      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}quest_burned_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(outPath);
      await file.writeAsBytes(bytes, flush: true);
      return (path: outPath, bytes: bytes);
    } catch (e) {
      debugPrint('[MediaBurnInExporter] export error: $e');
      return (path: null, bytes: null);
    }
  }
}
