import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';

enum DraftUploadStatus { draft, pending, failed }

/// Persisted offline fallback or saved draft shown in the Profile Uploads section.
class DraftUploadItem {
  final String id;
  final String title;
  final String description;
  final CreateMediaType mediaType;
  final String? mediaPath;
  final String? burnedMediaPath;
  final List<String> destinations;
  final String? communityId;
  final String? questId;
  final List<String> taggedUsers;
  final bool isMuted;
  final bool isHd;
  final int? trimStartMs;
  final int? trimEndMs;
  final int? compressedSizeBytes;
  final DateTime createdAt;
  final DraftUploadStatus status;
  final String? errorMessage;

  const DraftUploadItem({
    required this.id,
    required this.title,
    required this.description,
    required this.mediaType,
    this.mediaPath,
    this.burnedMediaPath,
    this.destinations = const ['feed'],
    this.communityId,
    this.questId,
    this.taggedUsers = const [],
    this.isMuted = false,
    this.isHd = false,
    this.trimStartMs,
    this.trimEndMs,
    this.compressedSizeBytes,
    required this.createdAt,
    this.status = DraftUploadStatus.pending,
    this.errorMessage,
  });

  bool get isVideo => mediaType == CreateMediaType.video;
  bool get isImage => mediaType == CreateMediaType.image;
  bool get isText => mediaType == CreateMediaType.text;

  String? get effectiveMediaPath => burnedMediaPath ?? mediaPath;

  DraftUploadItem copyWith({
    String? title,
    String? description,
    DraftUploadStatus? status,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DraftUploadItem(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      mediaType: mediaType,
      mediaPath: mediaPath,
      burnedMediaPath: burnedMediaPath,
      destinations: destinations,
      communityId: communityId,
      questId: questId,
      taggedUsers: taggedUsers,
      isMuted: isMuted,
      isHd: isHd,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
      compressedSizeBytes: compressedSizeBytes,
      createdAt: createdAt,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  CreateSubmissionPayload toPayload() {
    return CreateSubmissionPayload(
      mediaType: mediaType,
      mediaPath: mediaPath,
      burnedMediaPath: burnedMediaPath,
      textContent: isText ? description : null,
      bottomCaption: isText ? null : description,
      linkedQuestId: questId,
      isMuted: isMuted,
      isHd: isHd,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
      compressedSizeBytes: compressedSizeBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'mediaType': mediaType.name,
        'mediaPath': mediaPath,
        'burnedMediaPath': burnedMediaPath,
        'destinations': destinations,
        'communityId': communityId,
        'questId': questId,
        'taggedUsers': taggedUsers,
        'isMuted': isMuted,
        'isHd': isHd,
        'trimStartMs': trimStartMs,
        'trimEndMs': trimEndMs,
        'compressedSizeBytes': compressedSizeBytes,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'errorMessage': errorMessage,
      };

  factory DraftUploadItem.fromJson(Map<String, dynamic> json) {
    final rawType = json['mediaType'] as String? ?? 'image';
    final mediaType = CreateMediaType.values.firstWhere(
      (e) => e.name == rawType,
      orElse: () => CreateMediaType.image,
    );
    final rawStatus = json['status'] as String? ?? 'pending';
    final status = DraftUploadStatus.values.firstWhere(
      (e) => e.name == rawStatus,
      orElse: () => DraftUploadStatus.pending,
    );
    return DraftUploadItem(
      id: json['id'] as String? ?? 'draft_${DateTime.now().millisecondsSinceEpoch}',
      title: json['title'] as String? ?? 'Untitled Draft',
      description: json['description'] as String? ?? '',
      mediaType: mediaType,
      mediaPath: json['mediaPath'] as String?,
      burnedMediaPath: json['burnedMediaPath'] as String?,
      destinations: (json['destinations'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['feed'],
      communityId: json['communityId'] as String?,
      questId: json['questId'] as String?,
      taggedUsers: (json['taggedUsers'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isMuted: json['isMuted'] as bool? ?? false,
      isHd: json['isHd'] as bool? ?? false,
      trimStartMs: (json['trimStartMs'] as num?)?.toInt(),
      trimEndMs: (json['trimEndMs'] as num?)?.toInt(),
      compressedSizeBytes: (json['compressedSizeBytes'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: status,
      errorMessage: json['errorMessage'] as String?,
    );
  }
}
