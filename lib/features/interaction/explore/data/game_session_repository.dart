import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quest/features/interaction/explore/data/game_session_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository for chat-anchored `game_sessions` sub-rooms (DM & Group lobbies,
/// participant roles, and attached LiveKit room calls).
class GameSessionRepository {
  final SupabaseClient _client;

  GameSessionRepository(this._client);

  Future<GameSession?> fetchSession(String sessionId) async {
    try {
      final row = await _client
          .from('game_sessions')
          .select()
          .eq('id', sessionId)
          .maybeSingle();
      if (row == null) return null;

      final pRows = await _client
          .from('game_session_participants')
          .select(
            'user_id, role, seat, in_call, muted_notifications, '
            'profiles(name, username, avatar_url)',
          )
          .eq('session_id', sessionId)
          .order('joined_at', ascending: true);

      final participants = (pRows as List)
          .whereType<Map>()
          .map(
            (e) => GameSessionParticipant.fromRow(Map<String, dynamic>.from(e)),
          )
          .toList();

      return GameSession.fromRow(
        Map<String, dynamic>.from(row),
        participants: participants,
      );
    } catch (e) {
      debugPrint('[GameSessionRepository] fetchSession error: $e');
      return null;
    }
  }

  /// Watches live changes on a `game_sessions` row and its participants.
  Stream<GameSession?> watchSession(String sessionId) {
    final controller = StreamController<GameSession?>.broadcast();
    RealtimeChannel? channel;

    Future<void> emitLatest() async {
      final session = await fetchSession(sessionId);
      if (!controller.isClosed) controller.add(session);
    }

    controller.onListen = () {
      unawaited(emitLatest());
      channel = _client
          .channel('game_session_$sessionId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'game_sessions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: sessionId,
            ),
            callback: (_) => unawaited(emitLatest()),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'game_session_participants',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'session_id',
              value: sessionId,
            ),
            callback: (_) => unawaited(emitLatest()),
          )
          .subscribe();
    };

    controller.onCancel = () {
      final ch = channel;
      channel = null;
      if (ch != null) {
        unawaited(_client.removeChannel(ch));
      }
    };

    return controller.stream;
  }

  Future<String?> createSession({
    required String roomId,
    required String gameSlug,
  }) async {
    final res = await _client.rpc(
      'create_game_session',
      params: {'p_room_id': roomId, 'p_game_slug': gameSlug},
    );
    if (res is Map && res['session_id'] != null) {
      return res['session_id'].toString();
    }
    return null;
  }

  Future<({String role, String? seat})?> joinSession(
    String sessionId, {
    bool preferSpectator = false,
  }) async {
    final res = await _client.rpc(
      'join_game_session',
      params: {
        'p_session_id': sessionId,
        'p_prefer_spectator': preferSpectator,
      },
    );
    if (res is Map) {
      return (
        role: res['role']?.toString() ?? 'player',
        seat: res['seat']?.toString(),
      );
    }
    return null;
  }

  Future<void> setCallPresence({
    required String sessionId,
    String? callId,
    required bool inCall,
  }) async {
    try {
      await _client.rpc(
        'set_game_call_presence',
        params: {
          'p_session_id': sessionId,
          'p_call_id': callId,
          'p_in_call': inCall,
        },
      );
    } catch (e) {
      debugPrint('[GameSessionRepository] setCallPresence error: $e');
    }
  }

  Future<void> finishSession({
    required String sessionId,
    String? resultSummary,
  }) async {
    try {
      await _client.rpc(
        'finish_game_session',
        params: {
          'p_session_id': sessionId,
          'p_result_summary': resultSummary,
        },
      );
    } catch (e) {
      debugPrint('[GameSessionRepository] finishSession error: $e');
    }
  }
}
