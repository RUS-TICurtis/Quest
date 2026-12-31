# 11. Database Schema Reference
_Last Modified: 2026-12-31_

## The Schema Rule
When interacting with the database from Dart or Edge Functions, **only use what has already been created in the Supabase schema migrations**. Supabase accepts what is defined in its tables. Our schemas feature a mix of `camelCase` (e.g. `createdAt`) and `snake_case` (e.g. `avatar_url`). Do not attempt to enforce a single naming convention in Dart; use the exact column names as defined in the DB.

## Column Standardization: `avatar_url`
Historically, `profiles` had both `avatarUrl` and `avatar_url`. 
**Decision:** We standardize strictly on **`avatar_url`** in Dart when reading/writing from `profiles` because this matches the expectation of the Supabase edge functions (e.g. `get-feed`, `like-video`, `update-profile`). Do not use `avatarUrl` in Supabase inserts/updates.

## Caching Layer Assignment
- **SharedPreferences** (`local_storage_service.dart`): Lightweight settings and UI preferences, global/per-chat Gallery visibility, push throttle state, migration flags, Tic-Tac-Toe state/history, and the anonymous inbox's local snapshot.
- **Drift / SQLite (`queststore.db`, WAL + FTS5, `schemaVersion = 4`)** (`quest_database.dart` + `local_database_service.dart`): All structured local data (retired stalled Hive/Isar):
  - `chat_rooms` — ChatRoom metadata with reactive `.watch()` streams
  - `chat_messages` + `chat_messages_fts` (FTS5) — Indexed chat history, cursor pagination, inline `MessageType.call` bubbles, and instant full-text keyword search
  - `call_logs` (`tables/call_tables.dart`) — Offline-first 1:1 voice/video call history (`call_id`, `peer_id`, `peer_name`, `peer_avatar_url`, `room_id`, `call_type`, `direction`, `status`, `duration_seconds`, `created_at`, `ended_at`, `is_read`) with reactive missed-call badge streams
  - `feed_videos` — Lightweight Mux metadata (`muxPlaybackId`, `aspectRatio`, `watchProgressMs`, `hasSeen`; never stores video binaries), capped at 100 entries
  - `member_profiles` — 15-min stale-while-revalidate profile cache
  - `stories` — 24h TTL cache linked to `Quest/Media/.Stories/`
  - `media_index` & `media_refs` — Content-addressed SHA-256 media deduplication & reference counting
- **Structured Local Media (`Quest/`)** (`quest_storage_directories.dart` + `quest_media_storage_service.dart`): Android `Android/media/com.quest.quest/Quest/`, iOS `<AppDocuments>/Quest/`, Desktop `<AppSupport>/Quest/`. See [14_local_storage_architecture.md](14_local_storage_architecture.md).
- **cached_network_image**: Network images (avatars, thumbnails). Disk cache.

## Edge Functions
- `get-feed`: Takes `seed`, `cursor`, `limit`, `seen_ids`, `recent_genres`. Returns feed videos.
- `interact-video`: Takes `video_id`, `action`. Increments counts on the `videos` table.
- `update-profile`: Takes `username`, `full_name`, `avatar_url`, `bio`.
- `stage-token`: Authenticates caller JWT, validates `call_sessions` membership/stage access, and returns LiveKit room JWT + `url` + `fallback_url`.
- `dispatch-push-notification`: Handles DB webhooks for chat, game invites, and `call_sessions` (`INSERT` → data-only Android FCM `PHONE_CALL_REQUEST` on `quest_calls`; `UPDATE` from `ringing` → silent `PHONE_CALL_CANCEL` / `PHONE_CALL_ANSWERED_ELSEWHERE`).

## Supabase Realtime & Calling Reliability (`20261231010000_call_reliability_and_cancel_push.sql`)
- **Chat**: Channel name `chat_messages_for_$userId`, listening to `INSERT` on `chat_messages` in `public` schema.
- **Calls**: `public.call_sessions` (`last_heartbeat_at`, `g_a_hash`, `g_a`, `g_b`, `key_fingerprint`), `public.call_signals`, `public.call_ratings`, `public.call_debug_logs`, plus RPCs `is_user_busy_in_call(p_user_id)` (staleness TTL + zombie reaper), `accept_call_atomic(p_call_id, p_g_b, p_protocol)`, and `touch_call_heartbeat(p_call_id)`.
- **Stage & Group/Community Calls (`20261231020000_stages_and_group_calls.sql`)**: `public.stage_rooms` (`kind`: `stage`/`group_call`/`community_voice`, `community_id`, `chat_room_id`, `topic`, `max_speakers`, `last_heartbeat_at`, `ended_at`) + `public.stage_participants` (`role`, `hand_raised`, `is_muted_by_mod`, `kicked_at`) + RPCs `can_moderate_stage`, `join_stage_participant`, `moderate_stage_participant`, `touch_stage_heartbeat`, `leave_or_handover_stage`; `stage-token` strictly derives `canPublish` from DB role (1h TTL) and enforces membership/kick gates.
- **Anonymous inbox**: Recipient-filtered `INSERT` changes on `public.anonymous_inbox_notes`; notes are persisted before the sender sees a success state.

## Anonymous Inbox Notes (`20261222000000_mini_game_pipelines.sql`)
- **`public.anonymous_inbox_notes`** stores `id`, `recipient_id`, `body` (1–500 trimmed characters), and `created_at`; sender identity is not stored. The app fetches the latest 100 notes and keeps a local snapshot.
- **RLS** allows authenticated non-guests to read only their own notes. Direct table writes are revoked.
- **`send_anonymous_inbox_note(p_recipient_id, p_body)`** is an authenticated RPC that verifies the sender and recipient share a direct chat before inserting.

## Unified Two-Tier Comments (`20261218000000_unified_comments_system.sql`)
- **`public.comments`**: Shared across `video` (`video_id -> public.videos(id) ON DELETE CASCADE`) and `community_post` (`community_post_id -> public.community_posts(id) ON DELETE CASCADE`) with generated `target_id` and strict XOR `CHECK`. Enforces 2-tier max nesting (`enforce_two_tier_comment_nesting`), privileged column protection (`protect_comment_privileged_columns` allowing `pg_trigger_depth() > 1` / `app.bypass_comment_guard`), single-pin partial unique index, `is_locked` post enforcement in RLS, and atomic counter sync (`videos.comment_count`, `community_posts.comment_count`, `comments.reply_count`).
- **`public.comment_likes`**: Composite PK `(comment_id, user_id)` with `sync_comment_like_state()` maintaining `like_count` and `is_creator_liked`.
- **RPCs (`SECURITY DEFINER`)**: `get_comments_page` (4-tuple `Top` / 3-tuple `Newest` keyset pagination + 2 preview replies + creator-only `p_include_hidden`), `get_comment_replies`, `toggle_comment_pin`, and `set_comment_hidden`.
- **Future Option — Smart Tombstone Deletion**: v1 uses cascade hard-delete (`ON DELETE CASCADE`) matching YouTube/Instagram; preserving replies under a `[Comment deleted]` tombstone row is reserved as a future schema option (`status = 'deleted'`).

## Snapchat-Style Radar (`20261218010000_radar_postgis_locations.sql`)
- **`public.user_locations`**: PostGIS `GEOGRAPHY(Point, 4326)` with `GIST` spatial index, `visibility_mode` (`'ghost' | 'guilds' | 'public'`), `ghost_until` timer, `is_fuzzy` (~500m grid snapping), status emoji/text, and 8-hour ephemeral `expires_at` TTL.
- **RPC**: `get_radar_viewport(p_sw_lat, p_sw_lng, p_ne_lat, p_ne_lng)` (`ST_MakeEnvelope` + `ST_Intersects`) returning visible non-expired users inside the active map camera bounds.
- **Future Background Location Note**: v1 uses foreground-only `WhenInUse` location (`geolocator`) to avoid Play Store / App Store background-location review hurdles; adding `ACCESS_BACKGROUND_LOCATION` later requires a prominent in-app disclosure screen before requesting the OS permission.

## Draggable Media Overlays (`20261219000000_add_overlay_items_to_videos.sql`)
- **`public.videos.overlay_items`**: `JSONB NOT NULL DEFAULT '[]'::jsonb` storing non-destructive normalized caption/sticker overlays for videos (`publish-experience` inserts atomically; `get-feed` batch-hydrates `overlay_items` alongside `get_edge_feed`). Photos with overlays are burned in client-side via `MediaBurnInExporter` (`RepaintBoundary -> PNG`) and sent with `overlay_items: []` to prevent double rendering.
- **Drift Local Cache (`schemaVersion = 2`)**: `feed_videos.overlay_items_json` and `stories.overlay_items_json` persist serialized overlay JSON for instant offline/cached playback.

---
## Foundation security migration (added 2026-10-05)
_Last Modified: 2026-10-05_

`20261005000000_foundation_security.sql`: own-row profile RLS, `protect_profile_columns` trigger (level/currentXp/xpToNextLevel/streak/badges/role/creator_status/ban flags are service-role only), unique `lower(username)` index, `profiles_username_format` CHECK (`^[a-z0-9_]{3,30}$`, NOT VALID), RPC `check_username_available(text)`, `is_guest()`, `is_chat_participant(uuid)` (fixes recursive chat policies). Live DB has NO `profiles.full_name` - never write it. Missing tables: event_rsvps, community_members, notifications, xp_events, achievements, challenges, places, presences.

---
## Beacons Schema & Spontaneous Fellowship (added 2026-10-17)
_Last Modified: 2026-10-17_

`20261017000000_beacons_schema.sql`:
- **Table**: `public.beacons`
  - `id`: `UUID PRIMARY KEY DEFAULT gen_random_uuid()`
  - `creator_id`: `UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE`
  - `creator_name`: `TEXT NOT NULL`
  - `creator_avatar`: `TEXT NOT NULL DEFAULT ''`
  - `title`: `TEXT NOT NULL`
  - `description`: `TEXT DEFAULT ''`
  - `hub_id`: `TEXT NOT NULL`
  - `hub_name`: `TEXT NOT NULL`
  - `created_at`: `TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())`
  - `expires_at`: `TIMESTAMPTZ NOT NULL` (1–4 hour ephemeral TTL)
  - `attendee_ids`: `UUID[] NOT NULL DEFAULT '{}'`
  - `attendee_avatars`: `TEXT[] NOT NULL DEFAULT '{}'`
  - `xp_reward`: `INTEGER NOT NULL DEFAULT 50`
  - `angle_ratio`: `DOUBLE PRECISION NOT NULL DEFAULT 0.35`
  - `radius_ratio`: `DOUBLE PRECISION NOT NULL DEFAULT 0.55`
- **RLS Policies**:
  - `Anyone can view active beacons`: `SELECT` allowed where `expires_at > timezone('utc'::text, now())`
  - `Authenticated users can create beacons`: `INSERT` allowed with `auth.uid() = creator_id`

---
## Audit Remediation Migration (`20261202000000_audit_remediation.sql`)
_Last Modified: 2026-12-20_

- Standardized all video pipelines (`get_edge_feed`, `like-video`, `mux-webhook`, `sync-mux-status`, `admin-moderate-video`, `update-creator-video`, `story-cleanup`, `CreatorVideosNotifier`) on `public.videos`.
- Added missing columns (`profiles.updated_at`, `videos.visibility`, `daily_quests.category`, `communities."bannerUrl"`, `events."muxPlaybackId"`/`"videoUrl"`, `chat_rooms.room_type`/`handle`/`description`, `chat_messages` rich media/link/metadata columns) and FK `community_posts_author_profile_fkey`.
- Hardened RLS for `chat_messages`, `notifications` (`UPDATE`/`DELETE`), `stories` (`UPDATE`/`DELETE`), `events` (`UPDATE`), and coordinated `award_xp` with `protect_profile_columns`.

---
## Events Staging Pipeline Migration (`20261202010000_events_staging_columns.sql`)
_Last Modified: 2026-12-20_

- Added `source`, `external_url`, `ghana_region`, `latitude`, `longitude`, and `starts_at` to `public.events` with `UNIQUE (source, external_url)` (`events_source_external_url_key`) for idempotent publishing from `Quest_backend` (Option A).
  - `Authenticated users can update attendee lists`: `UPDATE` allowed for joining active beacons
  - `Creators can delete their own beacons`: `DELETE` allowed with `auth.uid() = creator_id`
- **Automation**: `pg_cron` hourly scheduled job (`cleanup_expired_beacons`) deletes beacons past their `expires_at` timestamp.



## Chat RBAC, Governance, Topics, Invite Links & Join Requests (2026-12-20)
Migration: `supabase/migrations/20261220000000_chat_rbac_and_governance.sql`
- Extends `public.chat_rooms` with `owner_id`, `is_public`, `default_member_permissions` (`BIGINT` bitmask, default `63`), `slow_mode_seconds`, `auto_delete_seconds`, `history_visible_to_new_members`, `require_admin_approval`, `restrict_saving_content`, and `member_count`.
- Extends `public.chat_participants` with `role` check (`'creator' | 'admin' | 'member' | 'banned'`), `custom_admin_title`, `allow_permissions`, `deny_permissions`, and `is_muted`.
- Adds `public.chat_topics` (plus optional `chat_messages.topic_id`), `public.chat_invite_links`, and `public.chat_join_requests` with RLS enabled.
- Adds RPCs: `get_effective_permissions(room_id, user_id)`, `is_chat_handle_available(handle)`, and atomic `create_chat_container(...)`.


## In-Room Atomic RPCs (2026-12-20)
Migration: `supabase/migrations/20261220010000_chat_in_room_rpcs.sql`
- Upgrades `get_user_chat_threads()` to include `is_public`, `owner_id`, `default_member_permissions`, `slow_mode_seconds`, `auto_delete_seconds`, `require_admin_approval`, and `restrict_saving_content`.
- Adds `join_chat_via_link(invite_code)`, `review_join_request(request_id, approve)`, and `update_member_role(room_id, target_user_id, role, custom_title, allow, deny)`.
