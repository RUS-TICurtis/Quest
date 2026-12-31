_Last Modified: 2026-12-31_

# 15. Voice & Video Calling Architecture (LiveKit SFU + Android Telecom + Satin Glass UI)

## 1. End-to-End Architecture
- **Media Plane**: `livekit_client` (`LiveKitCallRtcGateway`) with AES-GCM E2EE (`BaseKeyProvider(sharedKey: true)`), adaptiveStream, dynacast, AEC/NS/AGC, DTX, H540 16:9 simulcast, and live `ActiveSpeakersChangedEvent` voice activity detection.
- **Key Exchange**: RFC 3526 2048-bit MODP Group 14 DH (`CallCryptoService`) over `public.call_sessions` (`g_a_hash` → `g_b` → `g_a` + `key_fingerprint`) with 4-emoji verification fingerprint (`CallE2eBadge`) and MITM abort.
- **Signaling & Reliability (`20261231010000_call_reliability_and_cancel_push.sql`)**:
  - `is_user_busy_in_call(p_user_id)` enforces staleness TTLs (reaps `ringing > 75s` as `missed` and `accepted` without heartbeat `> 2m` as `ended/disconnect`).
  - `accept_call_atomic(p_call_id, p_g_b, p_protocol)` CAS RPC prevents multi-device `g_b` overwrite races (`AcceptCallOutcome.alreadyAnsweredElsewhere`).
  - `touch_call_heartbeat(p_call_id)` maintains active call liveness every 30s.
  - `trg_push_call_session_updates` (`AFTER UPDATE OF status`) triggers `dispatch-push-notification` with silent `PHONE_CALL_CANCEL` / `PHONE_CALL_ANSWERED_ELSEWHERE` pushes so secondary devices & background notifications dismiss immediately.
  - `PHONE_CALL_REQUEST` uses **data-only high-priority FCM** (`dataOnlyAndroid: true`, channel `quest_calls`, TTL `45s`) so background/terminated Android devices wake directly via `firebaseMessagingBackgroundHandler`.

## 2. Explicit `CallPhase` State Machine (`ActiveCallState` & `CallController`)
- Phases: `idle` → `outgoingRinging` / `incomingRinging` → `incomingSilenced` → `connecting` → `connected` ↔ `reconnecting` → `ended`.
- **Cold-Start Safety**: `/call/:id?action=incoming|accept|decline` parsed via `CallLaunchAction`; notification body taps (`inspect`) show the incoming screen without auto-answering, and cold-start **Decline** drains `_pendingCallActions` and declines without joining LiveKit.
- **Glare Resolution**: Simultaneous mutual calls resolve deterministically by UUID (`currentUserId.compareTo(peerId) > 0` yields duplicate outgoing row and accepts peer's session).
- **Mid-Call Voice ↔ Video Upgrade**: Typed JSON `call_signals` (`video_upgrade_request`, `video_upgrade_accept`, `video_upgrade_decline`, `video_downgrade`) negotiate live camera activation and auto-sync speaker + `keepScreenOn` + proximity off.
- **Sampled Post-Call Ratings**: `CallRatingSheet` is freely dismissible and sampled on ~20% of connected calls or whenever quality degrades/reconnects.

## 3. Native Android Call Stack (`android/app/src/main/kotlin/com/quest/quest/calls/`)
- **`QuestConnectionService.kt`**: Self-managed Android `TelecomManager` + `ConnectionService` (`CAPABILITY_SELF_MANAGED`) for GSM cellular arbitration, Bluetooth/car headset Answer/End, and OS audio policy.
- **`QuestSideButtonPolicy.kt`**: Inspects Android OS/Accessibility settings first (`Settings.Secure.INCALL_POWER_BUTTON_BEHAVIOR`, OEM volume-key-answer flags) so user-configured native call button preferences always take precedence. App default fallback:
  - *Ringing*: `VOLUME_UP` and `VOLUME_DOWN` silence ringtone & vibration without declining; `HEADSETHOOK`/`CALL` answer; `ENDCALL` declines.
  - *Active*: `VOLUME_UP`/`VOLUME_DOWN` always pass through to Android `STREAM_VOICE_CALL` volume (never mute); `HEADSETHOOK` toggles mute; `ENDCALL` hangs up.
- **`QuestCallAudioManager.kt`**: Native `RingtoneManager` (honoring Silent/Vibrate/DND) + vibrator waveform, `ToneGenerator` acoustic cues (`ringback`, `busy`, `reconnecting`, `ended`), `OnAudioFocusChangeListener` GSM hold events, and live `AudioDeviceInfo` route switching (Bluetooth, Earpiece, Speaker, Wired Headset).
- **`IncomingCallActivity.kt`**: Dedicated lockscreen activity (`showWhenLocked`, `turnScreenOn`, `excludeFromRecents`), removing permanent lockscreen flags from `MainActivity`.
- **`QuestCallForegroundService.kt`**: `START_NOT_STICKY`, `context.stopService(...)` safe teardown, Android 14+ `phoneCall|microphone|camera` FGS types, and `Notification.CallStyle` with Mute/Hang Up actions + deep-link to `/call/:id`.
- **Android OS PiP**: `MainActivity` declares `android:supportsPictureInPicture="true"`, auto-enters PiP on connected video calls (`setAutoPipEnabled`), and emits `pip_mode` events so `CallScreen` renders clean edge-to-edge video in OS PiP.

## 4. Local Persistence, Routes & UI/UX
- **Drift `CallLogs` (`schemaVersion: 4`)**: `lib/core/storage/database/tables/call_tables.dart` + `CallLogRepository` provide reactive call history streams, unread missed-call badges in `ConnectTopTabBar`, and inline DM `MessageType.call` bubbles (`CallEventMessageBubble`).
- **Routes**: `/calls` (`CallHistoryScreen`), `/call/:id?action=incoming|accept|decline` (`CallScreen`), `/stage/:id` (`StageScreen`), and `/group-call/:id` (`GroupCallScreen`).
- **Mobile & Desktop UI**: Atmospheric Ambient Glow (`CallAmbientBackdrop`, `CallAvatarPulse`) over Warm Satin Glass (`CallHeaderBar`, `CallGlassControlDock`, `CallAudioRouteSheet`, `CallVideoUpgradeBanner`, `CallQuickReplySheet`, `IncomingCallScreen`, `IncomingCallOverlay`, `DraggableCallPipPreview`, `FloatingVideoCallPip`, `ActiveCallBanner`, `ActiveRoomMiniBar`, `DesktopCallDevicesPopover`, and focus-safe `DesktopCallShortcuts` where `Esc` minimizes to floating PiP).

## 5. Live Stages, Group Calls & Community Voice Channels (LiveKit SFU)
- **Shared LiveKit Options (`lib/core/audio/livekit_room_options.dart`)**: `buildQuestLiveKitRoomOptions()` centralizes `adaptiveStream`, `dynacast`, AEC/NS/AGC audio capture, and DTX across 1:1 calls, Stages, Group Calls, and Community Voice Channels.
- **Database Schema (`20261231020000_stages_and_group_calls.sql`)**: Extends `public.stage_rooms` (`kind`: `stage` | `group_call` | `community_voice`, `community_id`, `chat_room_id`, `topic`, `max_speakers`, `last_heartbeat_at`, `ended_at`), adds `public.stage_participants`, and enforces moderation/lifecycle via `SECURITY DEFINER` RPCs (`can_moderate_stage`, `join_stage_participant`, `moderate_stage_participant`, `touch_stage_heartbeat`, `leave_or_handover_stage`).
- **Edge Function Security (`supabase/functions/stage-token/index.ts`)**: Validates `LIVEKIT_URL`, enforces community/chat membership and `kicked_at` checks, derives `canPublish` strictly from DB `stage_participants` role / room kind, and issues 1h TTL tokens for Stages/Groups (2h for 1:1 calls).
- **Stage Engine (`StageAudioService`, `StageRepository`, `StageNotifier`)**: Integrates `CallHardwareService` + `QuestCallForegroundService`, Supabase Presence + `postgres_changes`, 30s heartbeat, 60s host-reconnect grace handover, server-enforced moderation, and automatic leave arbitration when a 1:1 call enters `connecting`/`connected`.
- **Modular Stage UI**: `StageScreen` (Atmospheric Ambient Glow, `LayoutBuilder` responsive grid, `M`/`Space`/`Esc` focus-safe shortcuts), `ActiveRoomMiniBar` (mounted in `QuestApp`), `StageSpeakerTile`, `StageAudienceTile`, `StageRaisedHandsSheet`, `StageModerationSheet`, `StageControlDock`, and `StartStageSheet` (with `communityId` UUID wiring).
- **Drop-In Group Calls (`lib/features/interaction/calls/group/`)**: Telegram-style `GroupCallLiveBanner` mounted inside group `ChatScreenBody`, 1-tap call icon in `ChatAppBar`/`ChatScreenAppBar` (hidden for broadcast channels), `GroupCallNotifier`, `GroupCallScreen`, and adaptive `GroupCallGrid` (1–32 participants with active-speaker filmstrip & desktop screen share).
- **Persistent Community Voice Channels**: `CommunityVoiceChannelsSection` in `CommunityDetailScreen` lists member-gated `kind = 'community_voice'` rooms with live counts and `+ New Voice Channel`, and `ActiveStagesCarousel` filters by `communityId` UUID.

