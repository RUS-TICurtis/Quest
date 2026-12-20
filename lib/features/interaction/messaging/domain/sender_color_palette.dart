import 'package:flutter/material.dart';

/// Deterministic 12-color accessible palette for group chat sender names.
/// Hashing a stable identifier (`user_id` or `senderName`) ensures the same
/// member always renders with the exact same accent color across devices.
class SenderColorPalette {
  const SenderColorPalette._();

  static const List<Color> colors = [
    Color(0xFF38BDF8), // Sky
    Color(0xFFF97316), // Orange
    Color(0xFF10B981), // Emerald
    Color(0xFFE879F9), // Fuchsia
    Color(0xFFFB7185), // Rose
    Color(0xFFFBBF24), // Amber
    Color(0xFF60A5FA), // Blue
    Color(0xFFA78BFA), // Violet
    Color(0xFF2DD4BF), // Teal
    Color(0xFFF472B6), // Pink
    Color(0xFF4ADE80), // Green
    Color(0xFFFACC15), // Yellow
  ];

  /// Computes a stable FNV-1a-inspired hash index into [colors].
  static Color colorForSender(String seed) {
    final normalized = seed.trim().toLowerCase();
    if (normalized.isEmpty) return colors.first;
    int hash = 2166136261;
    for (final unit in normalized.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return colors[hash % colors.length];
  }
}
