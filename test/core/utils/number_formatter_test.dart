import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/utils/number_formatter.dart';

void main() {
  group('NumberFormatter.compact', () {
    test('formats small and negative values', () {
      expect(NumberFormatter.compact(-5), '0');
      expect(NumberFormatter.compact(0), '0');
      expect(NumberFormatter.compact(42), '42');
      expect(NumberFormatter.compact(999), '999');
    });

    test('formats thousands with K suffix', () {
      expect(NumberFormatter.compact(1000), '1K');
      expect(NumberFormatter.compact(1250), '1.3K');
      expect(NumberFormatter.compact(12400), '12.4K');
      expect(NumberFormatter.compact(150000), '150K');
    });

    test('formats millions with M suffix', () {
      expect(NumberFormatter.compact(1000000), '1M');
      expect(NumberFormatter.compact(1250000), '1.3M');
      expect(NumberFormatter.compact(125000000), '125M');
    });
  });
}
