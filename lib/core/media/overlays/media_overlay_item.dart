import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum MediaOverlayType { caption, sticker }

/// 5 curated WhatsApp-style caption font families powered by `google_fonts`.
enum CaptionFontStyle {
  sans('Sans'),
  serif('Serif'),
  script('Script'),
  typewriter('Mono'),
  display('Display');

  final String label;
  const CaptionFontStyle(this.label);

  CaptionFontStyle get next {
    final values = CaptionFontStyle.values;
    return values[(index + 1) % values.length];
  }

  TextStyle applyTo(TextStyle base) {
    switch (this) {
      case CaptionFontStyle.sans:
        return GoogleFonts.inter(textStyle: base);
      case CaptionFontStyle.serif:
        return GoogleFonts.playfairDisplay(textStyle: base);
      case CaptionFontStyle.script:
        return GoogleFonts.dancingScript(
          textStyle: base.copyWith(fontSize: (base.fontSize ?? 18) + 4),
        );
      case CaptionFontStyle.typewriter:
        return GoogleFonts.robotoMono(
          textStyle: base.copyWith(
            fontSize: (base.fontSize ?? 18) - 1.5,
            letterSpacing: 0.6,
          ),
        );
      case CaptionFontStyle.display:
        return GoogleFonts.oswald(
          textStyle: base.copyWith(
            fontSize: (base.fontSize ?? 18) + 2,
            letterSpacing: 1.0,
          ),
        );
    }
  }

  static CaptionFontStyle fromDynamic(dynamic raw) {
    if (raw is String && raw.isNotEmpty) {
      for (final f in CaptionFontStyle.values) {
        if (f.name == raw) return f;
      }
    }
    return CaptionFontStyle.sans;
  }
}

/// 6 WhatsApp/Snapchat-grade caption visual styles.
enum CaptionStyleMode {
  classicBar('Classic'),
  solidPill('Solid'),
  translucentPill('Frosted'),
  outlineOnly('Outline'),
  typewriter('Typewriter'),
  neon('Neon');

  final String label;
  const CaptionStyleMode(this.label);

  CaptionStyleMode get next {
    final values = CaptionStyleMode.values;
    return values[(index + 1) % values.length];
  }

  /// Backward-compatible parser supporting both string enum names and legacy
  /// integer `styleIndex` values (`0 = solidPill`, `1 = translucentPill`,
  /// `2 = outlineOnly`).
  static CaptionStyleMode fromDynamic(dynamic raw, {int? legacyStyleIndex}) {
    if (raw is String && raw.isNotEmpty) {
      for (final mode in CaptionStyleMode.values) {
        if (mode.name == raw) return mode;
      }
    }
    final idx = raw is int ? raw : legacyStyleIndex;
    if (idx != null) {
      switch (idx) {
        case 0:
          return CaptionStyleMode.solidPill;
        case 1:
          return CaptionStyleMode.translucentPill;
        case 2:
          return CaptionStyleMode.outlineOnly;
        default:
          return CaptionStyleMode.values[idx % CaptionStyleMode.values.length];
      }
    }
    return CaptionStyleMode.solidPill;
  }
}

/// Represents a draggable, pinch-resizable, and rotatable caption or emoji
/// sticker shared across editing, persistence, Stories, and Feed playback.
@immutable
class MediaOverlayItem {
  final String id;
  final MediaOverlayType type;
  final String text;

  /// Normalized canvas coordinates in [0.0, 1.0].
  final double x;
  final double y;

  /// Pinch scale factor clamped to [0.4, 4.0].
  final double scale;

  /// Rotation in radians.
  final double rotation;

  /// Background/accent color for caption pills and neon bloom.
  final Color color;

  /// Active visual style preset.
  final CaptionStyleMode styleMode;

  /// Curated typeface family for caption overlays.
  final CaptionFontStyle fontStyle;

  /// Horizontal text alignment (`left`, `center`, `right`).
  final TextAlign textAlign;

  const MediaOverlayItem({
    required this.id,
    required this.type,
    required this.text,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.color = Colors.black87,
    this.styleMode = CaptionStyleMode.solidPill,
    this.fontStyle = CaptionFontStyle.sans,
    this.textAlign = TextAlign.center,
  });

  /// Legacy compatibility getter.
  int get styleIndex => styleMode.index;

  MediaOverlayItem copyWith({
    String? id,
    MediaOverlayType? type,
    String? text,
    double? x,
    double? y,
    double? scale,
    double? rotation,
    Color? color,
    CaptionStyleMode? styleMode,
    CaptionFontStyle? fontStyle,
    TextAlign? textAlign,
  }) {
    return MediaOverlayItem(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      color: color ?? this.color,
      styleMode: styleMode ?? this.styleMode,
      fontStyle: fontStyle ?? this.fontStyle,
      textAlign: textAlign ?? this.textAlign,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'text': text,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'color': color.toARGB32(),
        'styleMode': styleMode.name,
        'styleIndex': styleMode.index,
        'fontStyle': fontStyle.name,
        'textAlign': textAlign.name,
      };

  static TextAlign _parseTextAlign(dynamic raw) {
    if (raw is String) {
      switch (raw) {
        case 'left':
        case 'start':
          return TextAlign.left;
        case 'right':
        case 'end':
          return TextAlign.right;
        case 'center':
        default:
          return TextAlign.center;
      }
    }
    return TextAlign.center;
  }

  factory MediaOverlayItem.fromJson(Map<String, dynamic> json) {
    final styleMode = CaptionStyleMode.fromDynamic(
      json['styleMode'],
      legacyStyleIndex: (json['styleIndex'] as num?)?.toInt(),
    );
    return MediaOverlayItem(
      id: json['id']?.toString() ?? '',
      type: json['type'] == 'sticker'
          ? MediaOverlayType.sticker
          : MediaOverlayType.caption,
      text: json['text']?.toString() ?? '',
      x: ((json['x'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      y: ((json['y'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      scale: ((json['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.4, 4.0),
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      color: Color(
        (json['color'] as num?)?.toInt() ?? Colors.black87.toARGB32(),
      ),
      styleMode: styleMode,
      fontStyle: CaptionFontStyle.fromDynamic(json['fontStyle']),
      textAlign: _parseTextAlign(json['textAlign']),
    );
  }

  /// Safely decodes a JSONB array, JSON string, or `List<Map>` into items.
  static List<MediaOverlayItem> listFromJson(dynamic raw) {
    if (raw == null) return const [];
    dynamic decoded = raw;
    if (raw is String) {
      if (raw.trim().isEmpty) return const [];
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return const [];
      }
    }
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((e) => MediaOverlayItem.fromJson(Map<String, dynamic>.from(e)))
        .where((item) => item.text.trim().isNotEmpty)
        .toList();
  }

  static String listToJsonString(List<MediaOverlayItem> items) {
    if (items.isEmpty) return '[]';
    return jsonEncode(items.map((e) => e.toJson()).toList());
  }
}
