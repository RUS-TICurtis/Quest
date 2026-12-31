_Last Modified: 2026-12-31_

## 3. Directory & File Inventory (Exhaustive)

> **Recent Additions (2026-12-12)**: Added TDLib-inspired native chat engine upgrades: `chat_delta_handler.dart`, `text_entity_parser.dart`, `formatted_message_text.dart`, `archived_chats_screen.dart`, `archived_chats_banner.dart`, `channel_read_only_footer.dart`, and `supabase/migrations/20261212000000_tdlib_chat_upgrades.sql`.

```
Quest/
├── .agents/
│   └── AGENTS.md                                   # Project-level agent rules & living doc guidelines
├── assets/
│   └── branding/
│       ├── quest_owl_transparent.webp              # Primary owl mascot for splash/auth/onboarding
│       └── google_g_logo.png                       # Official Google "G" mark for OAuth buttons
├── android/                                        # Android native project config (AGP 8.x, Gradle 8.x)
├── ios/                                            # iOS native workspace & Podfile
├── web/                                            # Web platform entry point & PWA manifest
├── windows/, macos/, linux/                        # Desktop native runners
├── lib/
│   ├── main.dart                                   # App entry point (ProviderScope root)
│   ├── app.dart                                    # QuestApp root widget & theme configuration
│   ├── core/
│   │   ├── audio/
│   │   │   ├── livekit_room_options.dart           # Shared LiveKit RoomOptions factory (AEC/NS/AGC/DTX)
│   │   │   └── stage_audio_service.dart            # LiveKit SFU Stage/Group/Community Voice engine + CallHardwareService
│   │   ├── env/
│   │   │   └── env.dart                            # Secure client env loader & forbidden-secret sanitizer
│   │   ├── network/
│   │   │   └── network_info.dart                   # Connectivity check & reactive isOnlineProvider
│   │   ├── router/
│   │   │   └── app_router.dart                     # GoRouter configuration & route definitions
│   │   ├── shell/
│   │   │   └── main_shell.dart                     # Persistent bottom/side navigation shell
│   │   ├── services/
│   │   │   └── app_notification_service.dart       # Device-level local notifications (3 channels: uploads/chat/general)
│   │   ├── video/
│   │   │   └── feed_video_pool.dart                # Sliding-window VideoPlayerController pool
│   │   ├── media/
│   │   │   ├── media_service_gateway.dart          # Routes video/image uploads; Mux→Cloudinary fallback; UploadStatusCallback
│   │   │   ├── media_upload_result.dart            # Upload result model (url, assetId, usedFallback)
│   │   │   ├── media_purpose.dart                  # Enum: feed | chat | profile
│   │   │   ├── media_compressor.dart               # Local video/image compression before upload
│   │   │   └── providers/
│   │   │       ├── mux_service.dart                # Mux direct-upload + fixed 2-phase polling; MuxQuotaException
│   │   │       ├── cloudinary_service.dart         # Cloudinary file/bytes upload (fallback)
│   │   │       └── imagekit_service.dart           # ImageKit image upload (feed images & avatars)
│   │   ├── storage/
│   │   │   ├── local_storage_service.dart          # SharedPreferences persistence (settings, flags, profiles)
│   │   │   ├── local_database_service.dart         # Hive local database (offline feed, member cache, stories, chat)
│   │   │   └── models/
│   │   │       ├── local_chat_room.dart            # Hive TypeAdapter (typeId 1) for chat rooms
│   │   │       ├── local_chat_message.dart         # Hive TypeAdapter (typeId 2) for chat messages & outbox
│   │   │       ├── cached_feed_video.dart          # Hive TypeAdapter (typeId 10) for feed caching
│   │   │       ├── cached_member_profile.dart      # Hive TypeAdapter (typeId 11) for member caching
│   │   │       └── cached_story.dart               # Hive TypeAdapter (typeId 12) for story caching
│   │   ├── theme/
│   │   │   ├── app_colors.dart                     # Standardized design system color palette
│   │   │   ├── app_theme.dart                      # ThemeData configuration (Dark/Light)
│   │   │   └── quest_icons.dart                    # Custom rounded line icons & symbols
│   │   └── widgets/
│   │       ├── quest_button.dart                   # Standardized button (IconData or custom leading widget)
│   │       └── quest_brand_mark.dart               # Owl mascot brand badge for auth/onboarding surfaces
│   ├── shared/
│   │   ├── models/
│   │   │   └── creator_video.dart                  # Creator video domain model
│   │   └── widgets/
│   │       ├── quest_button.dart                   # Standardized interactive button component
│   │       └── expandable_caption.dart             # Rich multi-line expandable caption for feed
│   └── features/
│       ├── identity/
│       │   ├── auth/
│       │   │   ├── data/
│       │   │   │   ├── auth_provider.dart              # Supabase session, user state & auth notifier
│       │   │   │   ├── auth_repository.dart            # Supabase auth queries & Google native token auth
│       │   │   │   └── oauth_server_service.dart       # OAuth 2.1 authorization details & consent grant
│       │   │   └── presentation/
│       │   │       ├── splash_screen.dart              # Launch animation & auth check
│       │   │       ├── landing_screen.dart             # Welcome screen with value proposition
│       │   │       ├── login_screen.dart               # Segmented Sign In / Create Account with Supabase Auth
│       │   │       ├── oauth_consent_screen.dart       # OAuth 2.1 client authorization & scope consent UI
│       │   │       ├── onboarding_screen.dart          # Multi-step archetype & interest selection
│       │   │       └── widgets/
│       │   │           ├── auth_brand_header.dart      # Shared owl brand lockup for auth screens
│       │   │           └── quest_google_button.dart    # Continue with Google button with official G logo
│       │   ├── leaderboard/
│       │   │   ├── data/
│       │   │   │   ├── leaderboard_provider.dart       # Season standings & archetype rankings
│       │   │   │   └── leaderboard_repository.dart     # Supabase leaderboard queries
│       │   │   └── presentation/
│       │   │       └── leaderboard_screen.dart         # Top-3 podium, rank list & filter tabs
│       │   └── profile/
│       │       ├── data/
│       │       │   ├── user_provider.dart              # Current user profile, XP engine & streak tracking
│       │       │   └── user_repository.dart            # Supabase profile updates & daily quests
│       │       └── presentation/
│       │           ├── profile_screen.dart             # User stats, archetype tags, badges & portal link
│       │           ├── member_profile_screen.dart      # Loop-safe peer profiles with cached avatar & real badges
│       │           ├── edit_profile_screen.dart        # Supabase profile editor with avatar upload & bio
│       │           ├── settings_screen.dart            # App preferences, notifications, theme toggles
│       │           └── widgets/
│       │               ├── member_profile_header.dart  # Peer avatar, level badge, bio & loop-safe DM button
│       │               ├── member_stats_card.dart      # Peer XP, streak & badge count card
│       │               └── member_badges_section.dart  # Peer unlocked badges list / empty state
│       ├── interaction/
│       │   ├── calls/
│       │   │   ├── data/
│       │   │   │   ├── active_call_state.dart          # CallPhase state machine, CallLaunchAction, audio routes, speaking & PiP state
│       │   │   │   ├── call_crypto_service.dart        # RFC 3526 2048-bit MODP DH, 4-emoji fingerprint & AES-GCM E2EE key derivation
│       │   │   │   ├── call_debug_collector.dart       # Redacted call telemetry collector for post-call debug upload
│       │   │   │   ├── call_log_repository.dart        # Offline-first Drift CallLogs repository, Supabase sync & chat call bubbles
│       │   │   │   ├── call_models.dart                # CallSession, CallDiscardReason, CallSignal, CallRating, CallProtocol
│       │   │   │   ├── call_provider.dart              # CallController (LiveKit E2EE, glare/CAS, video upgrade, hardware sync) & incomingCallProvider
│       │   │   │   ├── call_repository.dart            # Supabase call_sessions/signals/ratings/debug_logs, accept_call_atomic & heartbeat RPCs
│       │   │   │   ├── call_rtc_gateway.dart           # LiveKitCallRtcGateway with active speaker tracking & simulcast
│       │   │   │   └── parts/
│       │   │   │       ├── call_crypto_signaling_part.dart  # DH handshake, callee timeout, control signals (video upgrade)
│       │   │   │       ├── call_media_actions_part.dart     # Media toggles, audio routes, video upgrade, Telecom/Focus events, endCall & ratings
│       │   │   │       └── call_rtc_lifecycle_part.dart     # LiveKit connect, centralized hardware sync, heartbeat & terminal persistence
│       │   │   └── presentation/
│       │   │       ├── call_history_screen.dart        # Reactive Drift CallLogs history with All/Missed filter & 1-tap callback (`/calls`)
│       │   │       ├── call_screen.dart                # Full-screen Atmospheric Ambient Glow + Satin Glass voice/video stage (`/call/:id`)
│       │   │       └── widgets/
│       │   │           ├── active_call_banner.dart         # Dual minimized presenter: FloatingVideoCallPip or slim live-timer Satin Glass pill
│       │   │           ├── call_ambient_backdrop.dart      # Phase & speaking-reactive radial ambient glow + blurred peer avatar backdrop
│       │   │           ├── call_audio_route_sheet.dart     # Mobile Bluetooth/Earpiece/Speaker/Wired audio output selector sheet
│       │   │           ├── call_avatar_pulse.dart          # Concentric halo speaking/ringing peer avatar
│       │   │           ├── call_e2e_badge.dart             # 4-emoji E2E verification pill & dialog
│       │   │           ├── call_event_message_bubble.dart  # Inline DM WhatsApp/Telegram-style call event bubble (`MessageType.call`)
│       │   │           ├── call_glass_control_dock.dart    # Stationary Satin Glass floating bottom control pill
│       │   │           ├── call_header_bar.dart            # Satin Glass top header preserving peer name, tabular timer & E2EE pill
│       │   │           ├── call_history_tile.dart          # Edge-to-edge call log row with hover, right-click menu & swipe delete
│       │   │           ├── call_quick_reply_sheet.dart     # Decline-with-quick-reply message sheet
│       │   │           ├── call_rating_sheet.dart          # Dismissible sampled 1–5 star post-call rating & problem tags sheet
│       │   │           ├── call_type_sheet.dart            # Voice vs Video call selector sheet
│       │   │           ├── call_video_upgrade_banner.dart  # Mid-call voice-to-video upgrade consent card
│       │   │           ├── desktop_call_devices_popover.dart # Anchored 340px desktop mic/speaker/camera popover
│       │   │           ├── desktop_call_devices_sheet.dart   # Legacy desktop device sheet
│       │   │           ├── desktop_call_shortcuts.dart       # Focus-safe desktop call keyboard shortcuts (Esc minimizes)
│       │   │           ├── draggable_call_pip_preview.dart   # 4-corner spring-snapping local video preview PiP
│       │   │           ├── floating_video_call_pip.dart      # 4-corner draggable in-app floating video call PiP
│       │   │           ├── incoming_call_overlay.dart        # Dual-mode Satin Glass heads-up call banner + native ringtone/Telecom sync
│       │   │           └── incoming_call_screen.dart         # Full-screen Atmospheric Ambient Glow incoming call view with Quick-Reply
│       │   ├── connect/
│       │   │   └── presentation/
│       │   │       ├── connect_screen.dart             # Social hub (chat message threads & discovery entry)
│       │   │       └── user_discovery_screen.dart      # Peer discovery with archetype matching & trust scores
│       │   ├── create/
│       │   │   ├── data/
│       │   │   │   └── models/
│       │   │   │       └── create_submission_payload.dart  # Strongly-typed discriminated payload (image, video, text)
│       │   │   └── presentation/
│       │   │       ├── create_screen.dart              # Edge-to-edge camera viewfinder with timer, flip, torch & text modes
│       │   │       └── share_experience_screen.dart    # Review card, quest proof linking & multi-destination publisher
│       │   ├── explore/
│       │   │   ├── data/
│       │   │   │   ├── global_search_provider.dart     # StateNotifier for multi-entity debounced search
│       │   │   │   └── global_search_repository.dart   # Unified search repository (Users, Quests, Events, Guilds)
│       │   │   └── presentation/
│       │   │       ├── explore_screen.dart             # Discover feed with hero carousels & category chips
│       │   │       ├── user_search_screen.dart         # Finishd-styled glassmorphic Global Search screen
│       │   │       └── widgets/
│       │   │           └── discover_components.dart    # Search cards, chips & trending widgets
│       │   ├── comments/
│       │   │   ├── data/
│       │   │   │   ├── comment_models.dart             # CommentTarget, CommentItem, keyset CommentCursor
│       │   │   │   ├── comments_controller.dart        # Family Riverpod controller (optimistic CRUD/pin/hide)
│       │   │   │   └── comments_repository.dart        # Unified RPC & Supabase comments/likes repository
│       │   │   └── presentation/
│       │   │       └── widgets/
│       │   │           ├── comment_bottom_sheet.dart   # Draggable 2-tier comment sheet (Videos + Community Posts)
│       │   │           ├── comment_composer_bar.dart   # Keyboard-aware composer, reply banner, locked state
│       │   │           ├── comment_node_item.dart      # Comment row with creator badge, heart, pin/hide/delete
│       │   │           ├── comment_text_span_builder.dart # @mention & #tag highlighting, plain-text URLs
│       │   │           └── comment_thread_block.dart   # Parent + preview/expanded 2nd-tier replies
│       │   ├── feed/
│       │   │   ├── data/
│       │   │   │   ├── feed_provider.dart              # Feed videos stream & engagement state
│       │   │   │   └── feed_repository.dart            # Supabase videos & reactions queries
│       │   │   └── presentation/
│       │   │       ├── controller/
│       │   │       │   └── feed_controller.dart        # PageController, initial load & index state
│       │   │       ├── feed_screen.dart                # Fullscreen vertical TikTok-style video feed
│       │   │       └── widgets/
│       │   │           ├── feed_action_rail.dart       # Creator avatar, DM badge, heart, comment, share, more
│       │   │           ├── feed_creator_overlay.dart   # Creator handle, views, title & expandable caption
│       │   │           └── feed_options_sheet.dart     # Copy link, profile, DM, report & delete sheet
│       │   ├── home/
│       │   │   ├── data/
│       │   │   │   ├── stories_provider.dart           # Story models, state notifier & active stories
│       │   │   │   └── stories_repository.dart         # Supabase stories queries & mutations
│       │   │   └── presentation/
│       │   │       ├── home_screen.dart                # Command Center (XP, Streak, Stories, Quests)
│       │   │       ├── story_creator/
│       │   │       │   └── story_creator_screen.dart   # Live text/media story publishing
│       │   │       └── widgets/
│       │   │           ├── stories_bar.dart            # Horizontal story avatars with live ring indicators
│       │   │           ├── story_viewer_modal_v2.dart  # StoryViewer v2 with synchronized video/photo durations
│       │   │           ├── my_status_modal.dart        # WhatsApp-style status management & user story list
│       │   │           └── level_up_dialog.dart        # Celebration modal with confetti & haptics
│       │   ├── messaging/
│       │   │   ├── data/
│       │   │   │   ├── chat_delta_handler.dart         # Incremental in-place Realtime delta handler
│       │   │   │   ├── chat_provider.dart              # Conversation threads, drafts, archives & roomParticipantsProvider
│       │   │   │   ├── chat_repository.dart            # Supabase delta sync, RPC hydration & offline outbox
│       │   │   │   ├── cortex_ai_service.dart          # Cortex Edge Function integration & coaching style prompt
│       │   │   │   └── models/
│       │   │   │       ├── cortex_coaching_style.dart  # Cortex coaching style presets & prompt directives
│       │   │   │       └── room_participant.dart       # Group/channel participant model
│       │   │   ├── domain/
│       │   │   │   └── text_entity_parser.dart         # Bold/italic/strike/code/@mention/URL entity tokenizer
│       │   │   └── presentation/
│       │   │       ├── app_emoji_picker.dart           # Themed emoji picker sheet
│       │   │       ├── archived_chats_screen.dart      # Archived chats inbox & unarchive view
│       │   │       ├── chat_screen.dart                # 1:1 Telegram replica chat screen with drafts, retry & channel roles
│       │   │       ├── cortex_profile_screen.dart      # Cortex AI profile, style selector & memory reset
│       │   │       ├── messages_screen.dart            # Telegram chat list with archive banner & draft previews
│       │   │       ├── room_info_screen.dart           # Group/channel info, real member list & role badges
│       │   │       ├── whatsapp_text_field.dart        # WhatsApp-style chat composer with attachments
│       │   │       ├── actions/
│       │   │       │   ├── chat_media_actions.dart     # Attachment, upload, location, profile, and poll actions
│       │   │       │   └── chat_message_actions.dart   # Bubble navigation, selection, and message actions
│       │   │       └── widgets/
│       │   │           ├── archived_chats_banner.dart  # Collapsible inbox entry for archived chats
│       │   │           ├── channel_read_only_footer.dart # Read-only footer for non-admin channel subscribers
│       │   │           ├── bubbles/
│       │   │           │   ├── chat_message_bubble.dart # Typed message-to-bubble dispatcher
│       │   │           │   └── formatted_message_text.dart # Rich interactive TextEntity renderer
│       │   │           ├── chrome/
│       │   │           │   ├── chat_pinned_banner.dart # Pinned message strip above the conversation
│       │   │           │   └── chat_screen_app_bar.dart # Chat header, search, selection, and call actions
│       │   │           ├── messages/
│       │   │           │   ├── chat_messages_list.dart # Grouped messages, date chips, and list interactions
│       │   │           │   └── chat_screen_body.dart   # Conversation composition, composer, and status bars
│       │   │           ├── link_preview_bubble.dart    # Rich OpenGraph-style preview card
│       │   │           ├── telegram_wallpaper.dart     # Authentic Telegram textured doodle canvas painter
│       │   │           └── voice_note_bubble.dart      # Tap-to-seek waveform scrubber with synced playback
│       │   ├── notifications/
│       │   │   └── presentation/
│       │   │       └── notifications_screen.dart       # Filterable activity & system alerts inbox
│       │   └── stage/
│       │       ├── data/
│       │       │   ├── stage_models.dart               # StageRoomKind, StageRole, StageState, ActiveRoomSummary
│       │       │   ├── stage_provider.dart             # Presence, heartbeat, 60s host grace, moderation & 1:1 arbitration
│       │       │   └── stage_repository.dart           # stage_rooms + stage_participants + RPCs + Presence
│       │       └── presentation/
│       │           ├── stage_screen.dart               # Atmospheric Ambient Glow + Satin Glass Stage UI + shortcuts
│       │           └── widgets/
│       │               ├── active_room_mini_bar.dart   # Persistent minimized pill for Stages & Group Calls
│       │               ├── active_stages_carousel.dart # communityId UUID-filtered discovery carousel
│       │               ├── stage_audience_tile.dart    # Compact listener tile with raised-hand indicator
│       │               ├── stage_control_dock.dart     # Satin Glass dock reusing audio route / device pickers
│       │               ├── stage_moderation_sheet.dart # Host/Mod participant action sheet
│       │               ├── stage_raised_hands_sheet.dart # Host/Mod raised-hand queue
│       │               ├── stage_speaker_tile.dart     # Speaker tile reusing CallAvatarPulse
│       │               └── start_stage_sheet.dart      # Member-gated stage launcher (with communityId)
│       │   └── calls/group/
│       │       ├── group_call_grid.dart                # Adaptive 1–32 participant grid + active-speaker filmstrip
│       │       ├── group_call_live_banner.dart         # Telegram-style group chat live banner
│       │       ├── group_call_provider.dart            # Drop-in Group Call controller & mini-bar provider
│       │       └── group_call_screen.dart              # Group Voice/Video Call UI + screen share + shortcuts
│       ├── society/
│       │   ├── communities/
│       │   │   ├── data/
│       │   │   │   ├── communities_provider.dart       # Guilds, join state, and category filtering
│       │   │   │   ├── communities_repository.dart     # Supabase communities table queries
│       │   │   │   ├── community_post.dart             # Community discussion post data model
│       │   │   │   └── community_posts_provider.dart   # Community discussion posts notifier
│       │   │   └── presentation/
│       │   │       ├── communities_screen.dart         # Explore guilds, categories, and active hubs
│       │   │       ├── community_detail_screen.dart    # Channels, announcements, and member rosters
│       │   │       └── widgets/
│       │   │           └── community_voice_channels_section.dart # Discord-style persistent community voice channels
│       │   │           └── community_post_card.dart    # Feed card for community post discussions
│       │   ├── events/
│       │   │   ├── data/
│       │   │   │   ├── events_provider.dart            # Events, RSVP management, and filter states
│       │   │   │   └── events_repository.dart          # Supabase events table queries
│       │   │   └── presentation/
│       │   │       ├── events_screen.dart              # Event discovery & filter chips
│       │   │       └── event_detail_screen.dart        # Hero banner, RSVP (+30 XP), tickets, share modal
│       │   └── organization/
│       │       └── presentation/
│       │           ├── organization_dashboard_screen.dart # Admin metrics, member analytics & quick actions
│       │           └── widgets/
│       │               ├── create_event_sheet.dart     # Modal form for hosting events
│       │               └── post_announcement_sheet.dart# Modal for broadcasting updates
│       ├── world/
│       │   └── radar/
│       │       ├── data/
│       │       │   ├── beacon_model.dart               # Spontaneous Beacon model
│       │       │   ├── radar_provider.dart             # Proximity hubs, member blips, and check-in state
│       │       │   └── radar_repository.dart           # Radar nodes & atomic join_beacon RPC queries
│       │       └── presentation/
│       │           └── radar_screen.dart               # High-tech HUD radar canvas, sweep animation & pings
│       └── intelligence/                               # Empty placeholder; CortexAiService currently in messaging/data/
├── supabase/
│   ├── functions/                                      # 40 Deno TypeScript Edge Functions + _shared/
│   └── migrations/                                     # 19 PostgreSQL schema, security & call migrations
├── CODEBASE_DOCUMENTATION.md                           # Master technical architecture & living manual
├── DESIGN.md                                           # Core product design principles & specifications
└── pubspec.yaml                                        # Manifest & package dependencies
```

---
