import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'beacon_model.dart';
import 'radar_map_models.dart';
import 'radar_provider.dart';

abstract class RadarRepository {
  Future<List<HubLocation>> getHubs();
  Future<HubLocation> createMeetingSite(HubLocation site);
  Future<List<RadarMember>> getNearbyMembers();
  Future<List<BeaconModel>> getActiveBeacons({String? hubId});
  Future<BeaconModel> createBeacon(BeaconModel beacon);
  Future<void> joinBeacon(String beaconId, String userId, String userAvatar);
  Future<void> upsertUserLocation({
    required double lat,
    required double lng,
    double? accuracyMeters,
    double? heading,
    double? speedMps,
    required RadarVisibilityMode visibilityMode,
    DateTime? ghostUntil,
    required bool isFuzzy,
    String? statusEmoji,
    String? statusText,
  });
  Future<List<RadarMapUser>> fetchViewportUsers({
    required double swLat,
    required double swLng,
    required double neLat,
    required double neLng,
  });
}

class SupabaseRadarRepository implements RadarRepository {
  final SupabaseClient _supabase;

  SupabaseRadarRepository(this._supabase);

  @override
  Future<List<HubLocation>> getHubs() async {
    try {
      final response = await _supabase.from('radar_nodes').select().limit(100);
      final list = (response as List<dynamic>)
          .map((node) => HubLocation.fromJson(node))
          .toList();
      if (list.isNotEmpty) return list;
    } catch (_) {
      // Table may not be provisioned or network is offline
    }

    return [
      HubLocation(
        id: 'hub_1',
        name: 'City Innovation Hub',
        address: 'Downtown Tech District',
        category: 'Technology & Startups',
        activeMembersCount: 0,
        distanceMiles: 0.3,
        isVerified: true,
        xpBonus: 150,
        imageUrl:
            'https://images.unsplash.com/photo-1497366216548-37526070297c?w=800',
      ),
    ];
  }

  @override
  Future<HubLocation> createMeetingSite(HubLocation site) async {
    try {
      final payload = Map<String, dynamic>.from(site.toJson());
      if (site.id.startsWith('site_')) {
        payload.remove('id');
      }
      payload['created_by'] = _supabase.auth.currentUser?.id;
      final inserted = await _supabase
          .from('radar_nodes')
          .insert(payload)
          .select()
          .maybeSingle();
      if (inserted != null) {
        return HubLocation.fromJson(inserted);
      }
    } catch (e) {
      debugPrint('[SupabaseRadarRepository] createMeetingSite notice: $e');
    }
    return site;
  }

  @override
  Future<List<RadarMember>> getNearbyMembers() async {
    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      final query = _supabase
          .from('profiles')
          .select('id, name, username, avatar_url, bio, archetypes');

      final response = currentUserId != null
          ? await query.neq('id', currentUserId).limit(10)
          : await query.limit(10);

      final members = <RadarMember>[];
      var index = 0;
      for (final row in response as List<dynamic>) {
        final id = row['id']?.toString() ?? 'mem_$index';
        final name = row['name']?.toString() ??
            row['username']?.toString() ??
            'Builder';
        final avatar = row['avatar_url']?.toString() ??
            'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=200';
        final bio = row['bio']?.toString() ?? 'Active on Quest radar';
        final archetypes = row['archetypes'] as List<dynamic>?;
        final archetype = (archetypes != null && archetypes.isNotEmpty)
            ? archetypes.first.toString()
            : 'Adventurer';

        final initials = name.isNotEmpty
            ? name
                .split(' ')
                .map((e) => e.isNotEmpty ? e[0] : '')
                .take(2)
                .join()
                .toUpperCase()
            : 'Q';

        // Deterministic radial coordinates
        final angleRatio = ((id.hashCode.abs() % 100) / 100.0);
        final radiusRatio = 0.25 + ((id.length.hashCode.abs() % 55) / 100.0);
        final distanceFeet = 25 + (index * 15);

        members.add(
          RadarMember(
            id: id,
            name: name,
            initials: initials.isNotEmpty ? initials : 'Q',
            avatar: avatar,
            archetype: archetype,
            distanceFeet: distanceFeet,
            currentHubId: 'hub_1',
            status: bio,
            angleRatio: angleRatio,
            radiusRatio: radiusRatio,
          ),
        );
        index++;
      }

      return members;
    } catch (_) {
      return const [];
    }
  }

  // In-memory cache for beacons dropped/joined during current session
  final List<BeaconModel> _localBeacons = [];

  @override
  Future<List<BeaconModel>> getActiveBeacons({String? hubId}) async {
    try {
      final nowUtc = DateTime.now().toUtc().toIso8601String();
      var query = _supabase.from('beacons').select().gt('expires_at', nowUtc);
      if (hubId != null) {
        query = query.eq('hub_id', hubId);
      }
      final response = await query;
      return (response as List<dynamic>)
          .map((row) => BeaconModel.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // Table may not yet be provisioned or offline
    }

    // Filter local active non-expired beacons
    return _localBeacons
        .where((b) => !b.isExpired && (hubId == null || b.hubId == hubId))
        .toList();
  }

  @override
  Future<BeaconModel> createBeacon(BeaconModel beacon) async {
    BeaconModel saved = beacon;
    try {
      final payload = Map<String, dynamic>.from(beacon.toJson());
      if (beacon.id.startsWith('beacon_')) {
        payload.remove('id');
      }
      final inserted = await _supabase
          .from('beacons')
          .insert(payload)
          .select()
          .maybeSingle();
      if (inserted != null) {
        saved = BeaconModel.fromJson(inserted);
      }
    } catch (e) {
      debugPrint('[SupabaseRadarRepository] createBeacon offline fallback: $e');
    }
    _localBeacons.insert(0, saved);
    return saved;
  }

  @override
  Future<void> joinBeacon(
    String beaconId,
    String userId,
    String userAvatar,
  ) async {
    final index = _localBeacons.indexWhere((b) => b.id == beaconId);
    if (index != -1) {
      final b = _localBeacons[index];
      if (!b.attendeeIds.contains(userId)) {
        final updatedIds = [...b.attendeeIds, userId];
        final updatedAvatars = [...b.attendeeAvatars, userAvatar];
        _localBeacons[index] = b.copyWith(
          attendeeIds: updatedIds,
          attendeeAvatars: updatedAvatars,
        );
      }
    }

    try {
      await _supabase.rpc('join_beacon', params: {
        'p_beacon_id': beaconId,
        'p_user_avatar': userAvatar,
      });
    } catch (_) {}
  }

  @override
  Future<void> upsertUserLocation({
    required double lat,
    required double lng,
    double? accuracyMeters,
    double? heading,
    double? speedMps,
    required RadarVisibilityMode visibilityMode,
    DateTime? ghostUntil,
    required bool isFuzzy,
    String? statusEmoji,
    String? statusText,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) return;

    try {
      await _supabase.from('user_locations').upsert({
        'user_id': userId,
        'geom': 'SRID=4326;POINT($lng $lat)',
        'accuracy_meters': accuracyMeters,
        'heading': heading,
        'speed_mps': speedMps,
        'visibility_mode': visibilityMode.dbValue,
        'ghost_until': ghostUntil?.toUtc().toIso8601String(),
        'is_fuzzy': isFuzzy,
        'status_emoji': (statusEmoji != null && statusEmoji.isNotEmpty)
            ? statusEmoji
            : null,
        'status_text': (statusText != null && statusText.isNotEmpty)
            ? statusText
            : null,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 8))
            .toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[SupabaseRadarRepository] upsertUserLocation notice: $e');
    }
  }

  @override
  Future<List<RadarMapUser>> fetchViewportUsers({
    required double swLat,
    required double swLng,
    required double neLat,
    required double neLng,
  }) async {
    try {
      final res = await _supabase.rpc(
        'get_radar_viewport',
        params: {
          'p_sw_lat': swLat,
          'p_sw_lng': swLng,
          'p_ne_lat': neLat,
          'p_ne_lng': neLng,
        },
      );
      if (res is Map && res['users'] is List) {
        return (res['users'] as List)
            .whereType<Map>()
            .map((e) => RadarMapUser.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      debugPrint('[SupabaseRadarRepository] fetchViewportUsers notice: $e');
    }
    return const [];
  }
}

final radarRepositoryProvider = Provider<RadarRepository>((ref) {
  return SupabaseRadarRepository(Supabase.instance.client);
});
