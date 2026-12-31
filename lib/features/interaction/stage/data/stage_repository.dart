import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository contract for `public.stage_rooms` and `public.stage_participants`.
///
/// Covers Live Stages (`stage`), drop-in Group Calls (`group_call`), and
/// persistent Community Voice Channels (`community_voice`).
abstract class StageRepository {
  Future<StageState> getStageDetails(String stageId);
  Future<List<StageState>> getActiveStages({String? communityId});
  Future<List<StageState>> getCommunityVoiceChannels(String communityId);
  Future<StageState?> getActiveGroupCall(String chatRoomId);

  Future<StageState> createStage({
    required String title,
    required String topic,
    required String communityName,
    String? communityId,
    String? chatRoomId,
    StageRoomKind kind = StageRoomKind.stage,
    required StageSpeaker host,
  });

  Future<StageRole?> joinStageParticipant(String stageId);
  Future<bool> setHandRaised(String stageId, String userId, bool raised);
  Future<Map<String, dynamic>> moderateParticipant(
    String stageId,
    String targetUserId,
    String action,
  );
  Future<void> touchStageHeartbeat(String stageId);
  Future<Map<String, dynamic>> leaveOrHandoverStage(String stageId);
  Future<void> endStage(String stageId);

  Future<void> sendReaction(String stageId, String emoji, double xOffset);

  RealtimeChannel subscribeToStage(
    String stageId, {
    required String currentUserId,
    required String currentUserName,
    required String currentUserAvatar,
    required void Function(String emoji, double xOffset) onReaction,
    required void Function() onParticipantsChanged,
    required void Function(Map<String, dynamic> roomRow) onRoomChanged,
    required void Function(Set<String> presentUserIds) onPresenceSync,
  });

  void unsubscribeFromStage(String stageId, RealtimeChannel channel);
}

class SupabaseStageRepository implements StageRepository {
  final SupabaseClient _supabase;
  final Map<String, RealtimeChannel> _channels = {};

  SupabaseStageRepository(this._supabase);

  RealtimeChannel _getOrCreateChannel(String stageId) {
    return _channels.putIfAbsent(stageId, () {
      return _supabase.channel('stage_room:$stageId');
    });
  }

  static StageState _mapRoomRow(
    Map<String, dynamic> row, {
    List<StageSpeaker> speakers = const [],
    List<StageParticipant> audience = const [],
    String communityName = '',
  }) {
    return StageState(
      stageId: row['id']?.toString() ?? '',
      title: row['name']?.toString() ?? 'Live Stage',
      topic: (row['topic']?.toString().isNotEmpty == true)
          ? row['topic'].toString()
          : (row['description']?.toString() ?? ''),
      communityName: communityName.isNotEmpty
          ? communityName
          : (row['community_name']?.toString() ?? 'Quest'),
      communityId: row['community_id']?.toString(),
      chatRoomId: row['chat_room_id']?.toString(),
      hostId: row['hostId']?.toString() ?? '',
      kind: StageRoomKind.fromDb(row['kind']?.toString()),
      isActive: row['isActive'] as bool? ?? true,
      maxSpeakers: (row['max_speakers'] as num?)?.toInt() ?? 12,
      speakers: speakers,
      audience: audience,
    );
  }

  Future<(List<StageSpeaker>, List<StageParticipant>)> _loadParticipants(
    String stageId,
    String hostId,
  ) async {
    final rows = await _supabase
        .from('stage_participants')
        .select('user_id, role, hand_raised, is_muted_by_mod, left_at, kicked_at')
        .eq('stage_id', stageId)
        .isFilter('left_at', null)
        .isFilter('kicked_at', null);

    final list = (rows as List<dynamic>).cast<Map<String, dynamic>>();
    if (list.isEmpty) {
      return (const <StageSpeaker>[], const <StageParticipant>[]);
    }

    final userIds = list
        .map((r) => r['user_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final profileMap = <String, Map<String, dynamic>>{};
    if (userIds.isNotEmpty) {
      final profileRows = await _supabase
          .from('profiles')
          .select('id, name, username, avatar_url')
          .inFilter('id', userIds);
      for (final raw in (profileRows as List<dynamic>)) {
        final p = raw as Map<String, dynamic>;
        final id = p['id']?.toString();
        if (id != null) profileMap[id] = p;
      }
    }

    final speakers = <StageSpeaker>[];
    final audience = <StageParticipant>[];
    for (final row in list) {
      final uid = row['user_id']?.toString() ?? '';
      if (uid.isEmpty) continue;
      final profile = profileMap[uid];
      final displayName = (profile?['name']?.toString().isNotEmpty == true)
          ? profile!['name'].toString()
          : (profile?['username']?.toString() ?? 'Member');
      final avatar = profile?['avatar_url']?.toString() ?? '';
      final stageRole = uid == hostId
          ? StageRole.host
          : StageRole.fromDb(row['role']?.toString());
      final isMutedByMod = row['is_muted_by_mod'] as bool? ?? false;

      if (stageRole.canSpeak) {
        final label = switch (stageRole) {
          StageRole.host => 'Host',
          StageRole.coHost => 'Co-Host',
          _ => 'Speaker',
        };
        speakers.add(
          StageSpeaker(
            id: uid,
            name: displayName,
            role: label,
            stageRole: stageRole,
            avatar: avatar,
            isMuted: isMutedByMod,
            isMutedByMod: isMutedByMod,
          ),
        );
      } else {
        audience.add(
          StageParticipant(
            id: uid,
            name: displayName,
            avatar: avatar,
            hasHandRaised: row['hand_raised'] as bool? ?? false,
          ),
        );
      }
    }

    // Keep host first, then co-hosts, then speakers.
    speakers.sort((a, b) => a.stageRole.index.compareTo(b.stageRole.index));
    return (speakers, audience);
  }

  @override
  Future<List<StageState>> getActiveStages({String? communityId}) async {
    var query = _supabase
        .from('stage_rooms')
        .select('id, name, description, topic, kind, hostId, community_id, chat_room_id, isActive, max_speakers, createdAt')
        .eq('isActive', true)
        .eq('kind', StageRoomKind.stage.dbValue);

    if (communityId != null && communityId.isNotEmpty) {
      query = query.eq('community_id', communityId);
    }

    final rows = await query.order('createdAt', ascending: false).limit(20);
    final list = (rows as List<dynamic>).cast<Map<String, dynamic>>();
    final results = <StageState>[];
    for (final row in list) {
      final id = row['id']?.toString() ?? '';
      final hostId = row['hostId']?.toString() ?? '';
      final (speakers, audience) = await _loadParticipants(id, hostId);
      results.add(_mapRoomRow(row, speakers: speakers, audience: audience));
    }
    return results;
  }

  @override
  Future<List<StageState>> getCommunityVoiceChannels(String communityId) async {
    final rows = await _supabase
        .from('stage_rooms')
        .select('id, name, description, topic, kind, hostId, community_id, chat_room_id, isActive, max_speakers, createdAt')
        .eq('community_id', communityId)
        .eq('kind', StageRoomKind.communityVoice.dbValue)
        .eq('isActive', true)
        .order('createdAt', ascending: true);

    final list = (rows as List<dynamic>).cast<Map<String, dynamic>>();
    final results = <StageState>[];
    for (final row in list) {
      final id = row['id']?.toString() ?? '';
      final hostId = row['hostId']?.toString() ?? '';
      final (speakers, audience) = await _loadParticipants(id, hostId);
      results.add(_mapRoomRow(row, speakers: speakers, audience: audience));
    }
    return results;
  }

  @override
  Future<StageState?> getActiveGroupCall(String chatRoomId) async {
    final row = await _supabase
        .from('stage_rooms')
        .select('id, name, description, topic, kind, hostId, community_id, chat_room_id, isActive, max_speakers, createdAt')
        .eq('chat_room_id', chatRoomId)
        .eq('kind', StageRoomKind.groupCall.dbValue)
        .eq('isActive', true)
        .order('createdAt', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    final id = row['id']?.toString() ?? '';
    final hostId = row['hostId']?.toString() ?? '';
    final (speakers, audience) = await _loadParticipants(id, hostId);
    return _mapRoomRow(row, speakers: speakers, audience: audience);
  }

  @override
  Future<StageState> createStage({
    required String title,
    required String topic,
    required String communityName,
    String? communityId,
    String? chatRoomId,
    StageRoomKind kind = StageRoomKind.stage,
    required StageSpeaker host,
  }) async {
    final payload = <String, dynamic>{
      'name': title.trim(),
      'description': topic.trim(),
      'topic': topic.trim(),
      'hostId': host.id,
      'kind': kind.dbValue,
      'isActive': true,
      if (communityId != null && communityId.isNotEmpty)
        'community_id': communityId,
      if (chatRoomId != null && chatRoomId.isNotEmpty)
        'chat_room_id': chatRoomId,
    };

    final inserted = await _supabase
        .from('stage_rooms')
        .insert(payload)
        .select('id, name, description, topic, kind, hostId, community_id, chat_room_id, isActive, max_speakers, createdAt')
        .single();

    final stageId = inserted['id'].toString();
    await joinStageParticipant(stageId);

    return _mapRoomRow(
      inserted,
      communityName: communityName,
      speakers: [host.copyWith(stageRole: StageRole.host, role: 'Host')],
      audience: const [],
    );
  }

  @override
  Future<StageState> getStageDetails(String stageId) async {
    final row = await _supabase
        .from('stage_rooms')
        .select('id, name, description, topic, kind, hostId, community_id, chat_room_id, isActive, max_speakers, createdAt')
        .eq('id', stageId)
        .single();

    final hostId = row['hostId']?.toString() ?? '';
    final (speakers, audience) = await _loadParticipants(stageId, hostId);
    return _mapRoomRow(row, speakers: speakers, audience: audience);
  }

  @override
  Future<StageRole?> joinStageParticipant(String stageId) async {
    final res = await _supabase.rpc(
      'join_stage_participant',
      params: {'p_stage_id': stageId},
    );
    if (res is Map<String, dynamic>) {
      if (res['ok'] == true) {
        return StageRole.fromDb(res['role']?.toString());
      }
      final err = res['error']?.toString() ?? 'join_failed';
      throw StateError(err);
    }
    return null;
  }

  @override
  Future<bool> setHandRaised(String stageId, String userId, bool raised) async {
    try {
      await _supabase
          .from('stage_participants')
          .update({'hand_raised': raised})
          .eq('stage_id', stageId)
          .eq('user_id', userId);
      return true;
    } catch (e) {
      debugPrint('[StageRepository] setHandRaised failed: $e');
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>> moderateParticipant(
    String stageId,
    String targetUserId,
    String action,
  ) async {
    final res = await _supabase.rpc(
      'moderate_stage_participant',
      params: {
        'p_stage_id': stageId,
        'p_target_user_id': targetUserId,
        'p_action': action,
      },
    );
    if (res is Map<String, dynamic>) return res;
    return {'ok': false, 'error': 'unexpected_response'};
  }

  @override
  Future<void> touchStageHeartbeat(String stageId) async {
    try {
      await _supabase.rpc(
        'touch_stage_heartbeat',
        params: {'p_stage_id': stageId},
      );
    } catch (e) {
      debugPrint('[StageRepository] touchStageHeartbeat notice: $e');
    }
  }

  @override
  Future<Map<String, dynamic>> leaveOrHandoverStage(String stageId) async {
    try {
      final res = await _supabase.rpc(
        'leave_or_handover_stage',
        params: {'p_stage_id': stageId},
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('[StageRepository] leaveOrHandoverStage notice: $e');
    }
    return {'ok': false};
  }

  @override
  Future<void> endStage(String stageId) async {
    await _supabase
        .from('stage_rooms')
        .update({
          'isActive': false,
          'ended_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', stageId);
  }

  @override
  Future<void> sendReaction(
    String stageId,
    String emoji,
    double xOffset,
  ) async {
    try {
      final channel = _getOrCreateChannel(stageId);
      await channel.sendBroadcastMessage(
        event: 'stage_reaction',
        payload: {
          'emoji': emoji,
          'xOffset': xOffset,
          'senderId': _supabase.auth.currentUser?.id ?? 'anon',
        },
      );
    } catch (e) {
      debugPrint('[StageRepository] sendReaction notice: $e');
    }
  }

  @override
  RealtimeChannel subscribeToStage(
    String stageId, {
    required String currentUserId,
    required String currentUserName,
    required String currentUserAvatar,
    required void Function(String emoji, double xOffset) onReaction,
    required void Function() onParticipantsChanged,
    required void Function(Map<String, dynamic> roomRow) onRoomChanged,
    required void Function(Set<String> presentUserIds) onPresenceSync,
  }) {
    final existing = _channels.remove(stageId);
    if (existing != null) {
      try {
        _supabase.removeChannel(existing);
      } catch (_) {}
    }

    final channel = _supabase.channel(
      'stage_room:$stageId',
      opts: const RealtimeChannelConfig(self: false),
    );
    _channels[stageId] = channel;

    channel
      ..onBroadcast(
        event: 'stage_reaction',
        callback: (payload) {
          final emoji = payload['emoji']?.toString() ?? '🔥';
          final xOffset = (payload['xOffset'] as num?)?.toDouble() ?? 0.5;
          onReaction(emoji, xOffset);
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'stage_participants',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'stage_id',
          value: stageId,
        ),
        callback: (_) => onParticipantsChanged(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'stage_rooms',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: stageId,
        ),
        callback: (payload) => onRoomChanged(payload.newRecord),
      )
      ..onPresenceSync((_) {
        final state = channel.presenceState();
        final present = <String>{};
        for (final entry in state) {
          for (final p in entry.presences) {
            final uid = p.payload['user_id']?.toString();
            if (uid != null && uid.isNotEmpty) present.add(uid);
          }
        }
        onPresenceSync(present);
      })
      ..subscribe((status, [error]) async {
        if (status == RealtimeSubscribeStatus.subscribed &&
            currentUserId.isNotEmpty) {
          try {
            await channel.track({
              'user_id': currentUserId,
              'name': currentUserName,
              'avatar': currentUserAvatar,
              'online_at': DateTime.now().toUtc().toIso8601String(),
            });
          } catch (e) {
            debugPrint('[StageRepository] Presence track notice: $e');
          }
        }
      });

    return channel;
  }

  @override
  void unsubscribeFromStage(String stageId, RealtimeChannel channel) {
    _channels.remove(stageId);
    try {
      _supabase.removeChannel(channel);
    } catch (_) {}
  }
}

final stageRepositoryProvider = Provider<StageRepository>((ref) {
  return SupabaseStageRepository(Supabase.instance.client);
});

final activeStagesProvider = FutureProvider<List<StageState>>((ref) async {
  return ref.watch(stageRepositoryProvider).getActiveStages();
});

final communityVoiceChannelsProvider =
    FutureProvider.family<List<StageState>, String>((ref, communityId) async {
  return ref.watch(stageRepositoryProvider).getCommunityVoiceChannels(communityId);
});

final activeGroupCallForChatProvider =
    FutureProvider.family<StageState?, String>((ref, chatRoomId) async {
  return ref.watch(stageRepositoryProvider).getActiveGroupCall(chatRoomId);
});
