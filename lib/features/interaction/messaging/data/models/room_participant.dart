/// Participant metadata for group and channel info views and bubble signatures.
class RoomParticipant {
  final String userId;
  final String name;
  final String? username;
  final String? avatarUrl;
  final String? role;

  /// Self-assigned member title (e.g. "Guitarist", "Builder").
  final String? customTitle;

  /// Admin-assigned title; when non-empty, overrides [customTitle].
  final String? adminAssignedTitle;

  const RoomParticipant({
    required this.userId,
    required this.name,
    this.username,
    this.avatarUrl,
    this.role,
    this.customTitle,
    this.adminAssignedTitle,
  });

  /// Effective signature/title displayed on chat bubbles:
  /// 1. Admin-assigned title (highest priority — overrides member self-title)
  /// 2. Member self-assigned title
  /// 3. Role fallback (`Owner` / `Admin`)
  String? get effectiveTitle {
    final admin = adminAssignedTitle?.trim();
    if (admin != null && admin.isNotEmpty) return admin;
    final custom = customTitle?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    final r = role?.toLowerCase();
    if (r == 'creator' || r == 'owner') return 'Owner';
    if (r == 'admin') return 'Admin';
    return null;
  }
}
