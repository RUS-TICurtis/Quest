# Quest Notes & Journal — Implementation Plan

## Goal Description
Build a **Notes & Journal** feature in Quest where users can capture ideas, reflections, voice notes, video recordings, and photos—accessible from both the **Home** screen and **Chat** screens (including saving any chat message/voice note directly to Journal). Entries are **local-first** (instant offline access via Drift SQLite + FTS5 full-text search) with **optional cloud sync** to Supabase (`public.journal_entries`) and **on-demand or automatic AI transcription** for voice notes and video recordings using our existing Gemini multimodal pipeline.

---

## User Review Required

> [!IMPORTANT]
> **Sync Mode Default**: Should cloud sync to Supabase be **enabled by default** (with an offline-only toggle in Journal settings), or **local-only by default** with an opt-in "Sync to Cloud" switch?

> [!IMPORTANT]
> **Transcription Trigger**: Should voice/video transcription run **automatically** right after recording finishes (via `cortex-ai` / a dedicated `transcribe-media` Edge Function), or **on-demand** when the user taps a "Transcribe" button on an entry?

---

## Architecture Overview

```mermaid
flowchart LR
    Home["Home Screen\n(Quick Card + AppBar / FAB)"] --> JournalUI["JournalScreen\n(/journal)"]
    Chat["Chat Screen & Messages\n(Save-to-Journal + Quick Jump)"] --> JournalUI
    JournalUI --> Provider["JournalNotifier\n(Riverpod)"]
    Provider --> Drift["Drift SQLite (v3)\njournal_entries + FTS5"]
    Provider --> Media["QuestMediaStorageService\n(Local .m4a / .mp4 / .jpg)"]
    Provider --> Cloud["Supabase Sync\npublic.journal_entries\n+ Cloudinary Media"]
    Provider --> AI["Transcription Service\n(Gemini Multimodal .m4a)"]
```

---

## Proposed Changes

### 1. Local Storage & Cloud Sync Layer

#### [NEW] `lib/core/storage/database/tables/journal_tables.dart`
Define the `JournalEntries` Drift table:
- `entryId` (`text`, primary key)
- `userId` (`text`)
- `title` (`text`, default `''`)
- `body` (`text`, default `''`)
- `entryType` (`text`: `text`, `voice`, `video`, `photo`, `mixed`)
- `localMediaPath` (`text`, nullable)
- `remoteMediaUrl` (`text`, nullable)
- `durationSeconds` (`integer`, default `0`)
- `transcript` (`text`, nullable)
- `transcriptStatus` (`text`: `none`, `pending`, `done`, `failed`)
- `tagsJson` (`text`, default `'[]'`)
- `mood` (`text`, nullable)
- `sourceChatRoomId` / `sourceMessageId` (`text`, nullable — links back to chat if saved from a conversation)
- `isPinned` (`boolean`, default `false`)
- `syncMode` (`text`: `local_only` or `cloud_synced`)
- `isPendingSync` (`boolean`, default `false`)
- `createdAt` / `updatedAt` (`text` ISO-8601)

#### [MODIFY] `lib/core/storage/database/quest_database.dart`
- Bump `schemaVersion` from `2` to `3`.
- Register `JournalEntries` table and add `journal_entries_fts` FTS5 virtual table (indexing `title`, `body`, `transcript`, `tags_json`) for instant offline search.
- Add `onUpgrade` migration (`if (from < 3)`) creating `journal_entries` and `journal_entries_fts`.

#### [NEW] `supabase/migrations/20261219020000_create_journal_entries.sql`
- Create `public.journal_entries` with strict owner-only RLS (`auth.uid() = user_id` for `SELECT`, `INSERT`, `UPDATE`, `DELETE`) and an index on `(user_id, updated_at DESC)`.

---

### 2. Feature Module: `lib/features/intelligence/journal/`

Following the modular components rule, keep every domain model, repository, provider, screen, and widget in its own focused file:

- `domain/journal_entry.dart` — Immutable `JournalEntry`, `JournalEntryType`, `TranscriptStatus`, `JournalSyncMode`.
- `data/journal_repository.dart` — Local-first Drift CRUD, FTS5 search, optional Supabase upsert/delete sync, Cloudinary upload for cloud-synced media, and local caching via `QuestMediaStorageService`.
- `data/journal_transcription_service.dart` — Sends recorded `.m4a` audio (or extracted audio from video) to our Supabase Edge Function (`transcribe-audio` / `cortex-ai` Gemini multimodal) to return a clean transcript + optional auto-generated title/summary.
- `data/journal_provider.dart` — Riverpod `AsyncNotifier<JournalState>` exposing filtered/searched entries, `createEntry`, `updateEntry`, `deleteEntry`, `transcribeEntry`, `toggleSyncMode`, and `saveFromChatMessage`.

---

### 3. UI & Entry Points

#### [NEW] `lib/features/intelligence/journal/presentation/screens/journal_screen.dart`
- Clean list/timeline of journal entries with search bar (FTS5), filter chips (`All`, `Voice`, `Video`, `Ideas`, `Pinned`), sync status badge (`Local` vs `Synced`), and a bottom quick-capture bar (`New Note`, `Voice Note`, `Video Note`).

#### [NEW] `lib/features/intelligence/journal/presentation/screens/journal_editor_screen.dart`
- Full-screen distraction-free editor supporting:
  - Title + rich body text + mood/tag chips
  - Embedded **Voice Recorder** (reusing `record` `.m4a` + `VoiceNoteBubble` playback)
  - Embedded **Video Recorder / Picker** (reusing `InlineChatVideoSurface` + `FullscreenVideoPlayer`)
  - **Transcription Card**: one-tap **Transcribe** button (or auto-transcribe), live animated `WaveTypingIndicator(label: 'Transcribing')`, editable transcript text, and "Append to Note" / "Copy" actions.
  - Per-entry or global **Local-Only vs Cloud Sync** toggle.

#### [NEW] `lib/features/intelligence/journal/presentation/widgets/`
- `journal_entry_card.dart` — Compact card showing title/snippet, media badge (voice duration / video thumbnail), transcript preview, timestamp, and local/cloud icon.
- `journal_transcript_card.dart` — Collapsible transcript block with re-transcribe and copy controls.

#### [MODIFY] `lib/core/router/app_router.dart`
- Register `/journal` (`JournalScreen`) and `/journal/:entryId` (`JournalEditorScreen`).

#### [MODIFY] `lib/features/interaction/home/presentation/home_screen.dart`
- Add a **Notes & Journal** quick-access icon in the Home `SliverAppBar` and a compact "Quick Note / Journal" action in `_showQuickActionSheet` (and/or a Home dashboard card).

#### [MODIFY] `lib/features/interaction/messaging/presentation/screens/chat_screen.dart` & `messages_screen.dart`
- Add a **Journal** shortcut button in `MessagesScreen` (or `ConnectScreen` / `ChatAppBar`) for instant access from Chat.
- Add **"Save to Journal"** in `ChatMessageContextMenu` so any text message, voice note (with transcription!), or video/photo from a chat can be saved straight into the user's Journal.

---

## Verification Plan

### Automated Tests
1. Run `dart run build_runner build --delete-conflicting-outputs` to regenerate Drift `quest_database.g.dart`.
2. Add unit tests in `test/features/intelligence/journal/journal_repository_test.dart` covering:
   - Drift v2 → v3 migration and `JournalEntries` CRUD + FTS5 search.
   - Local-only vs cloud-synced behavior (ensuring `local_only` entries never call Supabase).
   - Transcript status transitions (`none` → `pending` → `done` / `failed`).
3. Run `flutter analyze` (0 warnings, 0 errors) and `flutter test test/features/intelligence/journal/`.

### Manual Verification
1. Open Journal from **Home** and from **Chat** (both mobile & desktop).
2. Record a voice note in Journal → verify instant local playback → tap **Transcribe** → verify transcript populates and is searchable via FTS5.
3. Record/attach a video note → verify inline playback & fullscreen view.
4. Toggle an entry between **Local Only** and **Cloud Synced** → verify Supabase row creation/removal.
5. Long-press a voice note in a chat → tap **Save to Journal** → verify it appears in Journal with playback and transcription ready.
