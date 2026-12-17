/// Formats engagement counters (likes, comments, shares, views) into compact
/// human-readable strings (e.g. `1.2K`, `3.4M`).
abstract final class NumberFormatter {
  static String compact(int value) {
    if (value < 0) return '0';
    if (value < 1000) return '$value';
    if (value < 1000000) {
      final k = value / 1000.0;
      return k >= 100
          ? '${k.toStringAsFixed(0)}K'
          : '${_trimTrailingZero(k.toStringAsFixed(1))}K';
    }
    final m = value / 1000000.0;
    return m >= 100
        ? '${m.toStringAsFixed(0)}M'
        : '${_trimTrailingZero(m.toStringAsFixed(1))}M';
  }

  static String _trimTrailingZero(String formatted) {
    return formatted.endsWith('.0')
        ? formatted.substring(0, formatted.length - 2)
        : formatted;
  }
}
