_Last Modified: 2026-12-31_

# 5. Navigation & Routing

## Router: GoRouter 17.x

GoRouter is initialized via `appRouterProvider` in `lib/core/router/app_router.dart`.

## Key Features

- **`refreshListenable` & Singleton Router**: A `_RouterNotifier extends ChangeNotifier` wraps Riverpod's `authProvider` and calls `notifyListeners()` on auth changes. `appRouterProvider` uses `ref.read` (never `ref.watch(authProvider)`), preventing GoRouter from being recreated and resetting back to `/` (splash) whenever auth state changes.
- **Auth Guard**: The `redirect` function checks `authState.isAuthenticated` to enforce protected/unprotected routes.
- **Shell Route**: `ShellRoute` wraps main app screens with `MainShell` (persistent bottom nav / navigation rail). On the Create tab (`/create`), the bottom navigation bar is suppressed dynamically to ensure an edge-to-edge camera viewfinder without navigation collisions. On mobile, `MainShell` wraps the bottom navigation bar in a `SafeArea` with system inset padding to prevent overlap with Android 3-button navigation bars.
- **Chat Header Profile Deep-Linking & Routing Unification**: Tapping the user header (avatar, name, `@username`) in `ChatScreen` (`/connect/:id`) navigates directly to that member's public profile (`/profile/:id`, `MemberProfileScreen`). All discovery entry points across the app (Member Profile, Community Details, Event Details, World Radar) uniformly resolve to `/connect/:id`. In addition, backward-compatible redirects map legacy `/messages` -> `/connect` and `/messages/:id` -> `/connect/:id`.
- **Full-Screen New Message & Contact Selection**: The start conversation FAB navigates full-screen to `/connect/new_message` (`NewMessageScreen`), replicating Telegram's clean information density with pill search, inset action card for New Group / New Channel (cleanly stripped of verbose descriptions), sorted contacts, and Quest brand color harmony.
- **Group & Channel Creation Modals & Navigation**: `NewMessageScreen` triggers creation flows via `/connect/create_group` and `/connect/create_channel`, which are registered as explicit parent navigator routes before the wildcard `:id` handler to prevent route collision.

## Route Catalog

| Path | Name | Screen | Auth Required |
|---|---|---|---|
| `/` | `splash` | `SplashScreen` | No |
| `/landing` | `landing` | `LandingScreen` | No |
| `/login` | `login` | `LoginScreen` | No |
| `/onboarding` | `onboarding` | `OnboardingScreen` | No |
| `/home` | `home` | `HomeScreen` | Yes (Shell) |
| `/feed` | `feed` | `FeedScreen` | Yes (Shell) |
| `/create` | `create` | `CreateScreen` | Yes (Shell, bottom nav bar suppressed) |
| `/connect` | `connect` | `ConnectScreen` | Yes (Shell) |
| `/connect/new_message` | `new_message` | `NewMessageScreen` | Yes (no Shell) |
| `/connect/user_discovery` | `user_discovery` | `NewMessageScreen` | Yes (no Shell) |
| `/connect/create_group` | `create_group` | `CreateGroupScreen` | Yes (no Shell) |
| `/connect/create_channel` | `create_channel` | `CreateChannelScreen` | Yes (no Shell) |
| `/connect/ai_coach` | `ai_coach` | `ChatScreen(threadId: 'ai_coach')` | Yes (no Shell) |
| `/connect/ai_coach/profile` | `cortex_profile` | `CortexProfileScreen(fromChat)` | Yes (no Shell) |
| `/connect/archived` | `archived_chats` | `ArchivedChatsScreen` | Yes (no Shell) |
| `/connect/room/:id/info` | `room_info` | `RoomInfoScreen(roomId)` | Yes (no Shell) |
| `/connect/dm/:userId` | `connect_dm` | `ChatScreen(targetUserId: userId)` | Yes (no Shell) |
| `/connect/context/:contextId` | `connect_context` | `ChatScreen(contextId: contextId)` | Yes (no Shell) |
| `/connect/:id` | `chat` | `ChatScreen` | Yes (no Shell) |
| `/communities` | `communities` | `CommunitiesScreen` | Yes (Shell) |
| `/communities/:id` | `community_detail` | `CommunityDetailScreen` | Yes (Shell) |
| `/events` | `events` | `EventsScreen` | Yes (Shell) |
| `/events/:id` | `event_detail` | `EventDetailScreen` | Yes (Shell) |
| `/messages` | `messages` | `MessagesScreen` | Yes (Shell) |
| `/messages/:id` | `chat` | `ChatScreen` | Yes (Shell) |
| `/profile` | `profile` | `ProfileScreen` | Yes (Shell) |
| `/profile/videos` | `manage_videos` | `ManageVideosScreen` | Yes (no Shell) |
| `/profile/:id` | `member_profile` | `MemberProfileScreen` | Yes (Shell) |
| `/profile/edit` | `edit_profile` | `EditProfileScreen` | Yes (no Shell) |
| `/oauth/consent` | `oauth_consent` | `OAuthConsentScreen` | Yes (no Shell, forwards to /login?redirect=...) |
| `/settings` | `settings` | `SettingsScreen` | Yes (no Shell) |
| `/organization` | `organization` | `OrganizationDashboardScreen` | Yes (no Shell) |
| `/stage/:id` | `stage` | `StageScreen(stageId)` | Yes (no Shell) |
| `/radar` | `radar` | `RadarScreen` | Yes (no Shell) |
| `/quests` | `quests_direct` | `FriendQuestChallengeScreen(initialQuest, initialThreadId, initialTab)` | Yes (no Shell) |
| `/tod` | `tod_home` | `TruthOrDareScreen(...)` | Yes (no Shell) |
| `/tod/:sessionId` | `tod_session` | `TruthOrDareScreen(onlineSessionId, ...)` | Yes (no Shell) |
| `/ngl/:handle` | `ngl_send` | `AnonymousMessageScreen(initialRecipientHandle, initialRecipientUserId)` | Yes (no Shell) |
| `/create-story` | `create_story` | `StoryCreatorScreen` | Yes (no Shell) |
| `/leaderboard` | `leaderboard` | `LeaderboardScreen` | Yes (no Shell) |
| `/share-experience` | `share_experience` | `ShareExperienceScreen(payload)` | Yes (no Shell, accepts `CreateSubmissionPayload`) |

## Auth Redirect Logic

```
if (!isAuth && isConsent) → /login?redirect=<target>
if (!isAuth && !isAuthRoute) → /landing
if (isAuth && (isLanding || isLogin)) → redirectTarget ?? /home
else → null (no redirect)
```

## Shell Navigation

`MainShell` (`lib/core/shell/main_shell.dart`) uses:
- `BottomNavigationBar` when `MediaQuery.width < 600` (mobile). The navigation bar explicitly displays text labels for each tab.
- `NavigationRail` when `MediaQuery.width >= 600` (tablet/desktop)

Navigation destinations: Home, Explore, Create, Connect, Profile.
There is no global `AppBar` on mobile; the app relies on the `BottomNavigationBar` and custom app bars within individual screens (like the transparent `AppBar` in `ProfileScreen` for Leaderboard and Settings). Sub-routes (e.g., Chat, Search) use `parentNavigatorKey` to push above the shell and hide the navigation bar.
- **Mission Control Gestures**: The Home tab serves as Mission Control. The Home icon on the navigation bar is wrapped in a `GestureDetector` that routes to the full-screen Experience Feed (`/feed`) on double-tap or swipe gestures.
- **Home-First System Back Exit (2026-12-31)**: `MainShell` wraps the shell `Scaffold` in a `PopScope` (`canPop: idx == 0 && !router.canPop()`). Pressing system Back from any non-Home tab (`Explore`, `Create`, `Connect`, `You`) pops nested shell routes or routes back to `/home`; pressing system Back one more time from `/home` exits the app cleanly.

---
## Redirect Contract (updated 2026-10-05)
_Last Modified: 2026-10-05_

`appRouterProvider` redirect is the **only** navigation authority (the splash screen no longer navigates). It is re-evaluated when `authProvider` or the relevant fields of `userProvider` (loading/value/error/`onboardingCompleted`) change.

| AccessLevel | Behaviour |
|---|---|
| `unauthenticated` | only `/landing`, `/login`, `/signup`; everything else -> `/landing`; `/oauth/consent` -> `/login?redirect=` |
| `guest` (anonymous session) | splash/landing/onboarding -> `/home`; login/signup allowed (upgrade); `/create`, `/connect*`, `/edit-profile`, `/organization`, `/create-story`, `/share-experience` -> `/login?redirect=<target>` |
| `member` | profile not loaded -> hold on `/` (splash shows loading / retry); onboarding incomplete -> `/onboarding`; complete + on entry/onboarding route -> `redirect` param (same-app absolute paths only) or `/home` |


## Connect Hub Top Bar & Stories Sub-Row (2026-12-30)
- `ConnectScreen` (`/connect`) uses `ConnectTopTabBar` with all four text-only tabs (`Chats`, `Guilds`, `Events`, `Radar` — no icons) and a right-pinned contextual Search icon (`_isSearchOpen` inline on `Chats`; `/explore/search?tab=<pillar>` on `Guilds`/`Events`/`Radar`).
- On `Chats`, `ConnectStoriesSubRow` sits directly underneath the top bar with overlapping tiny avatars and a subtle syncing indicator (tap or pull down to expand `TelegramStoriesShelf`).
- The floating `ConnectPillarSwitcherPill` overlay and `connectSwitcherPillOpenProvider` have been removed from both `ConnectScreen` and `MainShell`.

## Room Governance & Admin Routes (2026-12-20)
- `/connect/room/:id/permissions` → `RoomPermissionsScreen`
- `/connect/room/:id/invite-links` → `RoomInviteLinksScreen`
- `/connect/room/:id/join-requests` → `RoomJoinRequestsScreen`

## Quest HQ & Mini-Games Routes (2026-12-31)
- `/explore/quests-hq` (`quests_hq`) → `FriendQuestChallengeScreen` (renamed from *Quests hub* to *Quest HQ*)
- `/explore/games` (`mini_games`) → `MiniGamesScreen`
- `/explore/games/connect-four`, `/explore/games/rps`, `/explore/games/word-duel`, `/explore/games/quick-draw`, `/explore/games/would-you-rather`, `/explore/games/mini-crossword` → chat-anchored `game_sessions` sub-room routes (accept `session`, `peer`, `spectator`)
