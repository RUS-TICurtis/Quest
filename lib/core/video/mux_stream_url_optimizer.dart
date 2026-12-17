/// Optimizes Mux HLS stream URLs for mobile bandwidth and derives instant
/// thumbnail URLs for Mux and Cloudinary video assets.
abstract final class MuxStreamUrlOptimizer {
  static final RegExp _muxStreamPattern = RegExp(
    r'stream\.mux\.com/([a-zA-Z0-9_-]+)\.m3u8',
  );

  /// Returns true if [url] is an adaptive HLS/DASH playlist (should be streamed,
  /// not downloaded as a single file).
  static bool isAdaptiveStreamUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') || lower.contains('.mpd');
  }

  /// Appends resolution cap (`max_resolution=720p` on cellular, `1080p` on Wi-Fi)
  /// and `redundant_streams=true` to Mux HLS playback URLs.
  /// Non-Mux URLs are returned unchanged.
  static String optimizeStreamUrl(
    String rawUrl, {
    required bool isCellular,
  }) {
    if (rawUrl.isEmpty) return rawUrl;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.host != 'stream.mux.com') return rawUrl;
    if (!uri.path.endsWith('.m3u8')) return rawUrl;

    final params = Map<String, String>.from(uri.queryParameters);
    params.putIfAbsent('max_resolution', () => isCellular ? '720p' : '1080p');
    params.putIfAbsent('redundant_streams', () => 'true');
    return uri.replace(queryParameters: params).toString();
  }

  /// Derives a fast WebP/JPEG placeholder thumbnail URL for Mux or Cloudinary
  /// videos when an explicit thumbnail URL is missing.
  static String? deriveThumbnailUrl({
    String? explicitThumbnail,
    String? muxPlaybackId,
    String? videoUrl,
    int width = 540,
  }) {
    if (explicitThumbnail != null && explicitThumbnail.trim().isNotEmpty) {
      return explicitThumbnail.trim();
    }
    if (muxPlaybackId != null && muxPlaybackId.trim().isNotEmpty) {
      return 'https://image.mux.com/${muxPlaybackId.trim()}/thumbnail.webp?time=0&width=$width';
    }
    if (videoUrl != null && videoUrl.isNotEmpty) {
      final muxMatch = _muxStreamPattern.firstMatch(videoUrl);
      if (muxMatch != null) {
        return 'https://image.mux.com/${muxMatch.group(1)}/thumbnail.webp?time=0&width=$width';
      }
      if (videoUrl.contains('/video/upload/')) {
        return videoUrl
            .replaceFirst(
              '/video/upload/',
              '/video/upload/so_0,w_$width,c_fill/',
            )
            .replaceFirst(
              RegExp(r'\.(mp4|mov|avi|webm)$', caseSensitive: false),
              '.jpg',
            );
      }
    }
    return null;
  }
}
