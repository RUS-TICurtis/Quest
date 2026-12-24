import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'communities_provider.dart';

abstract class CommunitiesRepository {
  Future<List<Community>> getCommunities();
  Future<Community> addCommunity(Community community);
}

class SupabaseCommunitiesRepository implements CommunitiesRepository {
  final SupabaseClient _client;

  SupabaseCommunitiesRepository(this._client);

  @override
  Future<List<Community>> getCommunities() async {
    try {
      final data = await _client.from('communities').select().limit(100);
      return (data as List<dynamic>)
          .map((json) => Community.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<Community> addCommunity(Community community) async {
    final data = await _client
        .from('communities')
        .insert(community.toJson())
        .select()
        .single();
    return Community.fromJson(data);
  }
}

final communitiesRepositoryProvider = Provider<CommunitiesRepository>((ref) {
  return SupabaseCommunitiesRepository(Supabase.instance.client);
});
