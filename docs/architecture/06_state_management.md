_Last Modified: 2026-12-12_

## 6. State Management Architecture (Riverpod 3.x)

Every feature module contains a dedicated `data/` provider managing immutable state through an `AsyncNotifier` or `Notifier`. The codebase is actively transitioning to the Repository Pattern backed by `AsyncNotifier` to prepare for backend integrations.

> [!IMPORTANT]
> **Strict UI Requirement:** All screens (even static ones) must use `ConsumerWidget` or `ConsumerStatefulWidget` to maintain architectural consistency and prepare for future Riverpod integration. Plain `StatelessWidget` and `StatefulWidget` are prohibited at the screen level.

```
┌─────────────────────────────────────────────────────────────┐
│                      UI Presentation Layer                  │
│       (ConsumerWidget / ConsumerStatefulWidget)             │
└──────────────▲──────────────────────────────┬───────────────┘
               │ watch(provider)              │ read(provider.notifier).action()
┌──────────────┴──────────────────────────────▼───────────────┐
│              Riverpod AsyncNotifier / Notifier              │
│             (State mutation & business logic)               │
└──────────────▲──────────────────────────────┬───────────────┘
               │ reads/persists               │ updates/syncs
┌──────────────┴──────────────────────────────▼───────────────┐
│        Repository Interface (Mock / API Implementation)     │
└──────────────▲──────────────────────────────┬───────────────┘
               │ reads/persists               │ updates/syncs
┌──────────────┴──────────────────────────────▼───────────────┐
│              Data Source (Supabase / Isar DB)               │
└─────────────────────────────────────────────────────────────┘
```

## Implemented Modules (Phase 2 & 3 Refactoring)
The following modules strictly adhere to this `AsyncNotifier`/`StateNotifier` + `Repository` pattern:
- **Auth**: `AuthProvider` -> `AuthRepository`
- **Chat**: `ChatProvider` -> `ChatRepository` (TDLib-inspired incremental Realtime delta updates via `ChatDeltaHandler`, single-query `get_user_chat_threads()` RPC with fallback, per-chat local drafts, synced archived threads (`chat_participants.is_archived`), broadcast channel role enforcement, formatted text entity parsing via `TextEntityParser`, explicit `pending`/`sent`/`read`/`error` lifecycle with tap-to-retry, 1:1 canonical room resolution, message editing, pinning, muting, mark unread, rich media upload, and polls)
- **Radar**: `RadarProvider` -> `RadarRepository`
- **Stage**: `StageProvider` -> `StageRepository`
- **Feed**: `FeedController` -> `FeedRepository` (`toggleLike` with `keyLikedVideoIds` local storage set and Supabase `video_reactions` bidirectional synchronization, `incrementCommentCount`, `incrementShareCount`, dwell debouncing, expanded video prefetching)
- **Stories**: `StoriesNotifier` -> `StoriesRepository` (Stale-While-Revalidate pattern with `getCachedStories()` for 0 ms local rendering + background Supabase sync; interactive reply sheet dispatching real in-app messages to story author via `ChatRepository`, quick emoji reactions, author profile deep-link, and owner story deletion)
- **Communities**: `CommunitiesProvider` -> `CommunitiesRepository`
- **Leaderboard**: `LeaderboardProvider` -> `LeaderboardRepository`
- **Creator Videos**: `creatorVideosProvider` (`CreatorVideosNotifier`) -> manages creator uploaded video portfolio, view/like/comment/share metrics aggregation, optimistic instant updates on publish via `addVideoLocally()`, title/description editing via `updateVideoMetadata()`, visibility management (public, followers, private) via `updateVideoVisibility()`, and deletion. Models provide `effectiveThumbnailUrl` falling back to Mux static thumbnails (`https://image.mux.com/${muxPlaybackId}/thumbnail.jpg`) to avoid broken `.mp4` image renders.
- **Global Search**: `GlobalSearchNotifier` (`globalSearchProvider`) -> `GlobalSearchRepository` (`globalSearchRepositoryProvider`)

Each model (e.g. `User`, `ChatMessage`, `StageState`, `UserSearchResult`, `GlobalSearchResults`) implements `fromJson` and `toJson` serialization for seamless Supabase interoperability.

---
## Auth & Profile State (updated 2026-11-13)
_Last Modified: 2026-11-13_

- `authProvider` (`AuthNotifier`) is the single source of truth. `AuthState.accessLevel` = `unauthenticated | guest | member`. The auth stream also delivers refresh/expiry/revocation (user -> null) to the router.
- `AuthNotifier.continueWithGoogle(GoogleIntent)` returns `GoogleAuthOutcome`; sign-in never creates, sign-up never duplicates (native flow). On Windows and desktop platforms, gracefully delegates to browser OAuth (`_client.auth.signInWithOAuth(OAuthProvider.google)`).
- **Multi-Account Session Isolation**: On user sign-out or account switch (`lastKnownUserId != newUserId`), all user-scoped cached data across Hive (`chatRoomsBox`, `chatMessagesBox`, `storyBox`, `profileBox`, `feedVideoBox`) and `SharedPreferences` is purged via `LocalDatabaseService.clearUserSessionData()` and `LocalStorageService.clearProfile()`. In addition, `userProvider`, `chatProvider`, `storiesProvider`, `creatorVideosProvider`, and `feedControllerProvider` are invalidated.
- `userProvider` watches `authProvider`. Uses Stale-While-Revalidate pattern: `build()` returns cached profile snapshot synchronously from SharedPreferences only when matching the active user ID (`cached['userId'] == userId`), preventing any cross-account data leakage. A background refresh silently synchronizes fresh state from Supabase. Guests receive a transient non-persisted profile. Writes are optimistic with rollback and throw (`UsernameTakenException`, `ProfileSaveException`).
- **Stories Pipeline**: `StoriesNotifier` / `SupabaseStoriesRepository` merges both central `videos` (filtered by `video_type = 'story'`) and `stories` tables with profile joins. Supports instant playback for local captured stories (`_StoryLocalVideoPlayer`) and progressive MP4 streaming for remote Mux assets.
- Server XP/level is authoritative in `_refreshUserInBackground` (`user_provider.dart`).
- `FeedVideoPool` (`lib/core/video/feed_video_pool.dart`) uses a generation counter, `ref.onDispose`, list reset detection, and Wi-Fi-only preload preference (`feed_wifi_only`).
- `CortexAiService` (`lib/features/interaction/messaging/data/cortex_ai_service.dart`) invokes the `cortex-ai` Supabase Edge Function with the user's persisted `CortexCoachingStyle` (`LocalStorageService.getCortexCoachingStyle()`).
- `roomParticipantsProvider` (`lib/features/interaction/messaging/data/chat_provider.dart`) resolves real `chat_participants` + `profiles` entries for `RoomInfoScreen`.
