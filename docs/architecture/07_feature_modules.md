_Last Modified: 2026-12-31_

# 7. Feature Modules

## Feature Inventory

| Feature | Path | Domain | Status | Backend |
|---|---|---|---|---|
| **Auth & OAuth 2.1** | `lib/features/identity/auth/` | Identity | ✅ Complete | Supabase Auth + Google Native + OAuth 2.1 Server |
| **Profile / XP** | `lib/features/identity/profile/` | Identity | ✅ Complete | `profiles`, `daily_quests`, `community_members`, `event_rsvps`, `award_xp` RPC, `creatorVideosProvider` with inline metadata edit & visibility controls |
| **Leaderboard** | `lib/features/identity/leaderboard/` | Identity | ✅ Complete | `leaderboard` & `communities` tables, weekly guild rankings |
| **Home (Mission Control)** | `lib/features/interaction/home/` | Interaction | ✅ Complete | XP Bar, Quests, Gamification Cockpit, Stories Tray, Story Viewer Modal v2 (`StoryMediaType` classification, load-gated ≥7s image timer, zero-drift video clock sync, 3D Cube PageView, lifecycle/clean-view gestures, ≥25% seen-state) |
| **Video Feed** | `lib/features/interaction/feed/` | Interaction | ✅ Complete | Live `videos` table fallback, `FeedVideoPool`, Quest Share Sheet, Guest Intercepts |
| **Explore & Global Search** | `lib/features/interaction/explore/` | Interaction | 🟡 Partial | Multi-entity Supabase search; `ExploreScreen` uses static hero/fallback items |
| **Mini-Games** | `lib/features/interaction/explore/presentation/games/` | Interaction | ✅ Complete | Friend quests, anonymous notes, Tic-Tac-Toe, and Truth or Dare; online invites target direct chats, game events validate turns/rounds, and inbox notes persist without a sender ID |
| **Connect Hub (4 Pillars)** | `lib/features/interaction/connect/` | Interaction | ✅ Complete | Text-only 4-tab top bar (`ConnectTopTabBar`: `Chats`, `Guilds`, `Events`, `Radar` + right-pinned contextual Search routing to inline chat search or `/explore/search?tab=<pillar>`), WhatsApp-style slim `ConnectStoriesSubRow` (overlapping avatars + syncing indicator, tap/pull down to expand `TelegramStoriesShelf`), plus `ChatFolderTabBar` + `TelegramChatListTile` |
| **Create & Share Experience** | `lib/features/interaction/create/` | Interaction | ✅ Complete | Front/rear camera switch, torch, vlog timer, tap-to-focus, pinch-to-zoom, typed payload (`trimStartMs`/`trimEndMs`), uncluttered `MediaEditPreviewScreen` (`EditTopBar`, `EditBottomBar`, `ImageCropper` photo crop, WhatsApp-style `VideoTrimPlaybackBar` duration tracker & dual-handle trim, `EditCaptionOverlay`, `EditFilterStrip`, drawing undo/palette, emoji stickers), `ShareMediaThumbnailCard`, `PublishDestinationsSelector` (Story/Feed/Group), quest linking, Mux/Cloudinary gateway |
| **Notifications** | `lib/features/interaction/notifications/` | Interaction | ✅ Complete | `notifications` table, in-app alerts, interactive feed with dismiss & read toggles |
| **Messaging / Chat** | `lib/features/interaction/messaging/` | Interaction | ✅ Complete | Supabase Realtime + Drift local outbox with server-side `client_id` deduplication; single-RPC `get_chat_bootstrap` sign-in hydration; Telegram/WhatsApp chat-list UX (`TelegramChatListTile` smart swipe-right Read/Pin + swipe-left Archive/Unarchive with Undo, `ChatListGestureActions`, `MessagesInlineSearchBar`, `ChatPeekPreviewModal` avatar peek without read receipts + 1:1 Voice/Video quick-call actions, `ChatListSelectionBar` with Select All + system-room Archive gating + Unarchive mode, `MuteDurationModal` with `LocalStorageService.keyMutedUntilMap` expiry pruning, `ArchivedChatsScreen` gesture/peek/multi-select parity, swipe-to-hide / pull-down-to-reveal `ArchivedChatsBanner`, auto-unarchive unmuted chats on incoming delta, `showSatinModalDialog` blurred floating modals for `DeleteChatDialog`, `CallTypeSheet`, `CallRatingSheet`, and `DesktopCallDevicesSheet`, 5-second `ChatDeletionPipelineNotifier` + `UndoCountdownSnackBar`, `delete_chat_history` RPC, and reference-counted local media GC); WhatsApp×Telegram Hybrid Composer (`InlineMarkdownEditingController`, animated Camera, Send Silently/Schedule, `VoiceVideoRecorderBar` Mic↔Round Video hold/slide/lock) + `HybridAttachmentSheet` + `SpoilerParticleOverlay`, `RoundVideoNoteBubble`, `LocationPinBubble`, `ProfileCardBubble`, `QuotedReferenceCard` (status replies & feed shares); chat screen is composed from `ChatScreenAppBar`, `ChatScreenBody`, `ChatMessagesList`, `ChatMessageBubble`, `ChatMessageActions`, and `ChatMediaActions` |
| **Cortex AI Coach** | `lib/features/intelligence/cortex/` | Intelligence | ✅ Complete | `cortex-ai` Edge Function (`thinkingBudget: 0`, `maxOutputTokens: 2048`, free-tier model waterfall: `gemini-3.5-flash-lite` → `gemini-3.1-flash-lite` → `gemini-2.5-flash-lite` → `gemini-2.5-flash` → `gemini-flash-latest` → `gemma-4-31b-it` / `gemma-4-26b-it`), true SSE streaming via `Dio` (`_streamViaSse`), `CortexTypingBubble`, multi-session Drift history (`CortexHistorySheet`, `ai_coach_hist_*`), and native `.m4a` multimodal voice note understanding |
| **Stage (Audio Rooms)** | `lib/features/interaction/stage/` | Interaction | ✅ Complete | LiveKit SFU (`livekit_client`) + `stage-token` Edge Function + `stage_rooms` |
| **1:1 Voice & Video Calls** | `lib/features/interaction/calls/` | Interaction | ✅ Complete | LiveKit SFU (`LiveKitCallRtcGateway`, AES-GCM E2EE 2048-bit DH) + `call_sessions`/`call_signals` Supabase Realtime + `accept_call_atomic` & `touch_call_heartbeat` RPCs + data-only FCM call pushes + Android self-managed `TelecomManager`/`QuestConnectionService`, `QuestSideButtonPolicy` (OS precedence), `QuestCallAudioManager`, lockscreen `IncomingCallActivity`, Android OS PiP + Drift `CallLogs` (`schemaVersion: 4`), inline DM `MessageType.call` bubbles, `/calls` (`CallHistoryScreen`), `/call/:id?action=` (`CallScreen` Atmospheric Ambient Glow + Satin Glass UI, dual PiP, mid-call voice↔video upgrade, focus-safe desktop shortcuts & anchored device popover). See [15_calling_architecture.md](15_calling_architecture.md) |
| **Communities / Guilds** | `lib/features/society/communities/` | Society | ✅ Complete | `communities`, `community_members`, `community_posts` (backend join/leave, posts & XP wired, live stage discovery) |
| **Events** | `lib/features/society/events/` | Society | ✅ Complete | `events`, `event_rsvps`, Postgres creation & RSVP |
| **Organization Portal** | `lib/features/society/organization/` | Society | 🟡 Scaffold | Host & guild management dashboards (static XP banner metric) |
| **Radar & Beacons** | `lib/features/world/radar/` | World | ✅ Complete | `flutter_map` zero-API dark tile fallback chain (`RadarTileFallbackController`: OSM dark matrix → Esri Dark Gray → OSM DE) + PostGIS `user_locations` & `get_radar_viewport` RPC + privacy/ghost mode + `beacons` |

## Explore Mini-Games

- The Explore launcher opens Friend Quests, the anonymous inbox, Tic-Tac-Toe, and Truth or Dare.
- `explore/data/` owns durable anonymous inbox access and local Tic-Tac-Toe state/history; `explore/presentation/games/` contains the launcher, invite sheet, game screens, and shared live-event support.
- Friend challenges and game invites are limited to one-to-one chat threads. Invite failures leave the picker open and report a plain-language retry message.
- Online Tic-Tac-Toe checks turn, mark, and round number before applying a move. Online actions wait until both players have joined and are acknowledged before changing local game state.
- Anonymous notes are stored in `public.anonymous_inbox_notes` without a sender identifier. The `send_anonymous_inbox_note` RPC permits sending only between existing direct-chat participants; recipients alone can read their notes, including after reconnecting.
- Truth or Dare accepts each completion reward once per displayed prompt. Game prompt text is limited to 280 characters; anonymous notes are limited to 500.
- Tic-Tac-Toe match history stays on the device; the board, history sheet, score indicators, and turn-label rules are kept in focused components/helpers.

## Module Structure (per feature)

Each feature follows this layout:
```
lib/features/<feature>/
  data/
    <feature>_provider.dart   # AsyncNotifier + state model(s)
    <feature>_repository.dart # Abstract + Supabase implementation
  presentation/
    <feature>_screen.dart     # Primary screen
    widgets/                  # Local widget components
```

## Key Notifier Catalog

| Provider | Type | Key Actions |
|---|---|---|
| `authProvider` | `Notifier<AuthState>` | `signInWithEmail()`, `signOut()`, `signUpWithEmail()`, `signInWithGoogleNative()` |
| `userProvider` | `AsyncNotifier<UserState>` | `addXp()`, `toggleQuest()`, `updateName()`, `toggleRsvp()` |
| `eventsProvider` | `AsyncNotifier<EventsState>` | `toggleRsvp()`, `addEvent()`, `setFilter()` |
| `communitiesProvider` | `AsyncNotifier<CommunitiesState>` | `toggleJoin()`, `addCommunity()`, `setCategory()`, `setSearchQuery()` |
| `chatProvider` | `StreamNotifier<ChatState> (Supabase Realtime)` | `sendMessage()`, `editMessage()`, `togglePinThread()`, `toggleMuteThread()`, `markThreadRead()`, `markThreadUnread()`, `deleteThread()`, `clearHistory()` |
| `creatorVideosProvider` | `AsyncNotifier<List<CreatorVideo>>` | `refresh()`, `addVideoLocally()`, `updateVideoMetadata()`, `updateVideoVisibility()`, `deleteVideo()` |
| `stageProvider(id)` | `AsyncNotifier<StageState>` (family) | `toggleMic()`, `toggleHandRaise()`, `promoteToSpeaker()`, `sendReaction()` |
| `radarProvider` | `AsyncNotifier<RadarState>` | `selectHub()`, `checkInToHub()`, `dropBeacon()`, `joinBeacon()` |
| `leaderboardProvider` | `AsyncNotifier<LeaderboardState>` | `setTab()`, `setArchetype()` |
| `storiesProvider` | `AsyncNotifier<List<StoryItem>>` | `addStory()`, `deleteStory()`, `markAsSeen()` |
| `globalSearchProvider` | `StateNotifier<GlobalSearchState>` | `onQueryChanged()`, `setArchetypeFilter()`, `clearSearch()`, `loadTrending()` |

## Telegram Replica Messaging Engine

The messaging architecture is built with custom Telegram-inspired bubble widgets (`lib/features/interaction/messaging/presentation/widgets/bubbles/` and `chat_bubble_models.dart`):
- `ChatMessageBubble` dispatches each message to its typed bubble component, while `ChatMessagesList` owns grouping, date separators, typing/empty states, swipe-to-reply, and list-level gestures. `ChatScreen` supplies the stateful actions via callbacks.
- `ChatMediaActions` owns attachment sheet, camera/gallery/document uploads, location/profile sharing, round-video sending, and poll creation; it receives the active thread, provider ref, upload-state callback, and scroll callback from the screen.
- `ChatScreenBody` owns the conversation layout, composer, scheduled-message strip, mention overlay, and unread jump control. `ChatScreenAppBar` owns the chat header actions, while `ChatMessageActions` handles bubble navigation, selection, media viewers, and message context-menu actions.
- **Visual Style & Themes**: `VBubbleStyle.telegram` and `VBubbleTheme.telegramDark()` rendering authentic Telegram gradients, tail shapes, date chips (`VDateChip`), and read checkmarks.
- **Dynamic Bubble Grouping**: Resolves message sender and temporal proximity via `VMessageGrouping.resolve(...)`, seamlessly clustering consecutive bubbles with custom continuous corner radii.
- **Canvas & Wallpapers**: `TelegramWallpaper` paints Telegram's iconic subtle textured doodle canvas with theme-aware opacity.
- **Rich Message Types**: Supports `VTextBubble` (full markdown parsing, mentions, links), `VImageBubble`, `VVoiceBubble` (waveform scrubber), `VFileBubble`, and interactive `VPollBubble`.
- **Interactive Capabilities**:
  - Swipe-to-reply with active quotation preview banner (`VReplyData`).
  - Context menu actions: Reply, Copy, Edit own message (`editMessage`), Delete message.
  - Media picker: gallery image and video selection via `ImagePicker` with upload progress through `MediaServiceGateway`.
  - Interactive poll creator modal dialog with live question and multi-option setup.
  - Actor-aware emoji reaction pills (`VBubbleReaction`) with quick toggle.
  - In-chat search with real-time character-level substring highlighting (`searchQuery`).
  - Header actions: Tap avatar/name to navigate to recipient's public profile (`/profile/:id`), overflow menu with Mute Notifications toggle, Clear History confirmation, and Delete Chat confirmation.
  - Category tabs on `MessagesScreen` (*All, Direct, Groups, Channels, Bots*), unread count pills, and floating action pencil button.
  - Thread management: Pinned chats sorted sticky to top, muted chat badge indicators, mark as read/unread toggle, and destructive delete confirmation.
- **Input System**: Features a port of Finishd's WhatsApp-style input field (`WhatsAppTextField`) with integrated attachment sheets rendered below the input box and a fully themed, persistent emoji picker (`AppEmojiPicker`).
- **Android Architecture**: Quest operates entirely over native internet messaging backed by Supabase Realtime and Hive local cache.

## Media, Camera & Social OS Publishing Engine

The media capture, ingestion, and story distribution layer connects kinetic real-world participation with social sharing:
- **Full-Bleed Camera Viewfinder (`CreateScreen`)**:
  - Automatically suppresses `MainShell`'s bottom navigation bar on the Create tab (`/create`) for an edge-to-edge camera experience without navigation button collisions.
  - **Hardware Controls**: Front/rear lens switching (`_switchCamera()`), flash/torch cycling (`FlashMode.off -> auto -> torch`), and top floating glass dismiss button (`Icons.close`).
  - **Vlog Capture Mechanics**: Integrated active recording timer (`● REC 00:15 / 01:00`), 60-second automatic duration cutoff, and SVG radial circular progress stroke around the shutter button.
  - **Post Editor**: Embeds `NimblePostCanvas` with Klipy-provided stickers, no missing-asset fallback, no duplicate close control, and working nested back navigation. The Photo/Short/Video mode tabs stay visible while the shutter and camera controls stay hidden; the Nimble share action opens the shared publishing screen.
  - **Nimble Package Fork**: `packages/nimble_story_designer/` keeps only the upstream package library, manifest, and MIT license so Quest can remove Pro badges and keep package UI fixes persistent without storing its large screenshots.
- **Typed Submission Contract (`CreateSubmissionPayload`)**:
  - Discriminated payload model (`image`, `video`, `text`) decoupling text status creation from filesystem file loaders, eliminating crashes.
- **Interactive Review & Experience Publishing (`ShareExperienceScreen`)**:
  - Responsive 9:16 interactive video review container with central play/pause gesture and audio mute/unmute toggle.
  - Retake / discard action returning cleanly to camera mode.
  - **Quest Proof Linking**: Creators can link active daily quests (`QuestItem`) to verify real-world participation and receive dynamic XP rewards upon publication (`+25 XP`).
  - Segmented destination pills (*Story 24h*, *Main Feed*, *Target Guild*).
  - Optimistic profile synchronization: immediately inserts published items into `creatorVideosProvider` (`addVideoLocally`) and `storiesProvider` (`addStory`) for instant reflection on Profile and Manage Uploaded Videos screens without manual refresh.
- **Downstream Sharing & Story Reactions**:
  - **Quest Share Sheet (`FeedScreen`)**: Tapping share triggers a custom bottom sheet with *Copy Link* (`https://qwst.run/experience/:id`), *Send in Chat*, and *Guild Post*.
  - **Interactive Story Viewer (`StoryViewerModalV2`)**: Includes quick emoji reaction pills (`🔥`, `❤️`, `👏`, `🎯`), direct message reply sheet sending real in-app messages to story author, tap author to view profile, and deletion confirmation for owned stories.
- **Creator Video Management (`ManageVideosScreen`)**:
  - Automatic thumbnail extraction with fallback to Mux static thumbnails (`https://image.mux.com/${muxPlaybackId}/thumbnail.jpg`) preventing `.mp4` URLs from breaking image rendering.
  - Edit Details modal updating title and description via `updateVideoMetadata`.
  - Visibility switcher sheet (Public, Followers Only, Private) updating video visibility via `updateVideoVisibility`.
- **Web (`kIsWeb`) Compatibility**: Uses byte streams (`XFile.readAsBytes()`) to bypass `dart:io` restrictions on web.
- **Multi-Cloud Gateways**: Mux direct video ingestion via signed URLs with Cloudinary automatic fallback.
- **Web (`kIsWeb`) Compatibility**: Uses byte streams (`XFile.readAsBytes()`) to bypass `dart:io` restrictions on web.
- **Multi-Cloud Gateways**: Mux direct video ingestion via signed URLs with Cloudinary automatic fallback.

## Authentication & Account Lifecycle

The authentication stack is powered by Supabase Auth (`lib/features/identity/auth/`):
- **Sign In & Sign Up Flow (`LoginScreen`)**:
  - Segmented toggle between **Sign In** and **Create Account**.
  - Direct integration with Supabase Auth (`signInWithPassword` and `signUp`).
  - Full validation: email format checks, min 6-char passwords, password confirmation checks for registrations.
  - "Forgot Password?" dialog triggering Supabase `resetPasswordForEmail`.
  - Social login: **Native In-App Google Sign-In** (`google_sign_in: ^6.3.0` + Supabase `signInWithIdToken`), opening an in-app bottom sheet/modal card without leaving or redirecting the application, with fallback to web OAuth redirect.
  - Auth & onboarding branding: landing, sign-in, sign-up, onboarding, and OAuth consent screens use the Quest owl mark (`QuestBrandMark` / `AuthBrandHeader`); Google auth buttons render the official Google "G" logo via `QuestGoogleButton`.
  - **Email Confirmation Session Verification**: Detects when email confirmation is required (`session == null`) and prompts the user to verify their inbox before switching to Sign In, preventing redirect loops back to splash/landing.
  - Clean error mapping to user-friendly messages for standard Supabase `AuthException` states.
- **Sign Out & Session Revocation**:
  - `authProvider.notifier.signOut()` revokes the Supabase session, resets authentication state, and redirects the user to `/landing`.
  - Confirmation dialog with tactile haptic feedback prevents accidental logouts.
- **OAuth 2.1 Server & MCP Identity Provider (`OAuthConsentScreen` & `OAuthServerService`)**:
  - Acts as an OAuth 2.1 and OpenID Connect (OIDC) identity provider for external apps, developer tools, and Model Context Protocol (MCP) servers.
  - When third-party apps initiate authorization, users land on `/oauth/consent?authorization_id=<id>`.
  - Unauthenticated users are forwarded to `/login?redirect=...` preserving the authorization challenge for seamless post-login authorization.
  - Fetches client info and requested scopes via `GET /auth/v1/oauth/authorizations/{authorization_id}` with Bearer token authentication.
  - Explains requested scopes clearly (`profile`, `email`, `offline_access`, `openid`, `phone`, or custom scopes).
  - Calls `POST /auth/v1/oauth/authorizations/{authorization_id}/consent` with `{"action": "approve"}` or `{"action": "deny"}`.
  - Seamlessly redirects to the client's registered callback URL with authorization code or error status via `url_launcher`.

## Settings & Profile Management Architecture

The Settings experience (`SettingsScreen` at `/settings`) combines best-in-class features from Telegram, WhatsApp, Snapchat, and Instagram:
- **Profile Header & Quick Actions**:
  - Account summary card with real Supabase avatar, display name, `@username`, and level/XP badge.
  - Dedicated "Edit Profile" button leading directly to `/profile/edit`.
- **Account & Security**:
  - Read-only display of the authenticated Supabase email.
  - In-app "Change Password" dialog leveraging `Supabase.instance.client.auth.updateUser(UserAttributes(password: ...))`.
  - Privacy controls: Story visibility dropdown (*Everyone*, *Friends*, *Private*), read receipts switch (using native `SwitchListTile.adaptive`).
- **Appearance & Accent Customization**:
  - Theme palette selector (*Midnight OLED*, *Deep Cyber Dark*, *Aurora Nebula*, *Emerald Matrix*).
  - Dynamic accent color chips (*Quest Blue*, *Emerald*, *Aurora Purple*, *Crimson*, *Gold*).
  - Tactile haptic feedback toggle (using native `SwitchListTile.adaptive`).
- **Notifications & Storage Controls**:
  - Granular notification toggles (using native `SwitchListTile.adaptive`) for DMs, Group chats, Event alerts, and In-app sounds.
  - Telegram-style storage manager: Wi-Fi only auto-download toggle and instant "Clear Media Cache" button (`imageCache.clear()` and `imageCache.clearLiveImages()`).
- **Organization Portal Link**:
  - Direct route entry to `/organization` for host and community admins.
- **Real Backend Profile Persistence (`EditProfileScreen`)**:
  - Avatar image picker uploading bytes directly through `MediaServiceGateway.uploadImageBytes` (web & mobile compatible).
  - Sleek, glassmorphic fields with updated typography and layout padding.
  - Live editing of `name`, `@username`, and `bio` (with remaining character counter).
  - Syncs directly to Supabase `profiles` table: `{ name, username, bio, avatarUrl, avatar_url }`.
  - Replaces all mock placeholder data with active Supabase user profile info.


## Gamification System

XP and leveling logic lives entirely in `UserNotifier`:
- Each level requires `baseXp * level^1.4` XP (exponential curve)
- Daily quests can be toggled on/off (XP is reverted on un-toggle)
- Streak is tracked as consecutive days with at least one quest completed
- Level-up triggers a dialog via `LevelUpDialog` widget (`lib/features/home/presentation/widgets/level_up_dialog.dart`)

## Global Search & Discovery System (Phase 3 Finishd Port)

The Global Search architecture (`GlobalSearchScreen` / `UserSearchScreen` at `/explore/search`) delivers unified multi-entity discovery powered by Finishd's design language:
- **Glassmorphic App Bar**: `BackdropFilter` (sigma 20) with blurred translucent background, search input, clear button, and close action.
- **5-Tab Filter System**:
  - `ALL`: Categorized feed showing top matches across Users, Quests, Events, and Guilds with "See All" drilldowns.
  - `USERS`: User cards with profile avatar, `@username`, archetype chips, trust score badges (e.g. Platinum 95.5), and quick Chat/Profile actions.
  - `QUESTS`: Gamified challenge cards with XP reward badges and status indicators.
  - `EVENTS`: Rich visual cards with cover imagery, date/time chips, category badges, location, and attendee counters.
  - `GUILDS`: Community cards with category badges, member counts, and descriptions.
- **Archetype Filtering**: Horizontal filter chip bar under the Users tab supporting dynamic filtering across `All`, `Adventurer`, `Leader`, `Organizer`, `Creator`, `Connector`, and `Strategist`.
- **Pre-Search Trending**: Populates dynamic "Trending on Quest" items before query execution so the screen is never empty.
- **Unified Videos Schema**: Centralized `videos` table in Supabase supporting multiple archetypes (`feed`, `story`, `chat`, `community`, `event`, `vlog`) with `trust_score` and hourly `pg_cron` 24h story cleanup.

## Stage Audio Rooms, Group Calls & Community Voice Channels

The real-time multi-participant room architecture (`lib/features/interaction/stage/`, `lib/features/interaction/calls/group/`, `lib/features/society/communities/`) runs on **LiveKit SFU** with shared `buildQuestLiveKitRoomOptions()` (AEC/NS/AGC + DTX):
- **Streaming Gateway (`StageAudioService` in `lib/core/audio/stage_audio_service.dart`)**:
  - `QuestStageAudioService` manages LiveKit connections, `CallHardwareService` / `QuestCallForegroundService` lifecycle, `room` exposure for desktop device pickers, exponential-backoff reconnects (`_intentionalLeave` race guard), `speakerVolumeLevelsStream`, and `activeSpeakerIdsStream`.
- **Serverless Token Authority (`stage-token` Edge Function)**:
  - Deployed in `supabase/functions/stage-token/index.ts`. Validates `LIVEKIT_URL`, enforces community/chat membership and `kicked_at` checks, derives `canPublish` strictly from DB `stage_participants` role / room kind, and issues **1h TTL** tokens for Stages/Groups (2h for 1:1 calls).
- **Stage State, Moderation & Realtime (`StageNotifier` & `StageRepository`)**:
  - Uses `stage_rooms` + `stage_participants` with Supabase Presence (`stage_room:<id>`), `postgres_changes`, 30s heartbeats (`touch_stage_heartbeat`), 60s host-reconnect grace handover (`leave_or_handover_stage`), server-enforced moderation RPCs (`promote`, `make_co_host`, `demote`, `mute`, `kick`), and automatic leave arbitration when a 1:1 call becomes active.
- **Modular UI & Persistent Mini-Bar**:
  - `StageScreen` (Atmospheric Ambient Glow, `LayoutBuilder` responsive grids, focus-safe `M`/`Space`/`Esc` shortcuts), `StageSpeakerTile`, `StageAudienceTile`, `StageRaisedHandsSheet`, `StageModerationSheet`, `StageControlDock`, and global `ActiveRoomMiniBar` (shared across minimized Stages and Group Calls).
  - **`ActiveStagesCarousel`**: Filters by real `communityId` UUID and passes `communityId` into `StartStageSheet`.
- **Group Calls & Persistent Community Voice Channels**:
  - `/group-call/:id` (`GroupCallNotifier`, `GroupCallScreen`, `GroupCallGrid`, `GroupCallLiveBanner`) provides Telegram-style drop-in voice/video calls with desktop screen share, `M`/`Esc` shortcuts, and `ActiveRoomMiniBar` minimize support.
  - `CommunityVoiceChannelsSection` in `CommunityDetailScreen` lists member-gated persistent `community_voice` rooms and gates `+ New Voice Channel` to `owner` / `admin` / `moderator` roles via `canManageCommunityVoiceProvider`.



