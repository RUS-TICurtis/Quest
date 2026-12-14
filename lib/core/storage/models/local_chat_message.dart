import 'package:hive/hive.dart';

class LocalChatMessage extends HiveObject {
  String messageId;
  String roomId;
  String text;
  String senderId;
  String createdAt;
  String type;
  bool isPending;
  String? mediaUrl;
  String? fileName;
  int? fileSize;
  String? linkTitle;
  String? linkSubtitle;
  String? linkTargetRoute;
  String? metadataJson;
  bool isFailed;

  LocalChatMessage({
    required this.messageId,
    required this.roomId,
    required this.text,
    required this.senderId,
    required this.createdAt,
    required this.type,
    required this.isPending,
    this.mediaUrl,
    this.fileName,
    this.fileSize,
    this.linkTitle,
    this.linkSubtitle,
    this.linkTargetRoute,
    this.metadataJson,
    this.isFailed = false,
  });
}

class LocalChatMessageAdapter extends TypeAdapter<LocalChatMessage> {
  @override
  final int typeId = 2;

  @override
  LocalChatMessage read(BinaryReader reader) {
    final messageId = reader.readString();
    final roomId = reader.readString();
    final text = reader.readString();
    final senderId = reader.readString();
    final createdAt = reader.readString();
    final type = reader.readString();
    final isPending = reader.readBool();
    String? readNullableStr() =>
        reader.availableBytes > 0 && reader.readBool()
            ? reader.readString()
            : null;
    final mediaUrl = readNullableStr();
    final fileName = readNullableStr();
    final fileSize =
        reader.availableBytes > 0 && reader.readBool() ? reader.readInt() : null;
    final linkTitle = readNullableStr();
    final linkSubtitle = readNullableStr();
    final linkTargetRoute = readNullableStr();
    final metadataJson = readNullableStr();
    final isFailed =
        reader.availableBytes > 0 ? reader.readBool() : false;

    return LocalChatMessage(
      messageId: messageId,
      roomId: roomId,
      text: text,
      senderId: senderId,
      createdAt: createdAt,
      type: type,
      isPending: isPending,
      mediaUrl: mediaUrl,
      fileName: fileName,
      fileSize: fileSize,
      linkTitle: linkTitle,
      linkSubtitle: linkSubtitle,
      linkTargetRoute: linkTargetRoute,
      metadataJson: metadataJson,
      isFailed: isFailed,
    );
  }

  @override
  void write(BinaryWriter writer, LocalChatMessage obj) {
    writer.writeString(obj.messageId);
    writer.writeString(obj.roomId);
    writer.writeString(obj.text);
    writer.writeString(obj.senderId);
    writer.writeString(obj.createdAt);
    writer.writeString(obj.type);
    writer.writeBool(obj.isPending);
    void writeNullableStr(String? v) {
      writer.writeBool(v != null);
      if (v != null) writer.writeString(v);
    }
    writeNullableStr(obj.mediaUrl);
    writeNullableStr(obj.fileName);
    writer.writeBool(obj.fileSize != null);
    if (obj.fileSize != null) writer.writeInt(obj.fileSize!);
    writeNullableStr(obj.linkTitle);
    writeNullableStr(obj.linkSubtitle);
    writeNullableStr(obj.linkTargetRoute);
    writeNullableStr(obj.metadataJson);
    writer.writeBool(obj.isFailed);
  }
}
