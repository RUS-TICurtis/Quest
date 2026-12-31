import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/calls/data/call_debug_collector.dart';
import 'package:quest/core/env/env.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AcceptCallOutcome {
  accepted,
  alreadyAnsweredElsewhere,
  alreadyEnded,
  notFound,
}

class AcceptCallResult {
  final AcceptCallOutcome outcome;
  final CallSession? session;

  const AcceptCallResult({
    required this.outcome,
    this.session,
  });
}

abstract class CallRepository {
  factory CallRepository(SupabaseClient supabase) = SupabaseCallRepository;

  String? get currentUserId;

  Future<CallSession> initiateCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
    String? gAHash,
    CallProtocol? protocol,
  });

  Future<CallSession?> getCallSession(String callId);

  Future<void> updateCallStatus(String callId, CallStatus status);

  Future<void> acknowledgeCallReceived(String callId);

  Future<bool> hasActiveCallForUser(String userId);

  Future<AcceptCallResult> acceptCallWithKey(
    String callId, {
    required String gB,
    CallProtocol? protocol,
  });

  Future<void> confirmCallWithKey(
    String callId, {
    required String gA,
    required String keyFingerprint,
  });

  Future<void> touchCallHeartbeat(String callId);

  Future<void> discardCall(
    String callId, {
    required CallStatus status,
    required CallDiscardReason reason,
    int durationSeconds = 0,
    bool needRating = false,
    bool needDebug = false,
  });

  Future<RtcCallCredentials> fetchRtcCredentials(
    String callId, {
    String? channelId,
  });

  Future<CallPeerInfo> fetchPeerInfo(String userId);

  Stream<CallSession?> watchIncomingCalls(String userId);

  Stream<CallSession?> watchCallSession(String callId);

  Future<void> sendSignalingData(String callId, String payload);

  Stream<List<CallSignal>> watchSignalingData(String callId);

  Future<void> submitCallRating(CallRating rating);

  Future<void> uploadCallDebugLog({
    required String callId,
    required Map<String, dynamic> debugData,
  });
}

class SupabaseCallRepository implements CallRepository {
  final SupabaseClient _supabase;

  SupabaseCallRepository(this._supabase);

  @override
  String? get currentUserId => _supabase.auth.currentUser?.id;

  @override
  Future<CallSession> initiateCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
    String? gAHash,
    CallProtocol? protocol,
  }) async {
    final callerId = currentUserId;
    if (callerId == null) {
      throw Exception('Authentication required to place a call');
    }

    final rawChannelId =
        'call_${DateTime.now().millisecondsSinceEpoch}_$callerId'
            .replaceAll('-', '');
    final channelId = rawChannelId.substring(0, min(32, rawChannelId.length));

    // Push delivery is triggered automatically server-side via DB trigger `trg_push_call_sessions`.
    final row = await _supabase
        .from('call_sessions')
        .insert({
          'channel_id': channelId,
          'room_id': ?roomId,
          'caller_id': callerId,
          'callee_id': calleeId,
          'call_type': callType == CallType.video ? 'video' : 'audio',
          'status': 'ringing',
          'g_a_hash': ?gAHash,
          if (protocol != null) 'protocol': protocol.toJson(),
        })
        .select()
        .single();

    return CallSession.fromJson(row);
  }

  @override
  Future<CallSession?> getCallSession(String callId) async {
    final row = await _supabase
        .from('call_sessions')
        .select()
        .eq('id', callId)
        .maybeSingle();
    if (row == null) return null;
    return CallSession.fromJson(row);
  }

  @override
  Future<void> updateCallStatus(String callId, CallStatus status) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final updates = <String, dynamic>{
      'status': status.name,
      if (status == CallStatus.accepted) 'answered_at': now,
      if (status == CallStatus.declined ||
          status == CallStatus.ended ||
          status == CallStatus.missed)
        'ended_at': now,
    };
    await _supabase.from('call_sessions').update(updates).eq('id', callId);
  }

  @override
  Future<void> acknowledgeCallReceived(String callId) async {
    await _supabase
        .from('call_sessions')
        .update({'received_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', callId)
        .isFilter('received_at', null);
  }

  @override
  Future<bool> hasActiveCallForUser(String userId) async {
    final result = await _supabase.rpc(
      'is_user_busy_in_call',
      params: {'p_user_id': userId},
    );
    return result == true;
  }

  @override
  Future<AcceptCallResult> acceptCallWithKey(
    String callId, {
    required String gB,
    CallProtocol? protocol,
  }) async {
    try {
      final raw = await _supabase.rpc(
        'accept_call_atomic',
        params: {
          'p_call_id': callId,
          'p_g_b': gB,
          'p_protocol': protocol?.toJson(),
        },
      );
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        final outcomeStr = map['outcome']?.toString();
        final sessionMap = map['session'] is Map
            ? Map<String, dynamic>.from(map['session'] as Map)
            : null;
        final session =
            sessionMap != null ? CallSession.fromJson(sessionMap) : null;
        return switch (outcomeStr) {
          'accepted' => AcceptCallResult(
              outcome: AcceptCallOutcome.accepted,
              session: session,
            ),
          'already_answered' => AcceptCallResult(
              outcome: AcceptCallOutcome.alreadyAnsweredElsewhere,
              session: session,
            ),
          'already_ended' => AcceptCallResult(
              outcome: AcceptCallOutcome.alreadyEnded,
              session: session,
            ),
          _ => AcceptCallResult(
              outcome: AcceptCallOutcome.notFound,
              session: session,
            ),
        };
      }
    } catch (_) {
      // Fallback CAS update when migration has not yet been applied
    }

    final rows = await _supabase
        .from('call_sessions')
        .update({
          'status': CallStatus.accepted.name,
          'answered_at': DateTime.now().toUtc().toIso8601String(),
          'g_b': gB,
          if (protocol != null) 'protocol': protocol.toJson(),
        })
        .eq('id', callId)
        .eq('status', CallStatus.ringing.name)
        .select();
    if ((rows as List).isNotEmpty) {
      return AcceptCallResult(
        outcome: AcceptCallOutcome.accepted,
        session: CallSession.fromJson(
          Map<String, dynamic>.from(rows.first as Map),
        ),
      );
    }
    final latest = await getCallSession(callId);
    if (latest == null) {
      return const AcceptCallResult(outcome: AcceptCallOutcome.notFound);
    }
    return AcceptCallResult(
      outcome: latest.status == CallStatus.accepted
          ? AcceptCallOutcome.alreadyAnsweredElsewhere
          : AcceptCallOutcome.alreadyEnded,
      session: latest,
    );
  }

  @override
  Future<void> confirmCallWithKey(
    String callId, {
    required String gA,
    required String keyFingerprint,
  }) async {
    await _supabase.from('call_sessions').update({
      'g_a': gA,
      'key_fingerprint': keyFingerprint,
    }).eq('id', callId);
  }

  @override
  Future<void> touchCallHeartbeat(String callId) async {
    try {
      await _supabase.rpc(
        'touch_call_heartbeat',
        params: {'p_call_id': callId},
      );
    } catch (_) {}
  }

  @override
  Future<void> discardCall(
    String callId, {
    required CallStatus status,
    required CallDiscardReason reason,
    int durationSeconds = 0,
    bool needRating = false,
    bool needDebug = false,
  }) async {
    await _supabase.from('call_sessions').update({
      'status': status.name,
      'discard_reason': reason.value,
      'duration_seconds': durationSeconds < 0 ? 0 : durationSeconds,
      'need_rating': needRating,
      'need_debug': needDebug,
      'ended_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', callId);
  }

  @override
  Future<RtcCallCredentials> fetchRtcCredentials(
    String callId, {
    String? channelId,
  }) async {
    final fallbackChannel =
        (channelId != null && channelId.isNotEmpty) ? channelId : callId;

    final response = await _supabase.functions.invoke(
      'stage-token',
      body: {'call_id': callId},
    );

    if (response.status != 200 || response.data is! Map<String, dynamic>) {
      final serverError = response.data is Map<String, dynamic>
          ? (response.data as Map<String, dynamic>)['error']?.toString()
          : null;
      throw Exception(
        serverError ?? 'Unable to connect call (status ${response.status})',
      );
    }

    final data = response.data as Map<String, dynamic>;
    final token = (data['token'] as String? ?? '').trim();
    final resolvedChannel = (data['channel_id'] as String? ?? '').isNotEmpty
        ? data['channel_id'] as String
        : fallbackChannel;
    final url = (data['url'] as String? ?? '').isNotEmpty
        ? data['url'] as String
        : Env.livekitUrl;
    final fallbackUrl = (data['fallback_url'] as String? ?? '').isNotEmpty
        ? data['fallback_url'] as String
        : Env.livekitFallbackUrl;

    if (token.isEmpty || url.isEmpty) {
      throw Exception('Missing call credentials from server');
    }

    return RtcCallCredentials(
      token: token,
      channelId: resolvedChannel,
      url: url,
      fallbackUrl: fallbackUrl,
    );
  }

  @override
  Future<CallPeerInfo> fetchPeerInfo(String userId) async {
    final row = await _supabase
        .from('profiles')
        .select('id, name, username, avatar_url')
        .eq('id', userId)
        .maybeSingle();

    final displayName = (row?['name'] as String?)?.trim();
    final username = (row?['username'] as String?)?.trim();
    return CallPeerInfo(
      id: userId,
      displayName: (displayName != null && displayName.isNotEmpty)
          ? displayName
          : (username != null && username.isNotEmpty
              ? '@$username'
              : 'Explorer'),
      avatarUrl: row?['avatar_url'] as String?,
    );
  }

  @override
  Stream<CallSession?> watchIncomingCalls(String userId) {
    return _supabase
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .map((rows) {
          final now = DateTime.now().toUtc();
          final ringing = rows
              .map(CallSession.fromJson)
              .where((s) =>
                  s.status == CallStatus.ringing &&
                  now.difference(s.createdAt.toUtc()).inSeconds < 60)
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return ringing.isNotEmpty ? ringing.first : null;
        });
  }

  @override
  Stream<CallSession?> watchCallSession(String callId) {
    return _supabase
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('id', callId)
        .map((rows) => rows.isEmpty ? null : CallSession.fromJson(rows.first));
  }

  @override
  Future<void> sendSignalingData(String callId, String payload) async {
    final senderId = currentUserId;
    if (senderId == null) {
      throw Exception('Authentication required to send call signaling data');
    }
    await _supabase.from('call_signals').insert({
      'call_id': callId,
      'sender_id': senderId,
      'payload': payload,
    });
  }

  @override
  Stream<List<CallSignal>> watchSignalingData(String callId) {
    return _supabase
        .from('call_signals')
        .stream(primaryKey: ['id'])
        .eq('call_id', callId)
        .order('created_at', ascending: true)
        .map((rows) => rows.map(CallSignal.fromJson).toList());
  }

  @override
  Future<void> submitCallRating(CallRating rating) async {
    await _supabase.from('call_ratings').upsert(
          rating.toJson(),
          onConflict: 'call_id,rater_id',
        );
  }

  @override
  Future<void> uploadCallDebugLog({
    required String callId,
    required Map<String, dynamic> debugData,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw Exception('Authentication required to upload call debug logs');
    }
    final sanitized = CallDebugCollector.sanitizeMap(debugData);
    await _supabase.from('call_debug_logs').upsert(
      {
        'call_id': callId,
        'user_id': userId,
        'debug_data': sanitized,
      },
      onConflict: 'call_id,user_id',
    );
  }
}

final callRepositoryProvider = Provider<CallRepository>((ref) {
  return CallRepository(Supabase.instance.client);
});
