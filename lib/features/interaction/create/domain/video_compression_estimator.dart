/// Pure-Dart WhatsApp-style video output size & duration estimator.
/// Computes predicted file size immediately from clip duration and quality tier
/// (SD vs HD) without waiting for hardware transcoding.
class VideoCompressionEstimator {
  const VideoCompressionEstimator._();

  /// Standard Quality (default): ~1.2 Mbps video + 96 kbps audio.
  static const int sdTotalBitrateBps = 1296000;

  /// HD Quality: ~3.2 Mbps video + 128 kbps audio.
  static const int hdTotalBitrateBps = 3328000;

  /// Estimates output file size in bytes using:
  /// `(targetBitrateBps * durationSeconds) / 8`, capped at [sourceBytes]
  /// when provided so already-compressed clips never over-estimate.
  static int estimateBytes({
    required Duration duration,
    required bool isHd,
    int? sourceBytes,
  }) {
    final seconds = duration.inMilliseconds / 1000.0;
    if (seconds <= 0) return sourceBytes ?? 0;

    final bitrate = isHd ? hdTotalBitrateBps : sdTotalBitrateBps;
    final predicted = ((bitrate * seconds) / 8.0).round();

    if (sourceBytes != null && sourceBytes > 0 && predicted > sourceBytes) {
      return sourceBytes;
    }
    return predicted;
  }

  /// Formats bytes as compact human-readable text (`2.4 MB`, `640 KB`).
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  /// Formats duration as `m:ss` (`0:18`, `1:05`).
  static String formatDuration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 35999);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Builds the WhatsApp-style badge label, e.g. `0:18 • 2.4 MB`.
  static String buildBadgeLabel({
    required Duration duration,
    required bool isHd,
    int? sourceBytes,
    int? actualCompressedBytes,
  }) {
    final bytes = actualCompressedBytes != null && actualCompressedBytes > 0
        ? actualCompressedBytes
        : estimateBytes(
            duration: duration,
            isHd: isHd,
            sourceBytes: sourceBytes,
          );
    return '${formatDuration(duration)} • ${formatBytes(bytes)}';
  }
}
