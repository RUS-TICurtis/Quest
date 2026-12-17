import 'package:drift/drift.dart';

/// Content-addressed SHA-256 index for deduplicated media files on disk.
@TableIndex(name: 'idx_media_index_category', columns: {#category})
@TableIndex(name: 'idx_media_index_trashed', columns: {#trashedAtMs})
class MediaIndex extends Table {
  TextColumn get sha256 => text()();
  TextColumn get localPath => text()();
  TextColumn get remoteUrl => text().nullable()();
  TextColumn get category => text()();
  BoolColumn get isPrivate => boolean().withDefault(const Constant(true))();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  IntColumn get refCount => integer().withDefault(const Constant(1))();
  IntColumn get createdAtMs => integer()();
  IntColumn get lastAccessedAtMs => integer()();
  IntColumn get trashedAtMs => integer().nullable()();

  @override
  Set<Column> get primaryKey => {sha256};
}

/// Join table mapping logical owners (chat message, story, avatar) to physical media files.
@TableIndex(name: 'idx_media_refs_owner', columns: {#ownerType, #ownerId})
class MediaRefs extends Table {
  TextColumn get sha256 =>
      text().references(MediaIndex, #sha256, onDelete: KeyAction.cascade)();
  TextColumn get ownerType => text()();
  TextColumn get ownerId => text()();
  TextColumn get roomId => text().nullable()();

  @override
  Set<Column> get primaryKey => {sha256, ownerType, ownerId};
}
