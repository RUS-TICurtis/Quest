import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/features/interaction/messaging/data/chat_repository.dart';
import 'package:quest/features/interaction/messaging/data/models/scheduled_message.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('ScheduledMessage model', () {
    test('serializes and deserializes scheduled_at in UTC/local cleanly', () {
      final target = DateTime.utc(2026, 12, 13, 18, 30);
      final msg = ScheduledMessage(
        id: 's-1',
        roomId: 'room-1',
        text: 'Check in tomorrow!',
        scheduledAt: target,
        status: 'pending',
      );
      final json = msg.toJson();
      expect(json['room_id'], 'room-1');
      expect(json['status'], 'pending');

      final parsed = ScheduledMessage.fromJson(json);
      expect(parsed.id, 's-1');
      expect(parsed.text, 'Check in tomorrow!');
      expect(parsed.scheduledAt.toUtc(), target);
    });
  });

  group('SupabaseChatRepository scheduled messages fallback', () {
    late SupabaseChatRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      repo = SupabaseChatRepository(
        SupabaseClient(
          'http://127.0.0.1:54321',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
        NetworkInfo(Connectivity()),
        LocalDatabaseService(),
        LocalStorageService(prefs),
        currentUserIdOverride: () => 'me',
      );
    });

    tearDown(() => repo.dispose());

    test('schedules, lists in chronological order, and cancels messages', () async {
      final later = DateTime.now().add(const Duration(hours: 3));
      final sooner = DateTime.now().add(const Duration(hours: 1));

      final m1 = await repo.scheduleMessage(
        threadId: 'room-1',
        text: 'Later message',
        scheduledAt: later,
      );
      final m2 = await repo.scheduleMessage(
        threadId: 'room-1',
        text: 'Sooner message',
        scheduledAt: sooner,
      );

      final list = await repo.getScheduledMessages('room-1');
      expect(list.length, 2);
      expect(list.first.id, m2.id);
      expect(list.last.id, m1.id);

      await repo.cancelScheduledMessage(m2.id);
      final afterCancel = await repo.getScheduledMessages('room-1');
      expect(afterCancel.length, 1);
      expect(afterCancel.first.id, m1.id);
    });
  });
}
