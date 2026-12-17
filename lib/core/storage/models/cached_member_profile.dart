import 'dart:convert';

/// Member profile stale-while-revalidate cache model (persisted in Drift `member_profiles`).
/// Cache TTL: 15 minutes (enforced by callers checking [isStale]).
class CachedMemberProfile {
  String userId;
  String name;
  String? username;
  String? avatarUrl;
  String? bio;
  String? initials;
  int level;
  int currentXp;
  int xpToNextLevel;
  int streak;
  String archetypesJson;
  String badgesJson;
  DateTime cachedAt;

  CachedMemberProfile({
    required this.userId,
    required this.name,
    this.username,
    this.avatarUrl,
    this.bio,
    this.initials,
    this.level = 1,
    this.currentXp = 0,
    this.xpToNextLevel = 100,
    this.streak = 0,
    this.archetypesJson = '[]',
    this.badgesJson = '[]',
    required this.cachedAt,
  });

  List<String> get archetypes =>
      (jsonDecode(archetypesJson) as List).cast<String>();

  List<String> get badges =>
      (jsonDecode(badgesJson) as List).cast<String>();

  bool get isStale =>
      DateTime.now().difference(cachedAt).inMinutes > 15;

  factory CachedMemberProfile.fromSupabaseJson(Map<String, dynamic> json) {
    final rawName =
        (json['name'] ?? json['full_name'] ?? 'Explorer').toString();
    return CachedMemberProfile(
      userId: json['id'] as String,
      name: rawName,
      username: json['username'] as String?,
      avatarUrl: (json['avatarUrl'] ?? json['avatar_url']) as String?,
      bio: json['bio'] as String?,
      initials: json['initials'] as String? ??
          (rawName.isNotEmpty ? rawName[0].toUpperCase() : 'Q'),
      level: (json['level'] as int?) ?? 1,
      currentXp: (json['currentXp'] as int?) ?? 0,
      xpToNextLevel: (json['xpToNextLevel'] as int?) ?? 100,
      streak: (json['streak'] as int?) ?? 0,
      archetypesJson: jsonEncode(json['archetypes'] ?? <String>[]),
      badgesJson: jsonEncode(json['badges'] ?? <String>[]),
      cachedAt: DateTime.now(),
    );
  }
}
