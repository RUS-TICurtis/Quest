import 'package:flutter_test/flutter_test.dart';
import 'package:quest/features/interaction/messaging/domain/sender_color_palette.dart';

void main() {
  group('SenderColorPalette', () {
    test('returns deterministic color for identical sender IDs', () {
      final first = SenderColorPalette.colorForSender('user_kwame_123');
      final second = SenderColorPalette.colorForSender('USER_KWAME_123');
      expect(first, equals(second));
    });

    test('distributes distinct senders across the 12-color palette', () {
      final colors = {
        for (var i = 0; i < 40; i++)
          SenderColorPalette.colorForSender('member_$i'),
      };
      expect(colors.length, greaterThan(4));
      expect(SenderColorPalette.colors.length, 12);
    });
  });
}
