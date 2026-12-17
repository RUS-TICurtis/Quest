import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/video/mux_stream_url_optimizer.dart';

void main() {
  group('MuxStreamUrlOptimizer', () {
    test('detects adaptive HLS and DASH stream URLs', () {
      expect(
        MuxStreamUrlOptimizer.isAdaptiveStreamUrl(
          'https://stream.mux.com/abc123.m3u8',
        ),
        isTrue,
      );
      expect(
        MuxStreamUrlOptimizer.isAdaptiveStreamUrl(
          'https://cdn.example.com/live/manifest.mpd?token=1',
        ),
        isTrue,
      );
      expect(
        MuxStreamUrlOptimizer.isAdaptiveStreamUrl(
          'https://cdn.example.com/story/clip.mp4',
        ),
        isFalse,
      );
    });

    test('caps Mux HLS to 720p on cellular and 1080p on Wi-Fi', () {
      const raw = 'https://stream.mux.com/PLAYBACK_123.m3u8';

      final cellular = MuxStreamUrlOptimizer.optimizeStreamUrl(
        raw,
        isCellular: true,
      );
      final cellularUri = Uri.parse(cellular);
      expect(cellularUri.queryParameters['max_resolution'], '720p');
      expect(cellularUri.queryParameters['redundant_streams'], 'true');

      final wifi = MuxStreamUrlOptimizer.optimizeStreamUrl(
        raw,
        isCellular: false,
      );
      final wifiUri = Uri.parse(wifi);
      expect(wifiUri.queryParameters['max_resolution'], '1080p');
      expect(wifiUri.queryParameters['redundant_streams'], 'true');
    });

    test('leaves non-Mux URLs untouched', () {
      const mp4 = 'https://res.cloudinary.com/demo/video/upload/sample.mp4';
      expect(
        MuxStreamUrlOptimizer.optimizeStreamUrl(mp4, isCellular: true),
        mp4,
      );
      expect(
        MuxStreamUrlOptimizer.optimizeStreamUrl('', isCellular: false),
        '',
      );
    });

    test('derives thumbnails in priority order: explicit > Mux ID > Mux URL > Cloudinary', () {
      expect(
        MuxStreamUrlOptimizer.deriveThumbnailUrl(
          explicitThumbnail: 'https://cdn.example.com/custom.jpg',
          muxPlaybackId: 'PLAYBACK_123',
        ),
        'https://cdn.example.com/custom.jpg',
      );

      expect(
        MuxStreamUrlOptimizer.deriveThumbnailUrl(
          muxPlaybackId: 'PLAYBACK_123',
          width: 480,
        ),
        'https://image.mux.com/PLAYBACK_123/thumbnail.webp?time=0&width=480',
      );

      expect(
        MuxStreamUrlOptimizer.deriveThumbnailUrl(
          videoUrl: 'https://stream.mux.com/FROM_URL_99.m3u8',
        ),
        'https://image.mux.com/FROM_URL_99/thumbnail.webp?time=0&width=540',
      );

      expect(
        MuxStreamUrlOptimizer.deriveThumbnailUrl(
          videoUrl: 'https://res.cloudinary.com/demo/video/upload/v1/clip.mp4',
          width: 600,
        ),
        'https://res.cloudinary.com/demo/video/upload/so_0,w_600,c_fill/v1/clip.jpg',
      );

      expect(
        MuxStreamUrlOptimizer.deriveThumbnailUrl(
          videoUrl: 'https://example.com/plain.mp4',
        ),
        isNull,
      );
    });
  });
}
