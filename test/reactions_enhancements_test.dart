import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalStorageService reaction preferences', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storage = LocalStorageService(prefs);
    });

    test('defaults quick reaction to ❤️ and persists custom default', () async {
      expect(storage.getDefaultReactionEmoji(), '❤️');
      await storage.setDefaultReactionEmoji('🔥');
      expect(storage.getDefaultReactionEmoji(), '🔥');
    });

    test('deduplicates, prepends, caps at 12, and clears recent reactions',
        () async {
      for (var i = 0; i < 15; i++) {
        await storage.addRecentReactionEmoji('E$i');
      }
      final recent = storage.getRecentReactionEmojis();
      expect(recent.length, 12);
      expect(recent.first, 'E14');

      // Re-adding an existing emoji moves it to index 0 without duplicating
      await storage.addRecentReactionEmoji('E10');
      final updated = storage.getRecentReactionEmojis();
      expect(updated.length, 12);
      expect(updated.first, 'E10');

      await storage.clearRecentReactionEmojis();
      expect(storage.getRecentReactionEmojis(), isEmpty);
    });
  });
}
