# 14. Local Storage Architecture (Drift + Scoped Storage)
_Last Modified: 2026-12-17_

## Overview

Quest uses a three-layer local storage architecture designed for offline-first resilience, instant messaging pagination & search, Scoped Storage compliance on Android 11+, and zero media bloat:

1. **Relational Database — Drift (SQLite `queststore.db`, WAL + FTS5)**: Stores all structured local data (`chat_rooms`, `chat_messages`, `chat_messages_fts`, `feed_videos` Mux metadata, `member_profiles`, `stories`, `media_index`, `media_refs`) inside the private app sandbox (`<AppSupport>/databases/queststore.db`). *Raw video/media binaries are never stored inside SQLite.*
2. **Structured Media Filesystem — `Quest/` Hierarchy**:
   - **Android**: `/storage/emulated/0/Android/media/com.quest.quest/Quest/` via native `Context.getExternalMediaDirs()` (`MethodChannel('com.quest.quest/storage')`). Requires zero runtime storage permissions on Android 11+, survives "Clear Cache", and is browsable via USB/MTP.
   - **iOS**: `<ApplicationDocuments>/Quest/` (sandboxed container).
   - **Windows / macOS / Linux**: `<ApplicationSupport>/Quest/` (hidden from user Documents).
   - **Web**: Graceful filesystem no-op (`isSupported == false`); Drift runs via `drift_flutter` web storage.
3. **Key-Value Settings — `SharedPreferences` (`LocalStorageService`)**: Lightweight scalar toggles, theme/accent selections, global & per-chat Gallery visibility preferences, push notification throttle state, and migration flags.

---

## Directory Hierarchy (`Quest/`)

```text
<PlatformRoot>/Quest/
├── .Shared/                   (.nomedia) External share & download staging (GC > 48h)
├── .Thumbs/                   (.nomedia) Low-res image/video thumbnails (100 MB LRU cap)
├── .trash/                    (.nomedia) Soft-deleted media (GC > 30 days)
├── Backups/                   settings_backup.json
├── Databases/                 queststore.db + rolling queststore-YYYY-MM-DD.db (last 7)
└── Media/
    ├── .Links/                (.nomedia) Cached link preview thumbnails (LRU)
    ├── .Stories/              (.nomedia) Viewed & posted Stories (GC > 24h)
    ├── WallPaper/             Custom chat backgrounds
    ├── Quest Images/          Gallery-visible incoming images
    │   ├── Private/           (.nomedia) Default incoming & private-chat images
    │   └── Sent/              (.nomedia) Outgoing compressed images
    ├── Quest Video/           Gallery-visible incoming videos
    │   ├── Private/           (.nomedia) Default incoming & private-chat videos
    │   └── Sent/              (.nomedia) Outgoing compressed videos
    ├── Quest Audio/           (+ Sent/, Private/ with .nomedia)
    ├── Quest Documents/       (+ Sent/, Private/ with .nomedia)
    ├── Quest Animated Gifs/   (+ Sent/, Private/ with .nomedia)
    ├── Quest Stickers/        (.nomedia) .webp stickers
    ├── Quest Profile Photos/  (.nomedia) Cached & pending user/group avatars
    └── Quest Voice Notes/     (.nomedia) Weekly ISO-8601 subfolders (YYYYWW/)
```

---

## Privacy-by-Default Gallery Visibility (`.nomedia`)

- Incoming **Quest Images** and **Quest Video** default to `Private/` (which contains `.nomedia`) so Quest never clutters the user's device Gallery without consent.
- Users can toggle **Show Quest Media in Gallery** globally in **Settings → Storage & Backups** (`/settings/storage`), or override per chat in **Room Info → Media Visibility** (`Default`, `Show in Gallery`, `Hide from Gallery`).
- When a file is saved to a Gallery-visible folder on Android, `PlatformStorageChannel.scanAndroidMediaFile()` notifies `MediaScannerConnection` so it appears immediately in the Gallery app.

---

## Indexing, Deduplication, Backups & Garbage Collection

- **Full-Text Search (FTS5)**: `chat_messages_fts` virtual table kept automatically synchronized with `chat_messages` via `AFTER INSERT / UPDATE / DELETE` SQLite triggers, queried with `bm25()` ranking via `QuestDatabase.searchMessagesFts()`.
- **SHA-256 Deduplication**: `QuestMediaStorageService` computes streaming SHA-256 hashes (`package:crypto`) and indexes them in `media_index` + `media_refs`. Receiving or forwarding the same file across multiple chats points to a single physical file on disk. When `ref_count` drops to 0, the file is soft-deleted into `Quest/.trash/`.
- **Rolling Local Backups**: `QuestBackupService` uses a pluggable `BackupCodec` (`PlainBackupCodec` currently; AES-256 drop-in ready) to checkpoint WAL and export `Quest/Databases/queststore.db`, 7-day rolling `queststore-YYYY-MM-DD.db`, and `Quest/Backups/settings_backup.json` once per 24 hours automatically or on demand.
- **Garbage Collection**: `QuestGarbageCollector.runMaintenance()` runs non-blockingly after startup to purge `.Stories/` > 24h, `.trash/` > 30d, `.Shared/` > 48h, and enforce a 100 MB LRU cap on `.Thumbs/` + `Media/.Links/`.

---

## Core Files & Providers

- `lib/core/storage/platform_storage_channel.dart` — Android `MethodChannel('com.quest.quest/storage')` bridge
- `lib/core/storage/quest_storage_directories.dart` — `questStorageDirectoriesProvider`
- `lib/core/storage/database/quest_database.dart` (+ `tables/*.dart`, `quest_database_connection.dart`) — `questDatabaseProvider`
- `lib/core/storage/local_database_service.dart` — `localDatabaseProvider` (Drift-backed facade + write-through cache)
- `lib/core/storage/quest_media_storage_service.dart` — `questMediaStorageProvider`
- `lib/core/storage/quest_backup_service.dart` — `questBackupServiceProvider`
- `lib/core/storage/quest_garbage_collector.dart` — `questGarbageCollectorProvider`
- `lib/core/storage/storage_migration_service.dart` — One-time legacy disk migration & `.hive` cleanup
- `lib/features/identity/profile/presentation/storage_manager_screen.dart` — `/settings/storage`
- `lib/features/identity/profile/presentation/widgets/storage_breakdown_card.dart`
- `lib/features/interaction/messaging/presentation/widgets/media_visibility_sheet.dart`
