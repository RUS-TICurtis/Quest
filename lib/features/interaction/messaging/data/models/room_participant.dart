/// Participant metadata for group and channel info views.
class RoomParticipant {
  final String userId;
  final String name;
  final String? username;
  final String? avatarUrl;
  final String? role;

  const RoomParticipant({
    required this.userId,
    required this.name,
    this.username,
    this.avatarUrl,
    this.role,
  });
}
