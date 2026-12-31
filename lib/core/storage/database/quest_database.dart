import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/database/quest_database_connection.dart';
import 'package:quest/core/storage/database/tables/cache_tables.dart';
import 'package:quest/core/storage/database/tables/call_tables.dart';
import 'package:quest/core/storage/database/tables/chat_tables.dart';
import 'package:quest/core/storage/database/tables/media_tables.dart';

part 'quest_database.g.dart';

final questDatabaseProvider = Provider<QuestDatabase>((ref) {
  throw UnimplementedError(
    'questDatabaseProvider must be overridden in ProviderScope',
  );
});

/// Unified local relational database for Quest (`queststore.db`).
///
/// Uses SQLite in WAL mode with FTS5 full-text search for chat messages,
/// indexed pagination, reactive `.watch()` streams, and SHA-256 media deduplication.
@DriftDatabase(
  tables: [
    ChatRooms,
    ChatMessages,
    CallLogs,
    FeedVideos,
    MemberProfiles,
    Stories,
    MediaIndex,
    MediaRefs,
  ],
)
class QuestDatabase extends _$QuestDatabase {
  QuestDatabase([QueryExecutor? executor])
      : super(executor ?? openQuestDatabaseConnection());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createFts5Schema();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await _addColumnIfMissing(m, feedVideos, feedVideos.overlayItemsJson);
            await _addColumnIfMissing(m, stories, stories.overlayItemsJson);
          }
          if (from < 3) {
            await _addColumnIfMissing(m, chatMessages, chatMessages.clientId);
            await _addColumnIfMissing(m, chatMessages, chatMessages.transferStatus);
          }
          if (from < 4) {
            await m.createTable(callLogs);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          if (!kIsWeb) {
            await customStatement('PRAGMA journal_mode = WAL;');
            await customStatement('PRAGMA synchronous = NORMAL;');
          }
        },
      );

  Future<void> _addColumnIfMissing(
    Migrator m,
    TableInfo<Table, dynamic> table,
    GeneratedColumn<Object> column,
  ) async {
    final rows =
        await customSelect('PRAGMA table_info("${table.actualTableName}")').get();
    final exists = rows.any((r) => r.read<String>('name') == column.name);
    if (!exists) {
      await m.addColumn(table, column);
    }
  }

  Future<void> _createFts5Schema() async {
    await customStatement('''
      CREATE VIRTUAL TABLE IF NOT EXISTS chat_messages_fts USING fts5(
        message_id UNINDEXED,
        room_id UNINDEXED,
        text_content,
        file_name,
        content='chat_messages',
        content_rowid='rowid'
      );
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS chat_messages_ai AFTER INSERT ON chat_messages BEGIN
        INSERT INTO chat_messages_fts(rowid, message_id, room_id, text_content, file_name)
        VALUES (new.rowid, new.message_id, new.room_id, new.text_content, COALESCE(new.file_name, ''));
      END;
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS chat_messages_ad AFTER DELETE ON chat_messages BEGIN
        INSERT INTO chat_messages_fts(chat_messages_fts, rowid, message_id, room_id, text_content, file_name)
        VALUES ('delete', old.rowid, old.message_id, old.room_id, old.text_content, COALESCE(old.file_name, ''));
      END;
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS chat_messages_au AFTER UPDATE ON chat_messages BEGIN
        INSERT INTO chat_messages_fts(chat_messages_fts, rowid, message_id, room_id, text_content, file_name)
        VALUES ('delete', old.rowid, old.message_id, old.room_id, old.text_content, COALESCE(old.file_name, ''));
        INSERT INTO chat_messages_fts(rowid, message_id, room_id, text_content, file_name)
        VALUES (new.rowid, new.message_id, new.room_id, new.text_content, COALESCE(new.file_name, ''));
      END;
    ''');
  }

  // ── Full-Text Search (FTS5) ──────────────────────────────────────────────

  /// Performs instant SQLite FTS5 keyword search across local chat messages.
  Future<List<ChatMessage>> searchMessagesFts(
    String rawQuery, {
    String? roomId,
    int limit = 50,
  }) async {
    final sanitized = _sanitizeFtsQuery(rawQuery);
    if (sanitized.isEmpty) return const [];

    final hasRoom = roomId != null && roomId.isNotEmpty;
    final sql = hasRoom
        ? '''
          SELECT m.* FROM chat_messages m
          INNER JOIN chat_messages_fts f ON f.rowid = m.rowid
          WHERE chat_messages_fts MATCH ? AND m.room_id = ?
          ORDER BY bm25(chat_messages_fts), m.created_at DESC
          LIMIT ?
        '''
        : '''
          SELECT m.* FROM chat_messages m
          INNER JOIN chat_messages_fts f ON f.rowid = m.rowid
          WHERE chat_messages_fts MATCH ?
          ORDER BY bm25(chat_messages_fts), m.created_at DESC
          LIMIT ?
        ''';

    final variables = <Variable<Object>>[
      Variable.withString(sanitized),
      if (hasRoom) Variable.withString(roomId),
      Variable.withInt(limit),
    ];

    final rows = await customSelect(
      sql,
      variables: variables,
      readsFrom: {chatMessages},
    ).get();

    return rows.map((row) => chatMessages.map(row.data)).toList();
  }

  static String _sanitizeFtsQuery(String input) {
    final tokens = input
        .trim()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'[^a-zA-Z0-9_\u00C0-\u024F]'), ''))
        .where((t) => t.isNotEmpty)
        .map((t) => '"$t"*')
        .toList();
    return tokens.join(' ');
  }

  // ── Reactive Streams ─────────────────────────────────────────────────────

  Stream<List<ChatRoom>> watchChatRooms() => select(chatRooms).watch();

  Stream<List<ChatMessage>> watchAllMessages() => select(chatMessages).watch();

  Stream<List<ChatMessage>> watchRoomMessages(
    String roomId, {
    int limit = 100,
    int offset = 0,
  }) {
    return (select(chatMessages)
          ..where((m) => m.roomId.equals(roomId))
          ..orderBy([(m) => OrderingTerm.desc(m.createdAt)])
          ..limit(limit, offset: offset))
        .watch();
  }

  // ── Call Logs DAO Helpers ────────────────────────────────────────────────

  Stream<List<CallLog>> watchCallLogs({
    bool missedOnly = false,
    int limit = 100,
  }) {
    final query = select(callLogs)
      ..orderBy([(c) => OrderingTerm.desc(c.createdAt)])
      ..limit(limit);
    if (missedOnly) {
      query.where((c) => c.status.equals('missed'));
    }
    return query.watch();
  }

  Stream<int> watchUnreadMissedCallCount() {
    final countExp = callLogs.callId.count();
    final query = selectOnly(callLogs)
      ..addColumns([countExp])
      ..where(callLogs.status.equals('missed') & callLogs.isRead.equals(false));
    return query
        .watchSingle()
        .map((row) => row.read(countExp) ?? 0);
  }

  Future<void> upsertCallLog(CallLogsCompanion entry) async {
    await into(callLogs).insertOnConflictUpdate(entry);
  }

  Future<void> markMissedCallsRead() async {
    await (update(callLogs)
          ..where((c) => c.status.equals('missed') & c.isRead.equals(false)))
        .write(const CallLogsCompanion(isRead: Value(true)));
  }

  Future<void> deleteCallLog(String callId) async {
    await (delete(callLogs)..where((c) => c.callId.equals(callId))).go();
  }

  // ── WAL Backup Helper ────────────────────────────────────────────────────

  /// Flushes the SQLite WAL journal and copies `queststore.db` safely to [destPath].
  Future<bool> checkpointAndCopyTo(String destPath) async {
    if (kIsWeb) return false;
    try {
      await customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
      final dbFile = await resolveQuestDatabaseFile();
      if (dbFile == null || !await dbFile.exists()) return false;
      final destFile = File(destPath);
      await destFile.parent.create(recursive: true);
      final tmpFile = File('$destPath.tmp');
      await dbFile.copy(tmpFile.path);
      if (await destFile.exists()) {
        await destFile.delete();
      }
      await tmpFile.rename(destPath);
      return true;
    } catch (e) {
      debugPrint('[QuestDatabase] checkpointAndCopyTo failed: $e');
      return false;
    }
  }
}
