import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/database/quest_database.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Structured metadata stored inside `MessageType.call` chat event bubbles.
class CallEventBubbleMetadata {
  final String callId;
  final CallType callType;
  final String status; // completed | missed | declined | busy | failed
  final int durationSeconds;
  final String callerId;

  const CallEventBubbleMetadata({
    required this.callId,
    required this.callType,
    required this.status,
    required this.durationSeconds,
    required this.callerId,
  });

  Map<String, dynamic> toJson() => {
        'call_id': callId,
        'call_type': callType == CallType.video ? 'video' : 'audio',
        'status': status,
        'duration_seconds': durationSeconds,
        'caller_id': callerId,
      };

  static CallEventBubbleMetadata? tryParse(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final callId = raw['call_id']?.toString();
    if (callId == null || callId.isEmpty) return null;
    return CallEventBubbleMetadata(
      callId: callId,
      callType: raw['call_type'] == 'video' ? CallType.video : CallType.audio,
      status: raw['status']?.toString() ?? 'completed',
      durationSeconds: (raw['duration_seconds'] as num?)?.toInt() ?? 0,
      callerId: raw['caller_id']?.toString() ?? '',
    );
  }
}

/// Offline-first CallLogs repository backed by Drift [QuestDatabase] with
/// Supabase `call_sessions` sync and inline chat call-event bubble persistence.
class CallLogRepository {
  final QuestDatabase? db;
  final SupabaseClient? supabase;

  CallLogRepository({
    required this.db,
    required this.supabase,
  });

  QuestDatabase? get _db => db;
  SupabaseClient? get _supabase => supabase;

  Stream<List<CallLog>> watchCallLogs({bool missedOnly = false}) {
    final db = _db;
    if (db == null) return Stream.value(const []);
    return db.watchCallLogs(missedOnly: missedOnly);
  }

  Stream<int> watchUnreadMissedCount() {
    final db = _db;
    if (db == null) return Stream.value(0);
    return db.watchUnreadMissedCallCount();
  }

  Future<void> markMissedCallsRead() async {
    await _db?.markMissedCallsRead();
  }

  Future<void> deleteCallLog(String callId) async {
    await _db?.deleteCallLog(callId);
  }

  /// Records a completed/missed/declined call into Drift [CallLogs] and appends
  /// an inline WhatsApp/Telegram-style call event bubble in the associated DM.
  Future<void> recordCallOutcome({
    required CallSession session,
    required String currentUserId,
    CallPeerInfo? peer,
    required String resolvedStatus,
    required int durationSeconds,
    bool emitChatBubble = true,
  }) async {
    final db = _db;
    final isOutgoing = session.callerId == currentUserId;
    final peerId = isOutgoing ? session.calleeId : session.callerId;
    final isUnreadMissed = !isOutgoing && resolvedStatus == 'missed';
    final endedAt = session.endedAt ?? DateTime.now().toUtc();

    if (db != null) {
      try {
        await db.upsertCallLog(
          CallLogsCompanion(
            callId: Value(session.id),
            peerId: Value(peerId),
            peerName: Value(peer?.displayName ?? 'Explorer'),
            peerAvatarUrl: Value(peer?.avatarUrl),
            roomId: Value(session.roomId),
            callType:
                Value(session.callType == CallType.video ? 'video' : 'audio'),
            direction: Value(isOutgoing ? 'outgoing' : 'incoming'),
            status: Value(resolvedStatus),
            durationSeconds: Value(durationSeconds < 0 ? 0 : durationSeconds),
            createdAt: Value(session.createdAt),
            endedAt: Value(endedAt),
            isRead: Value(!isUnreadMissed),
          ),
        );
      } catch (e) {
        debugPrint('[CallLogRepository] upsertCallLog notice: $e');
      }
    }

    if (emitChatBubble && session.roomId != null && session.roomId!.isNotEmpty) {
      await _persistChatCallBubble(
        session: session,
        resolvedStatus: resolvedStatus,
        durationSeconds: durationSeconds,
        endedAt: endedAt,
      );
    }
  }

  Future<void> _persistChatCallBubble({
    required CallSession session,
    required String resolvedStatus,
    required int durationSeconds,
    required DateTime endedAt,
  }) async {
    final roomId = session.roomId;
    if (roomId == null || roomId.isEmpty) return;

    final meta = CallEventBubbleMetadata(
      callId: session.id,
      callType: session.callType,
      status: resolvedStatus,
      durationSeconds: durationSeconds,
      callerId: session.callerId,
    );
    final label = _formatSummaryText(meta);
    final msgId = 'call_${session.id}';
    final createdIso = endedAt.toUtc().toIso8601String();

    final db = _db;
    if (db != null) {
      try {
        await db.into(db.chatMessages).insertOnConflictUpdate(
              ChatMessagesCompanion(
                messageId: Value(msgId),
                roomId: Value(roomId),
                textContent: Value(label),
                senderId: Value(session.callerId),
                createdAt: Value(createdIso),
                type: const Value('call'),
                isPending: const Value(false),
                metadataJson: Value(jsonEncode(meta.toJson())),
              ),
            );
      } catch (e) {
        debugPrint('[CallLogRepository] local chat bubble notice: $e');
      }
    }
  }

  static String _formatSummaryText(CallEventBubbleMetadata meta) {
    final kind = meta.callType == CallType.video ? 'Video call' : 'Voice call';
    if (meta.status == 'missed') return 'Missed ${kind.toLowerCase()}';
    if (meta.status == 'declined') return 'Declined ${kind.toLowerCase()}';
    if (meta.status == 'busy') return 'No answer';
    if (meta.durationSeconds > 0) {
      final mins = meta.durationSeconds ~/ 60;
      final secs = meta.durationSeconds % 60;
      final dur = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
      return '$kind · $dur';
    }
    return kind;
  }

  /// Syncs recent Supabase `call_sessions` into local Drift [CallLogs].
  Future<void> syncFromRemote(String currentUserId, {int limit = 60}) async {
    final db = _db;
    final supabase = _supabase;
    if (db == null || supabase == null) return;
    try {
      final rows = await supabase
          .from('call_sessions')
          .select()
          .or('caller_id.eq.$currentUserId,callee_id.eq.$currentUserId')
          .order('created_at', ascending: false)
          .limit(limit);
      final sessions = (rows as List)
          .whereType<Map<String, dynamic>>()
          .map(CallSession.fromJson)
          .where((s) => s.isTerminal)
          .toList();
      if (sessions.isEmpty) return;

      final peerIds = sessions
          .map((s) => s.callerId == currentUserId ? s.calleeId : s.callerId)
          .toSet()
          .toList();
      final profiles = await supabase
          .from('profiles')
          .select('id, name, username, avatar_url')
          .inFilter('id', peerIds);
      final peerMap = <String, CallPeerInfo>{};
      for (final p in (profiles as List).whereType<Map<String, dynamic>>()) {
        final id = p['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final name = (p['name'] ?? p['username'] ?? 'Explorer').toString();
        peerMap[id] = CallPeerInfo(
          id: id,
          displayName: name,
          avatarUrl: p['avatar_url']?.toString(),
        );
      }

      for (final s in sessions) {
        final isOut = s.callerId == currentUserId;
        final peerId = isOut ? s.calleeId : s.callerId;
        final resolvedStatus = switch (s.status) {
          CallStatus.missed => 'missed',
          CallStatus.declined =>
            s.discardReason == CallDiscardReason.busy ? 'busy' : 'declined',
          _ => s.durationSeconds > 0 ? 'completed' : 'missed',
        };
        await recordCallOutcome(
          session: s,
          currentUserId: currentUserId,
          peer: peerMap[peerId],
          resolvedStatus: resolvedStatus,
          durationSeconds: s.durationSeconds,
          emitChatBubble: false,
        );
      }
    } catch (e) {
      debugPrint('[CallLogRepository] syncFromRemote notice: $e');
    }
  }
}

final callLogRepositoryProvider = Provider<CallLogRepository>((ref) {
  QuestDatabase? db;
  try {
    db = ref.watch(questDatabaseProvider);
  } catch (_) {
    db = null;
  }
  SupabaseClient? supabase;
  try {
    supabase = Supabase.instance.client;
  } catch (_) {
    supabase = null;
  }
  return CallLogRepository(db: db, supabase: supabase);
});

final callLogsStreamProvider =
    StreamProvider.family<List<CallLog>, bool>((ref, missedOnly) {
  return ref.watch(callLogRepositoryProvider).watchCallLogs(
        missedOnly: missedOnly,
      );
});

final unreadMissedCallsCountProvider = StreamProvider<int>((ref) {
  return ref.watch(callLogRepositoryProvider).watchUnreadMissedCount();
});
