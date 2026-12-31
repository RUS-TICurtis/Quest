import 'package:supabase_flutter/supabase_flutter.dart';

import 'anonymous_inbox_note.dart';

class AnonymousInboxRepository {
  final SupabaseClient _client;

  const AnonymousInboxRepository(this._client);

  Future<List<AnonymousInboxNote>> fetchNotes(String recipientId) async {
    try {
      final rows = await _client
          .from('anonymous_inbox_notes')
          .select('id, body, created_at, read_at, reply_text')
          .eq('recipient_id', recipientId)
          .order('created_at', ascending: false)
          .limit(100);
      return rows.map((row) => AnonymousInboxNote.fromDatabase(row)).toList();
    } catch (_) {
      final rows = await _client
          .from('anonymous_inbox_notes')
          .select('id, body, created_at')
          .eq('recipient_id', recipientId)
          .order('created_at', ascending: false)
          .limit(100);
      return rows.map((row) => AnonymousInboxNote.fromDatabase(row)).toList();
    }
  }

  Future<void> sendNote({
    required String recipientId,
    required String text,
  }) async {
    await _client.rpc(
      'send_anonymous_inbox_note',
      params: {'p_recipient_id': recipientId, 'p_body': text},
    );
  }

  Future<void> deleteNote(String noteId) async {
    await _client.from('anonymous_inbox_notes').delete().eq('id', noteId);
  }

  Future<void> markRead(String noteId) async {
    try {
      await _client.rpc(
        'mark_anonymous_note_read',
        params: {'p_note_id': noteId},
      );
    } catch (_) {
      // Best-effort until migration is applied on live Supabase.
    }
  }

  Future<void> replyToNote({
    required String noteId,
    required String replyText,
  }) async {
    await _client.rpc(
      'reply_anonymous_note',
      params: {'p_note_id': noteId, 'p_reply_text': replyText},
    );
  }

  RealtimeChannel subscribeToInbox({
    required String recipientId,
    required void Function(AnonymousInboxNote note) onNote,
    required void Function(RealtimeSubscribeStatus status) onStatus,
  }) {
    return _client
        .channel('anonymous_inbox_$recipientId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'anonymous_inbox_notes',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: recipientId,
          ),
          callback: (payload) {
            onNote(AnonymousInboxNote.fromDatabase(payload.newRecord));
          },
        )
        .subscribe((status, _) => onStatus(status));
  }
}
