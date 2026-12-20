/// Normalizes voice note amplitude samples into a fixed-length bar array
/// for crisp WhatsApp-style waveform rendering.
abstract final class WaveformNormalizer {
  static const int barCount = 40;

  static const List<double> defaultBars40 = [
    0.22, 0.35, 0.58, 0.42, 0.74, 0.62, 0.28, 0.88,
    0.55, 0.40, 0.78, 0.65, 0.32, 0.82, 0.50, 0.68,
    0.92, 0.48, 0.36, 0.75, 0.58, 0.42, 0.86, 0.60,
    0.34, 0.70, 0.52, 0.44, 0.64, 0.38, 0.28, 0.56,
    0.72, 0.46, 0.62, 0.40, 0.30, 0.48, 0.26, 0.20,
  ];

  /// Resamples [raw] to exactly [barCount] bars clamped to `[0.15, 1.0]`.
  static List<double> normalize40(List<double>? raw) {
    if (raw == null || raw.isEmpty) return defaultBars40;
    if (raw.length == barCount) {
      return raw.map((v) => v.clamp(0.15, 1.0)).toList(growable: false);
    }

    final result = List<double>.filled(barCount, 0.15);
    final lastIndex = raw.length - 1;
    for (var i = 0; i < barCount; i++) {
      final pos = (i / (barCount - 1)) * lastIndex;
      final low = pos.floor();
      final high = pos.ceil();
      final t = pos - low;
      final interpolated = raw[low] * (1.0 - t) + raw[high] * t;
      result[i] = interpolated.clamp(0.15, 1.0);
    }
    return result;
  }
}
