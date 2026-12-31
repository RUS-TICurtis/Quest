import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/storage/database/quest_database.dart';

void main() {
  late QuestDatabase db;

  setUp(() {
    db = QuestDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('QuestDatabase CallLogs DAO (schemaVersion 4)', () {
    test('upserts, filters missed calls, tracks unread missed badge, and deletes', () async {
      final now = DateTime.now().toUtc();
      await db.upsertCallLog(
        CallLogsCompanion.insert(
          callId: 'c1',
          peerId: 'u1',
          peerName: const Value('Alice'),
          callType: const Value('audio'),
          direction: const Value('incoming'),
          status: const Value('missed'),
          durationSeconds: const Value(0),
          createdAt: now.subtract(const Duration(minutes: 5)),
          isRead: const Value(false),
        ),
      );
      await db.upsertCallLog(
        CallLogsCompanion.insert(
          callId: 'c2',
          peerId: 'u2',
          peerName: const Value('Bob'),
          callType: const Value('video'),
          direction: const Value('outgoing'),
          status: const Value('completed'),
          durationSeconds: const Value(142),
          createdAt: now,
          isRead: const Value(true),
        ),
      );

      final all = await db.watchCallLogs().first;
      expect(all.length, 2);
      expect(all.first.callId, 'c2');

      final missed = await db.watchCallLogs(missedOnly: true).first;
      expect(missed.length, 1);
      expect(missed.first.callId, 'c1');

      final unreadCount = await db.watchUnreadMissedCallCount().first;
      expect(unreadCount, 1);

      await db.markMissedCallsRead();
      final afterRead = await db.watchUnreadMissedCallCount().first;
      expect(afterRead, 0);

      await db.deleteCallLog('c1');
      final remaining = await db.watchCallLogs().first;
      expect(remaining.length, 1);
    });
  });
}
