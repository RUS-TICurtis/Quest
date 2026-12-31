import 'package:drift/drift.dart';

/// Relational Drift table for local offline-first voice & video call history.
@TableIndex(name: 'idx_call_logs_created', columns: {#createdAt})
@TableIndex(name: 'idx_call_logs_unread_missed', columns: {#status, #isRead})
class CallLogs extends Table {
  TextColumn get callId => text()();
  TextColumn get peerId => text()();
  TextColumn get peerName => text().withDefault(const Constant('Explorer'))();
  TextColumn get peerAvatarUrl => text().nullable()();
  TextColumn get roomId => text().nullable()();

  /// `'audio'` or `'video'`
  TextColumn get callType => text().withDefault(const Constant('audio'))();

  /// `'outgoing'` or `'incoming'`
  TextColumn get direction => text().withDefault(const Constant('outgoing'))();

  /// `'completed'`, `'missed'`, `'declined'`, `'busy'`, `'failed'`
  TextColumn get status => text().withDefault(const Constant('completed'))();

  IntColumn get durationSeconds => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  BoolColumn get isRead => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {callId};
}
