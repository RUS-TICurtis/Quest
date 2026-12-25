import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds a single decoded `ui.Image` sprite sheet in RAM + bundled `.tgs`
/// Lottie index loaded once from `assets/emojis/fluent_3d_atlas.json`.
class Fluent3DSpriteAtlas {
  static const String _sheetAssetPath = 'assets/emojis/fluent_3d_sheet.webp';
  static const String _atlasJsonPath = 'assets/emojis/fluent_3d_atlas.json';

  final ui.Image sheet;
  final int columns;
  final double cellSize;
  final Map<String, int> unicodeToIndex;
  final Set<String> bundledLottieHex;

  const Fluent3DSpriteAtlas({
    required this.sheet,
    required this.columns,
    required this.cellSize,
    required this.unicodeToIndex,
    required this.bundledLottieHex,
  });

  /// Normalizes away `U+FE0F` variation selectors before lookup.
  static String normalize(String emoji) {
    final buf = StringBuffer();
    for (final r in emoji.runes) {
      if (r != 0xFE0F) buf.writeCharCode(r);
    }
    return buf.toString();
  }

  int? indexFor(String emoji) =>
      unicodeToIndex[emoji] ?? unicodeToIndex[normalize(emoji)];

  bool contains(String emoji) => indexFor(emoji) != null;

  bool hasBundledLottie(String hexUnderscore) =>
      bundledLottieHex.contains(hexUnderscore);

  static Future<Fluent3DSpriteAtlas?> loadBundled() async {
    try {
      final results = await Future.wait([
        rootBundle.loadString(_atlasJsonPath),
        rootBundle.load(_sheetAssetPath),
      ]);
      final meta = jsonDecode(results[0] as String) as Map<String, dynamic>;
      final rawSprites = meta['sprites'] as Map<String, dynamic>? ?? const {};
      final sprites = <String, int>{
        for (final e in rawSprites.entries) e.key: (e.value as num).toInt(),
      };
      final rawLottie = meta['lottieHex'] as List<dynamic>? ?? const [];
      final lottieSet = rawLottie.map((e) => e.toString()).toSet();

      final byteData = results[1] as ByteData;
      final codec =
          await ui.instantiateImageCodec(byteData.buffer.asUint8List());
      final frame = await codec.getNextFrame();

      return Fluent3DSpriteAtlas(
        sheet: frame.image,
        columns: (meta['columns'] as num?)?.toInt() ?? 16,
        cellSize: (meta['cellSize'] as num?)?.toDouble() ?? 72.0,
        unicodeToIndex: sprites,
        bundledLottieHex: lottieSet,
      );
    } catch (e) {
      debugPrint('[Fluent3DSpriteAtlas] Load error: $e');
      return null;
    }
  }
}

/// Loads the bundled Fluent 3D WebP sprite sheet once per app session.
final fluent3dSpriteAtlasProvider =
    FutureProvider<Fluent3DSpriteAtlas?>((ref) {
  return Fluent3DSpriteAtlas.loadBundled();
});

/// Renders a single glyph from [Fluent3DSpriteAtlas] via [CustomPaint].
class Fluent3DGlyph extends StatelessWidget {
  final Fluent3DSpriteAtlas atlas;
  final int index;
  final double size;

  const Fluent3DGlyph({
    super.key,
    required this.atlas,
    required this.index,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _AtlasCellPainter(
        sheet: atlas.sheet,
        index: index,
        columns: atlas.columns,
        cellSize: atlas.cellSize,
      ),
    );
  }
}

class _AtlasCellPainter extends CustomPainter {
  final ui.Image sheet;
  final int index;
  final int columns;
  final double cellSize;

  const _AtlasCellPainter({
    required this.sheet,
    required this.index,
    required this.columns,
    required this.cellSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final col = index % columns;
    final row = index ~/ columns;
    final src = Rect.fromLTWH(
      col * cellSize,
      row * cellSize,
      cellSize,
      cellSize,
    );
    canvas.drawImageRect(
      sheet,
      src,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _AtlasCellPainter oldDelegate) =>
      oldDelegate.index != index || oldDelegate.sheet != sheet;
}
