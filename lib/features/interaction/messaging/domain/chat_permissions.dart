/// Container types supported by Quest's unified messaging architecture.
enum ContainerType {
  group,
  forum,
  channel;

  String get dbValue => name;

  static ContainerType fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'forum':
        return ContainerType.forum;
      case 'channel':
        return ContainerType.channel;
      default:
        return ContainerType.group;
    }
  }
}

/// 64-bit integer bitmask permission flags mirroring PostgreSQL
/// `get_effective_permissions()` in `20261220000000_chat_rbac_and_governance.sql`.
class ChatPermission {
  const ChatPermission._();

  static const int sendText = 1 << 0; // 1
  static const int sendMedia = 1 << 1; // 2
  static const int sendStickersGifs = 1 << 2; // 4
  static const int embedLinks = 1 << 3; // 8
  static const int sendPolls = 1 << 4; // 16
  static const int addMembers = 1 << 5; // 32
  static const int pinMessages = 1 << 6; // 64
  static const int manageTopics = 1 << 7; // 128
  static const int changeInfo = 1 << 8; // 256
  static const int deleteOthersMessages = 1 << 9; // 512
  static const int banAndApproveMembers = 1 << 10; // 1024
  static const int promoteAdmins = 1 << 11; // 2048

  /// Default rights for regular group/forum members (63 = bits 0..5).
  static const int defaultMemberMask =
      sendText | sendMedia | sendStickersGifs | embedLinks | sendPolls | addMembers;

  /// Full rights for room creators (4095 = bits 0..11).
  static const int fullCreatorMask = (1 << 12) - 1;

  static bool hasPermission(int mask, int flag) => (mask & flag) == flag;

  static int togglePermission(int mask, int flag, bool enabled) {
    return enabled ? (mask | flag) : (mask & ~flag);
  }

  /// Mirrors SQL: `(default | allow) & ~deny`, with `creator` = full and `banned` = 0.
  static int computeEffectivePermissions({
    required int defaultMemberPermissions,
    required String role,
    int allowPermissions = 0,
    int denyPermissions = 0,
  }) {
    if (role == 'banned') return 0;
    if (role == 'creator') return fullCreatorMask;
    return (defaultMemberPermissions | allowPermissions) & (~denyPermissions);
  }
}

/// Immutable payload for creating a group, forum, or channel atomically.
class ContainerCreationConfig {
  final ContainerType type;
  final String title;
  final String? description;
  final String? avatarLocalPath;
  final String? avatarUrl;
  final bool isPublic;
  final String? handle;
  final int defaultMemberPermissions;
  final int slowModeSeconds;
  final int? autoDeleteSeconds;
  final bool historyVisibleToNewMembers;
  final bool requireAdminApproval;
  final bool restrictSavingContent;
  final List<String> initialMemberIds;

  const ContainerCreationConfig({
    required this.type,
    required this.title,
    this.description,
    this.avatarLocalPath,
    this.avatarUrl,
    this.isPublic = false,
    this.handle,
    this.defaultMemberPermissions = ChatPermission.defaultMemberMask,
    this.slowModeSeconds = 0,
    this.autoDeleteSeconds,
    this.historyVisibleToNewMembers = true,
    this.requireAdminApproval = false,
    this.restrictSavingContent = false,
    this.initialMemberIds = const [],
  });

  ContainerCreationConfig copyWith({
    ContainerType? type,
    String? title,
    String? description,
    String? avatarLocalPath,
    String? avatarUrl,
    bool? isPublic,
    String? handle,
    int? defaultMemberPermissions,
    int? slowModeSeconds,
    int? autoDeleteSeconds,
    bool? historyVisibleToNewMembers,
    bool? requireAdminApproval,
    bool? restrictSavingContent,
    List<String>? initialMemberIds,
  }) {
    return ContainerCreationConfig(
      type: type ?? this.type,
      title: title ?? this.title,
      description: description ?? this.description,
      avatarLocalPath: avatarLocalPath ?? this.avatarLocalPath,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isPublic: isPublic ?? this.isPublic,
      handle: handle ?? this.handle,
      defaultMemberPermissions:
          defaultMemberPermissions ?? this.defaultMemberPermissions,
      slowModeSeconds: slowModeSeconds ?? this.slowModeSeconds,
      autoDeleteSeconds: autoDeleteSeconds ?? this.autoDeleteSeconds,
      historyVisibleToNewMembers:
          historyVisibleToNewMembers ?? this.historyVisibleToNewMembers,
      requireAdminApproval: requireAdminApproval ?? this.requireAdminApproval,
      restrictSavingContent:
          restrictSavingContent ?? this.restrictSavingContent,
      initialMemberIds: initialMemberIds ?? this.initialMemberIds,
    );
  }

  Map<String, dynamic> toRpcParams({String? uploadedAvatarUrl}) {
    final resolvedAvatar = uploadedAvatarUrl ?? avatarUrl;
    return {
      'p_room_type': type.dbValue,
      'p_title': title.trim(),
      'p_description': (description?.trim().isEmpty ?? true) ? null : description!.trim(),
      'p_avatar_url': (resolvedAvatar?.isEmpty ?? true) ? null : resolvedAvatar,
      'p_is_public': isPublic,
      'p_handle': isPublic ? handle?.trim().toLowerCase() : null,
      'p_default_member_permissions': defaultMemberPermissions,
      'p_slow_mode_seconds': slowModeSeconds,
      'p_auto_delete_seconds': autoDeleteSeconds,
      'p_history_visible_to_new_members': historyVisibleToNewMembers,
      'p_require_admin_approval': requireAdminApproval,
      'p_restrict_saving_content': restrictSavingContent,
      'p_initial_member_ids': initialMemberIds,
    };
  }
}
