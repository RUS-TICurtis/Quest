# Changelog

_Last Modified: 2026-12-12_

## 2026-12-14 — Telegram-Style Message Reactions Enhancements
- Added `keyDefaultReactionEmoji` & `keyRecentReactionEmojis` persistence in [`LocalStorageService`](lib/core/storage/local_storage_service.dart).
- Added double-tap default reaction, `onReactionLongPress`, and spring pop animation in [`BubbleContainer`](lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart) & [`TextMessageBubble`](lib/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart).
- Added [`ReactionDetailsSheet`](lib/features/interaction/messaging/presentation/widgets/reaction_details_sheet.dart) ("Who Reacted") and recent/default reaction bar support in [`ChatMessageContextMenu`](lib/features/interaction/messaging/presentation/widgets/chat_message_context_menu.dart), wired into [`ChatScreen`](lib/features/interaction/messaging/presentation/chat_screen.dart).

## 2026-12-12 — Telegram-Style Scheduled Messages
- Added [`20261212030000_scheduled_messages.sql`](supabase/migrations/20261212030000_scheduled_messages.sql) (`public.scheduled_messages` + RLS) and [`dispatch-scheduled-messages`](supabase/functions/dispatch-scheduled-messages/index.ts).
- Added [`ScheduledMessage`](lib/features/interaction/messaging/data/models/scheduled_message.dart), `scheduledMessagesProvider`, and `scheduleMessage` / `cancelScheduledMessage` / `sendScheduledNow` in [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart).
- Added long-press Send scheduling in [`WhatsAppTextField`](lib/features/interaction/messaging/presentation/whatsapp_text_field.dart), [`ScheduleMessageSheet`](lib/features/interaction/messaging/presentation/widgets/schedule_message_sheet.dart), [`ScheduledMessagesSheet`](lib/features/interaction/messaging/presentation/widgets/scheduled_messages_sheet.dart), and scheduled queue banner in [`ChatScreen`](lib/features/interaction/messaging/presentation/chat_screen.dart).

## 2026-12-12 — Telegram-Style Push Notification System & Phone Call Enhancements
- **Push Notifications Backend**: Added [`20261212010000_push_devices_and_notifications.sql`](supabase/migrations/20261212010000_push_devices_and_notifications.sql) (`user_push_devices`, RLS, `register_push_device`/`unregister_push_device` RPCs, `chat_participants.is_muted`), [`dispatch-push-notification`](supabase/functions/dispatch-push-notification/index.ts), and `sendFCMMessageDetailed` in [`fcm.ts`](supabase/functions/_shared/fcm.ts) to prune `UNREGISTERED`/404 tokens.
- **Flutter Push & Guarded FCM**: Added [`push_payload.dart`](lib/core/services/push_payload.dart), [`push_notification_processor.dart`](lib/core/services/push_notification_processor.dart) (multi-account `user_id` guard, silent `READ_HISTORY`/`MESSAGE_DELETED`/`MESSAGE_MUTED`/`SESSION_REVOKE`, 7-day `MESSAGE_ANNOUNCEMENT` deduplication), and [`push_device_service.dart`](lib/core/services/push_device_service.dart) (guarded `firebase_core`/`firebase_messaging`, 24h registration throttle, sign-out unregistration); wired notification tap deep-linking in [`AppNotificationService`](lib/core/services/app_notification_service.dart) and [`MainShell`](lib/core/shell/main_shell.dart).
- **Phone Calls Enhancements**: Added [`20261212020000_call_enhancements.sql`](supabase/migrations/20261212020000_call_enhancements.sql), [`CallCryptoService`](lib/features/interaction/calls/data/call_crypto_service.dart) (2048-bit MODP DH, 4-emoji fingerprint, Agora E2E key derivation), [`CallDebugCollector`](lib/features/interaction/calls/data/call_debug_collector.dart) (redacted debug telemetry), [`CallE2eBadge`](lib/features/interaction/calls/presentation/widgets/call_e2e_badge.dart), and [`CallRatingSheet`](lib/features/interaction/calls/presentation/widgets/call_rating_sheet.dart) (1–5 stars + problem tags); wired `receivedCall` ack in [`IncomingCallOverlay`](lib/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart) and discard reasons + rating modal in [`CallScreen`](lib/features/interaction/calls/presentation/call_screen.dart).

## 2026-12-12 — TDLib-Inspired Native Chat Engine Upgrades
- **Incremental Delta Sync & Single-Query Hydration**: Added [`ChatDeltaHandler`](lib/features/interaction/messaging/data/chat_delta_handler.dart) to process `chat_messages`, `chat_rooms`, and `chat_participants` Realtime events in-place in Hive without triggering full-inbox N+1 resyncs, plus [`20261212000000_tdlib_chat_upgrades.sql`](supabase/migrations/20261212000000_tdlib_chat_upgrades.sql) (`get_user_chat_threads()` RPC with graceful client fallback).
- **Per-Chat Drafts & Archived Chats**: Extended [`LocalChatRoom`](lib/core/storage/models/local_chat_room.dart), [`LocalStorageService`](lib/core/storage/local_storage_service.dart), [`MessagesScreen`](lib/features/interaction/messaging/presentation/messages_screen.dart), and [`ChatScreen`](lib/features/interaction/messaging/presentation/chat_screen.dart) with debounced auto-saved drafts (`Draft: ...` preview) and archived conversations via [`ArchivedChatsBanner`](lib/features/interaction/messaging/presentation/widgets/archived_chats_banner.dart) and [`ArchivedChatsScreen`](lib/features/interaction/messaging/presentation/archived_chats_screen.dart) (`/connect/archived`).
- **Broadcast Channel Roles & Permissions**: Added `chat_participants.role`, channel write RLS enforcement, creator/admin badge display in [`RoomInfoScreen`](lib/features/interaction/messaging/presentation/room_info_screen.dart), and [`ChannelReadOnlyFooter`](lib/features/interaction/messaging/presentation/widgets/channel_read_only_footer.dart) for non-admin channel subscribers.
- **Formatted Text Entities & Explicit Retry**: Added [`TextEntityParser`](lib/features/interaction/messaging/domain/text_entity_parser.dart) and [`FormattedMessageText`](lib/features/interaction/messaging/presentation/widgets/bubbles/formatted_message_text.dart) for bold, italic, strikethrough, inline code, clickable URLs, and `@username` profile links; added `isFailed` tracking in [`LocalChatMessage`](lib/core/storage/models/local_chat_message.dart), crimson error indicators, and tap-to-retry via `retryMessage()`.

## 2026-12-11 — Chat, Cortex Profile, Room Info & Member Profile Audit Remediation
- **Cortex Profile & Coaching Style**: Added [`CortexProfileScreen`](lib/features/interaction/messaging/presentation/cortex_profile_screen.dart) (`/connect/ai_coach/profile`) and [`CortexCoachingStyle`](lib/features/interaction/messaging/data/models/cortex_coaching_style.dart) persisted via [`LocalStorageService`](lib/core/storage/local_storage_service.dart), eliminating the infinite `/connect/ai_coach` header-tap push loop. Cleaned `**` markdown leakage and added explicit offline fallback labeling in [`CortexAiService`](lib/features/interaction/messaging/data/cortex_ai_service.dart).
- **Member Profile Fixes & Modularization**: Refactored [`MemberProfileScreen`](lib/features/identity/profile/presentation/member_profile_screen.dart) into [`MemberProfileHeader`](lib/features/identity/profile/presentation/widgets/member_profile_header.dart), [`MemberStatsCard`](lib/features/identity/profile/presentation/widgets/member_stats_card.dart), and [`MemberBadgesSection`](lib/features/identity/profile/presentation/widgets/member_badges_section.dart); wired `AppAvatar` rendering, removed fake archetype scores and the local-only `+25 XP` Endorse exploit, and added `fromChat` loop-safe navigation.
- **Group & Channel Room Info & Real Counts**: Added [`RoomInfoScreen`](lib/features/interaction/messaging/presentation/room_info_screen.dart) (`/connect/room/:id/info`), [`RoomParticipant`](lib/features/interaction/messaging/data/models/room_participant.dart), and `roomParticipantsProvider`; persisted real `memberCount` in [`LocalChatRoom`](lib/core/storage/models/local_chat_room.dart) and removed fake `120`/`1500` fallbacks in [`ChatAppBar`](lib/features/interaction/messaging/presentation/widgets/chat_app_bar.dart).
- **Chat Engine & Attachment Cleanup**: Fixed `openRoom` multi-participant `.maybeSingle()` crash, preserved media/metadata fields in `editMessage`, restored Cortex welcome state on `clearHistory`, fixed channel sync in [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart), removed fake Location/Contact/File attachment stubs from [`ChatScreen`](lib/features/interaction/messaging/presentation/chat_screen.dart) and [`ChatAttachmentSheet`](lib/features/interaction/messaging/presentation/widgets/chat_attachment_sheet.dart), and replaced hardcoded `Colors.white` / `isDark: true` with theme tokens.

## 2026-12-04 — Chat List FAB Containment, Desktop Permission Dialogs & Desktop Video Streaming
- Moved the AI Coach and New Message FABs from [`ConnectScreen`](lib/features/interaction/connect/presentation/connect_screen.dart) into [`MessagesScreen`](lib/features/interaction/messaging/presentation/messages_screen.dart)'s list pane as compact `FloatingActionButton.small` buttons so they never spill onto the desktop chat pane.
- Added [`DesktopPermissionHelper`](lib/core/services/desktop_permission_helper.dart) to present clear desktop permission dialogs with direct links to Windows/macOS Privacy Settings and file-picker fallbacks, wired into [`CreateScreen`](lib/features/interaction/create/presentation/create_screen.dart), [`AvatarPreviewScreen`](lib/features/identity/profile/presentation/widgets/avatar_preview_screen.dart), and [`EditProfileScreen`](lib/features/identity/profile/presentation/edit_profile_screen.dart).
- Added `video_player_media_kit` (`media_kit_libs_windows_video`, `media_kit_libs_linux`) and initialized `VideoPlayerMediaKit.ensureInitialized(windows: true, linux: true, macOS: true)` in [`main.dart`](lib/main.dart) so feed and story HLS/MP4 videos stream natively on desktop.

## 2026-12-04 — Offline-First Instant Avatar Updates & Background Sync
- Added web-safe local file image support ([`local_image_helper.dart`](lib/core/widgets/local_image_helper.dart)) to [`AppAvatar`](lib/core/widgets/app_avatar.dart) so local cropped avatars render immediately app-wide even offline.
- Added `pending_avatar_path` persistence in [`LocalStorageService`](lib/core/storage/local_storage_service.dart) and [`pending_avatar_storage.dart`](lib/features/identity/profile/data/pending_avatar_storage.dart).
- Added `updateAvatarBytes` and `syncPendingAvatar` (with `Connectivity` auto-retry) in [`UserNotifier`](lib/features/identity/profile/data/user_provider.dart), and wired them in [`AvatarPreviewScreen`](lib/features/identity/profile/presentation/widgets/avatar_preview_screen.dart) and [`EditProfileScreen`](lib/features/identity/profile/presentation/edit_profile_screen.dart).

## 2026-12-04 — Immediate Old Avatar Cache Eviction on Profile Update
- Added [`AppAvatar.evictAvatarCache`](lib/core/widgets/app_avatar.dart) to clear old avatar URLs from both persistent disk cache (`CachedNetworkImage.evictFromCache`) and Flutter's in-memory `ImageCache`, plus keyed `CachedNetworkImage` on `avatarUrl`.
- Wired `evictAvatarCache` in [`UserNotifier`](lib/features/identity/profile/data/user_provider.dart) whenever `avatarUrl` changes or is removed, and keyed [`AvatarPreviewScreen`](lib/features/identity/profile/presentation/widgets/avatar_preview_screen.dart) on `user.avatarUrl`.

## 2026-12-04 — Chat Bubble Left/Right Extreme Alignment Fix
- Wrapped [`BubbleContainer`](lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart) in `Align(alignment: isMe ? Alignment.centerRight : Alignment.centerLeft)` so compact `IntrinsicWidth` bubbles anchor to the right extreme for sender messages and left extreme for recipient messages instead of centering in `ListView`.

## 2026-12-04 — Profile Picture Viewer, Centered Source Modal & Full-Image Pinch-Zoom Cropper
- Added [`AvatarPreviewScreen`](lib/features/identity/profile/presentation/widgets/avatar_preview_screen.dart) for full-screen viewing of the user's own avatar on tap in [`ProfileScreen`](lib/features/identity/profile/presentation/profile_screen.dart), with `@handle` header, pen edit button, and share action.
- Added [`AvatarSourceModal`](lib/features/identity/profile/presentation/widgets/avatar_source_modal.dart), a centered modal prompting for Camera, Gallery, or Remove photo, wired to both [`AvatarPreviewScreen`](lib/features/identity/profile/presentation/widgets/avatar_preview_screen.dart) and [`EditProfileScreen`](lib/features/identity/profile/presentation/edit_profile_screen.dart).
- Rebuilt [`AvatarCropperDialog`](lib/features/identity/profile/presentation/widgets/avatar_cropper_dialog.dart) as a full-screen pure-Flutter cropper displaying the entire image with a draggable/resizable square 3x3 grid overlay, 90-degree rotation, and pinch-to-zoom, exporting the exact selected crop region.

## 2026-12-04 — Compact Stories Bar & Story Viewer Meter Sync
- Added `isCompact` mode to [`StoriesBar`](lib/features/interaction/home/presentation/widgets/stories_bar.dart) (40px height, 34px avatars, no text labels) and updated [`ConnectScreen`](lib/features/interaction/connect/presentation/connect_screen.dart) so collapsed stories minimize to ~1/3 size instead of disappearing, expanding on pull-down.
- Cached `_storyItemsByGroup` in [`StoryViewerModalV2`](lib/features/interaction/home/presentation/widgets/story_viewer_modal_v2.dart) so `setState` in `onStoryShow` no longer recreates `StoryItem` instances and resets `shown` state.
- Synchronized [`StoryStreamVideoPlayer`](lib/features/interaction/home/presentation/widgets/story_stream_video_player.dart) and `_StoryLocalVideoPlayer` with `StoryController` (pausing the top progress meter during initialization and buffering, honoring user pause/play, disabling looping, and advancing on completion).

## 2026-12-04 — Google Sign-In Onboarding Fix, Loading State & Full-Image Avatar Cropper
- Fixed [`app_router.dart`](lib/core/router/app_router.dart) redirect race where `userProvider` in `AsyncLoading` still held stale `UserState.initial()` (`onboardingCompleted: false`), forcing existing Google users into `/onboarding`.
- Added `_isLoading` spinner & button disable during Google Sign-In/Sign-Up in [`LoginScreen`](lib/features/identity/auth/presentation/login_screen.dart) and [`SignupScreen`](lib/features/identity/auth/presentation/signup_screen.dart).
- Fixed [`AvatarCropperDialog`](lib/features/identity/profile/presentation/widgets/avatar_cropper_dialog.dart) pre-cropping bug by decoding natural dimensions (`ui.decodeImageFromList`) and rendering with `InteractiveViewer(constrained: false)` so the full original aspect ratio is pannable.

## 2026-12-04 — Desktop Studio Camera Fallback, Telegram Bubble Width, Split-View & Pull-Down Stories
- Guarded [`CreateScreen`](lib/features/interaction/create/presentation/create_screen.dart) against desktop `availableCameras()` `MissingPluginException` with a clean Desktop Studio prompt.
- Bounded chat bubble width in [`BubbleContainer`](lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart) (`IntrinsicWidth` + `min(width * 0.74, 480)`) so short messages wrap tightly on desktop.
- Added Telegram-style desktop master-detail split view in [`MessagesScreen`](lib/features/interaction/messaging/presentation/messages_screen.dart) (`>= 860px`) with embedded [`ChatScreen`](lib/features/interaction/messaging/presentation/chat_screen.dart) and [`ChatAppBar`](lib/features/interaction/messaging/presentation/widgets/chat_app_bar.dart).
- Made `StoriesBar` in [`ConnectScreen`](lib/features/interaction/connect/presentation/connect_screen.dart) collapsed by default on mobile and expandable via pull-down overscroll or tap.

## 2026-12-04 — Bidirectional Tab Transitions & `ai_coach` Outbox Guard
- Added directional slide + fade tab transitions (`_buildShellTabPage`) in [`app_router.dart`](lib/core/router/app_router.dart) so switching tabs animates left-to-right or right-to-left based on tab order.
- Excluded local-only `ai_coach` messages from `_syncOutbox` and `getOrCreateRoomForUser` in [`chat_repository.dart`](lib/features/interaction/messaging/data/chat_repository.dart), eliminating the Postgres `22P02` UUID error loop.

## 2026-12-04 — Real-Time Chat Notifications (Mobile & Windows Notification Area)
- Added [`windows_toast_helper.dart`](lib/core/services/windows_toast_helper.dart) (+ Web stub) using Windows 10/11 WinRT `ToastNotificationManager` for native Action Center / Notification Area popups with zero extra packages.
- Upgraded [`AppNotificationService`](lib/core/services/app_notification_service.dart) (`showChatMessage`, `cancelChatNotification`, `inAppChatStream`) to dispatch native mobile tray notifications, Windows Action Center toasts, and in-app banners.
- Wired incoming Realtime `chat_messages` `INSERT` notifications in [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart) (skipping self, active room, and muted threads) and mounted [`ChatNotificationBanner`](lib/features/interaction/messaging/presentation/widgets/chat_notification_banner.dart) in [`MainShell`](lib/core/shell/main_shell.dart).

## 2026-12-04 — Pure-Flutter Circular Avatar Cropper
- Added [`AvatarCropperDialog`](lib/features/identity/profile/presentation/widgets/avatar_cropper_dialog.dart) (pan, pinch/slider zoom, 90° rotation, 520×520 PNG export) using pure Flutter with zero extra dependencies.
- Wired into [`EditProfileScreen._pickImage`](lib/features/identity/profile/presentation/edit_profile_screen.dart) with proper `mounted` guards.

## 2026-12-04 — App-Wide Disk Caching for Profile Pictures & Avatars
- Upgraded [`AppAvatar`](lib/core/widgets/app_avatar.dart) from uncached `NetworkImage` to `CachedNetworkImage` with persistent disk caching and memory-bounded decoding (`memCacheWidth`/`memCacheHeight`).
- Added `AppAvatar.cachedImageProvider(url, maxSize: 256)` and replaced all 26 remaining raw `NetworkImage(...)` avatar/image calls across 19 files in `lib/`.
- Added desktop `Enter`-to-send and `Ctrl + Enter` newline support in [`WhatsAppTextField`](lib/features/interaction/messaging/presentation/whatsapp_text_field.dart).

## 2026-12-04 — Emoji Picker Migration (`emojis: ^3.3.0`)
- Replaced `emoji_picker_flutter: ^4.5.4` (and its internal `implementation_imports`) with `emojis: ^3.3.0` (Unicode 18.0) in [`pubspec.yaml`](pubspec.yaml).
- Rebuilt [`AppEmojiPicker`](lib/features/interaction/messaging/presentation/app_emoji_picker.dart) with category tabs, live keyword search, persisted recents, long-press skin-tone selection, and grapheme-safe backspace.

## 2026-12-04 — Enable Realtime Publication for `chat_messages` & Immediate Room Sync
- Added [`20261204030000_chat_messages_realtime.sql`](supabase/migrations/20261204030000_chat_messages_realtime.sql) adding `public.chat_messages` to `supabase_realtime` with `REPLICA IDENTITY FULL` on `chat_messages` and `chat_participants`.
- Updated [`openRoom`](lib/features/interaction/messaging/data/chat_repository.dart) to immediately fetch the latest 50 messages (`_fetchLatestRoomMessages`) and update `chatRoomsBox` on incoming Realtime `INSERT`s.

## 2026-12-04 — Real-Time Read Receipts, Scoped Chat Realtime, Typing Presence & Pagination
- Added [`20261204020000_chat_realtime_receipts.sql`](supabase/migrations/20261204020000_chat_realtime_receipts.sql) with `client_id` deduplication on `chat_messages`, `unread_count` & `lastReadAt` on `chat_participants`, atomic `create_chat_with_participants` and `mark_chat_read` RPCs, and Realtime publication for `chat_participants` and `chat_rooms`.
- Upgraded [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart), [`chat_provider.dart`](lib/features/interaction/messaging/data/chat_provider.dart), [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart), and [`chat_app_bar.dart`](lib/features/interaction/messaging/presentation/widgets/chat_app_bar.dart) with room-scoped Realtime (`openRoom`/`closeRoom`), live blue double-check read receipts, Realtime Presence typing indicators (`isPeerTypingProvider`), and scroll-up pagination (`loadOlderMessages`).

## 2026-12-04 — Desktop Google OAuth Loopback Pipeline
- Added [`desktop_oauth_server.dart`](lib/features/identity/auth/data/desktop_oauth_server.dart) & [`desktop_oauth_server_stub.dart`](lib/features/identity/auth/data/desktop_oauth_server_stub.dart) and wired them into [`auth_repository.dart`](lib/features/identity/auth/data/auth_repository.dart) so Windows/macOS/Linux Google Sign-In & Sign-Up receive the PKCE callback on `http://127.0.0.1:<port>/auth/callback` and exchange it via `getSessionFromUrl()`.

## 2026-12-04 — Agora Binary Size Trimming (Windows & Android)
- Stripped 15 unused optional Agora AI/beauty/extension DLLs in [`build_windows.ps1`](build_windows.ps1) (~37 MB saved) while keeping core RTC audio & video intact.
- Excluded the corresponding 15 unused `libagora_*_extension.so` libraries via `packaging.jniLibs.excludes` in [`android/app/build.gradle.kts`](android/app/build.gradle.kts).

## 2026-12-04 — Windows PC Build Readiness
- Updated [`windows/runner/main.cpp`](windows/runner/main.cpp) window title from `"quest"` to `"Quest"`.
- Added `microphone` and `webcam` capabilities to `msix_config` in [`pubspec.yaml`](pubspec.yaml) for Windows Agora RTC Stages & 1:1 calls.
- Added `-SkipAnalyze` switch to [`build_windows.ps1`](build_windows.ps1) and aligned [`08_desktop_builds.md`](docs/architecture/08_desktop_builds.md) with actual output paths (`build\windows_dist\`).
- Guarded `permission_handler` mobile runtime prompts in [`stage_audio_service.dart`](lib/core/audio/stage_audio_service.dart) and [`call_provider.dart`](lib/features/interaction/calls/data/call_provider.dart) to Android/iOS for safe Windows desktop execution.

## 2026-12-04 — Agora RTC Integration (Stages + 1:1 Voice/Video Calls)
- **Agora RTC SDK & Permissions**:
  - Added `agora_rtc_engine: ^6.5.2` and `permission_handler: ^12.0.3` to [`pubspec.yaml`](pubspec.yaml) and `MODIFY_AUDIO_SETTINGS` / `BLUETOOTH_CONNECT` to [`AndroidManifest.xml`](android/app/src/main/AndroidManifest.xml).
  - Wired real `RtcEngine` (`createAgoraRtcEngine`, `onAudioVolumeIndication`, `muteLocalAudioStream`, `setClientRole`) in [`stage_audio_service.dart`](lib/core/audio/stage_audio_service.dart).
- **1:1 User-to-User Voice & Video Calls**:
  - Added [`20261204010000_call_sessions.sql`](supabase/migrations/20261204010000_call_sessions.sql) (`call_sessions` table, participant RLS, Realtime publication).
  - Upgraded [`stage-token`](supabase/functions/stage-token/index.ts) to mint official Agora `AccessToken2` tokens via `npm:agora-token@2.0.5` for both `stage_id` and `call_id`.
  - Built [`call_models.dart`](lib/features/interaction/calls/data/call_models.dart), [`call_repository.dart`](lib/features/interaction/calls/data/call_repository.dart), [`call_provider.dart`](lib/features/interaction/calls/data/call_provider.dart), [`call_screen.dart`](lib/features/interaction/calls/presentation/call_screen.dart), [`incoming_call_overlay.dart`](lib/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart), and [`call_type_sheet.dart`](lib/features/interaction/calls/presentation/widgets/call_type_sheet.dart).
  - Wired `/call/:id` in [`app_router.dart`](lib/core/router/app_router.dart), global ringing in [`main_shell.dart`](lib/core/shell/main_shell.dart), and the DM call button in [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart).

## 2026-12-04 — Stage 2 Audit Remediation: Security Lockdown, Offline Sync & Doc Alignment
- **Supabase RLS & RPC Lockdown**:
  - Added [`20261204000000_security_rls_lockdown.sql`](supabase/migrations/20261204000000_security_rls_lockdown.sql) replacing permissive `WITH CHECK (true)` / `USING (true)` policies on `communities`, `events`, `stories`, `leaderboard`, `radar_nodes`, `stage_rooms`, `daily_quests`, `videos`, `user_trust_scores`, `beacons`, `chat_participants`, and `video_engagement_events`.
  - Added atomic `public.join_beacon(p_beacon_id, p_user_avatar)` RPC and updated [`radar_repository.dart`](lib/features/world/radar/data/radar_repository.dart) to eliminate read-modify-write races.
  - Hardened `public.award_xp()` against guest/unauthenticated callers and pinned `SET search_path = public` on `SECURITY DEFINER` functions.
- **Edge Function & Client Env Hardening**:
  - Created [`cortex-ai`](supabase/functions/cortex-ai/index.ts) Edge Function proxy so `GEMINI_API_KEY` stays server-side; updated [`CortexAiService`](lib/features/interaction/messaging/data/cortex_ai_service.dart) and added `GEMINI_API_KEY` to `Env._forbiddenSecretKeys` in [`env.dart`](lib/core/env/env.dart) and [`env_security_test.dart`](test/env_security_test.dart).
  - Hardened [`stage-token`](supabase/functions/stage-token/index.ts) (blocks guests, binds `uid` to `user.id`, verifies `stage_rooms.hostId`, removes hardcoded fallback secrets), [`submit-report`](supabase/functions/submit-report/index.ts) (requires JWT, binds reporter to `user.id`), and added `verifyCronOrServiceSecret` to [`_shared/supabase.ts`](supabase/functions/_shared/supabase.ts), [`notify-trending`](supabase/functions/notify-trending/index.ts), and [`story-cleanup`](supabase/functions/story-cleanup/index.ts).
- **Offline Messaging Sync Fixes**:
  - Refactored [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart) with shared `_sendPayloadToRemote()` (preserving attachments, links, and metadata in `_syncOutbox`), `_isSyncingOutbox` + `flushOutbox` recursion guard, `tempId` vs server UUID deduplication, and `NetworkInfo.onConnectivityChanged` reconnect flushing.
- **Routing, Cleanup & Documentation**:
  - Fixed broken `/quests` hero route in [`explore_screen.dart`](lib/features/interaction/explore/presentation/explore_screen.dart) to `/home`.
  - Removed root `.bak`, crash log, and malformed temp files; aligned [`03_directory_inventory.md`](docs/architecture/03_directory_inventory.md) and [`07_feature_modules.md`](docs/architecture/07_feature_modules.md) with the verified codebase.

## 2026-11-04 — MVP Pivot: Remove VLC, Enable Offline-First Startup, Restore SMS & Group Texting
- **Device Contacts & Dynamic User Discovery**:
  - Added READ_CONTACTS and WRITE_CONTACTS to AndroidManifest.xml.
  - Added lutter_contacts: ^2.6.0 and built DeviceContactsService (lib/core/contacts/device_contacts_service.dart).
  - Upgraded UserDiscoveryScreen with segmented tabs for discovering real Supabase network profiles and device contacts for SMS texting with active runtime permission prompts.
- **Massive APK Size Reduction (~43 MB Saved)**:
  - Completely purged `v_chat_bubbles: ^2.2.0` and its transitively bundled `v_chat_voice_player` / `flutter_vlc_player` / `libvlc.so` native binaries.
  - Implemented lightweight, custom-built, production-grade chat bubble widgets ([`custom_chat_bubbles.dart`](lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart), [`bubble_types.dart`](lib/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart)).
  - Re-architected continuous message grouping algorithm ([`message_grouping.dart`](lib/features/interaction/messaging/data/models/message_grouping.dart)) and decoupled domain models ([`chat_bubble_models.dart`](lib/features/interaction/messaging/data/models/chat_bubble_models.dart)).
  - Cleaned up [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart), [`chat_provider.dart`](lib/features/interaction/messaging/data/chat_provider.dart), and [`chat_repository.dart`](lib/features/interaction/messaging/data/chat_repository.dart).
- **Offline-First Launch & Resilience**:
  - Guarded `Supabase.initialize()` in [`lib/main.dart`](lib/main.dart) with non-blocking error handling so the application opens cleanly without an internet connection.
  - Upgraded [`lib/core/network/network_info.dart`](lib/core/network/network_info.dart) with reactive `isOnlineProvider` stream listener (`Connectivity().onConnectivityChanged`).
  - Added persistent, non-intrusive offline status banner in [`lib/core/shell/main_shell.dart`](lib/core/shell/main_shell.dart) notifying users that messages and actions will sync upon reconnecting.
- **SMS & Group SMS Integration**:
  - Added `telephony: ^0.2.0` dependency and declared telephony permissions (`SEND_SMS`, `READ_SMS`, `RECEIVE_SMS`, `READ_PHONE_STATE`) in [`AndroidManifest.xml`](android/app/src/main/AndroidManifest.xml).
  - Built [`SmsService`](lib/core/sms/sms_service.dart) for sending single SMS and dispatching Group SMS to comma/semicolon-delimited phone lists.
  - Built [`SmsInboxNotifier`](lib/core/sms/sms_provider.dart) and quick-action bottom sheet [`SmsComposeSheet`](lib/core/sms/presentation/sms_compose_sheet.dart).
- **Quality & Static Verification**:
  - Full codebase `flutter analyze` verified with **0 warnings and 0 errors**.

## 2026-12-04 — Story Viewer, Cortex AI Coach, Notifications & Voice Calls Hardening
- **`lib/features/interaction/home/presentation/widgets/story_viewer_modal_v2.dart`**: Deferred `setState` and `markAsSeen` inside `StoryView.onStoryShow` to `WidgetsBinding.instance.addPostFrameCallback` to eliminate `setState() or markNeedsBuild() called during build`.
- **`lib/features/interaction/messaging/data/cortex_ai_service.dart`**: Replaced the single-string `_fallbackResponse` with an intent-aware local coaching engine so Cortex AI Guide responds contextually even when the `cortex-ai` Edge Function is offline or unconfigured.
- **`lib/core/services/app_notification_service.dart`**: Enabled Windows toast notifications for `showUploadComplete`, `showUploadFailed`, and `showGeneral`, and added `requestPermissions()` for Android/iOS/macOS.
- **`lib/features/interaction/calls/data/call_provider.dart` & `call_screen.dart`**: Added `onConnectionLost`, `onRejoinChannelSuccess`, and `userOfflineQuit` auto-cleanup in `CallController`, plus `PopScope` and initial timer sync in `CallScreen`.
