import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

enum RadarVisibilityMode {
  ghost('ghost', 'Ghost Mode', 'Hidden from everyone on the map'),
  guilds('guilds', 'Guilds & Mutuals', 'Visible to people in your guilds'),
  public('public', 'Public Nearby', 'Visible to nearby Quest explorers');

  final String dbValue;
  final String label;
  final String description;
  const RadarVisibilityMode(this.dbValue, this.label, this.description);

  static RadarVisibilityMode fromDb(String? value) {
    return RadarVisibilityMode.values.firstWhere(
      (m) => m.dbValue == value,
      orElse: () => RadarVisibilityMode.ghost,
    );
  }
}

@immutable
class RadarMapUser {
  final String userId;
  final String name;
  final String? username;
  final String? avatarUrl;
  final LatLng position;
  final double? speedMps;
  final String? statusText;
  final String? statusEmoji;
  final bool isFuzzy;
  final DateTime updatedAt;

  const RadarMapUser({
    required this.userId,
    required this.name,
    this.username,
    this.avatarUrl,
    required this.position,
    this.speedMps,
    this.statusText,
    this.statusEmoji,
    this.isFuzzy = true,
    required this.updatedAt,
  });

  bool get isLiveNow =>
      DateTime.now().difference(updatedAt).inMinutes.abs() <= 15;

  bool get isMoving => (speedMps ?? 0) >= 2.2;

  String get displayHandle =>
      username != null && username!.trim().isNotEmpty
          ? '@${username!.trim()}'
          : name;

  factory RadarMapUser.fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble() ?? 0.0;
    final lng = (json['lng'] as num?)?.toDouble() ?? 0.0;
    return RadarMapUser(
      userId: json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Explorer',
      username: json['username']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      position: LatLng(lat, lng),
      speedMps: (json['speed_mps'] as num?)?.toDouble(),
      statusText: json['status_text']?.toString(),
      statusEmoji: json['status_emoji']?.toString(),
      isFuzzy: json['is_fuzzy'] as bool? ?? true,
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
