/// Plain Dart model for a cached chat message (persisted in Drift `chat_messages`).
class LocalChatMessage {
  String messageId;
  String? clientId;
  String roomId;
  String text;
  String senderId;
  String createdAt;
  String type;
  bool isPending;
  String? mediaUrl;
  String? localMediaPath;
  String? mediaSha256;
  /// 0 = not downloaded, 1 = downloading, 2 = downloaded
  int transferStatus;
  String? fileName;
  int? fileSize;
  String? linkTitle;
  String? linkSubtitle;
  String? linkTargetRoute;
  String? metadataJson;
  bool isFailed;

  LocalChatMessage({
    required this.messageId,
    this.clientId,
    required this.roomId,
    required this.text,
    required this.senderId,
    required this.createdAt,
    required this.type,
    required this.isPending,
    this.mediaUrl,
    this.localMediaPath,
    this.mediaSha256,
    this.transferStatus = 0,
    this.fileName,
    this.fileSize,
    this.linkTitle,
    this.linkSubtitle,
    this.linkTargetRoute,
    this.metadataJson,
    this.isFailed = false,
  });
}
