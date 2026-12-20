import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/messaging/domain/waveform_normalizer.dart';

void main() {
  group('WaveformNormalizer', () {
    test('returns 40 default bars when input is null or empty', () {
      expect(WaveformNormalizer.normalize40(null).length, 40);
      expect(WaveformNormalizer.normalize40(const []).length, 40);
    });

    test('resamples shorter input to exactly 40 clamped bars', () {
      final bars = WaveformNormalizer.normalize40(const [0.0, 0.5, 1.5]);
      expect(bars.length, 40);
      expect(bars.first, 0.15);
      expect(bars.last, 1.0);
      for (final b in bars) {
        expect(b, inInclusiveRange(0.15, 1.0));
      }
    });

    test('resamples longer input to exactly 40 bars', () {
      final input = List<double>.generate(120, (i) => i / 119.0);
      final bars = WaveformNormalizer.normalize40(input);
      expect(bars.length, 40);
      expect(bars.first, 0.15);
      expect(bars.last, 1.0);
    });
  });
}
