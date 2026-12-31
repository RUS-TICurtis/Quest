import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/identity/auth/presentation/landing_screen.dart';
import 'package:quest/features/identity/auth/presentation/login_screen.dart';
import 'package:quest/features/identity/auth/presentation/signup_screen.dart';
import 'package:quest/features/identity/auth/presentation/oauth_consent_screen.dart';
import 'package:quest/features/identity/auth/presentation/onboarding_screen.dart';
import 'package:quest/features/identity/auth/presentation/splash_screen.dart';
import 'package:quest/features/interaction/home/presentation/home_screen.dart';
import 'package:quest/features/interaction/stories/data/story_draft_payload.dart';
import 'package:quest/features/interaction/stories/presentation/creator/story_creator_screen.dart';
import 'package:quest/features/society/communities/presentation/community_detail_screen.dart';
import 'package:quest/features/society/events/presentation/event_detail_screen.dart';
import 'package:quest/features/interaction/connect/presentation/connect_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/archived_chats_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/chat_screen.dart';
import 'package:quest/features/intelligence/cortex/presentation/screens/cortex_profile_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/new_message_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/create_group_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/create_channel_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/room_info_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/room_permissions_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/room_invite_links_screen.dart';
import 'package:quest/features/interaction/messaging/presentation/screens/room_join_requests_screen.dart';
import 'package:quest/features/society/organization/presentation/organization_dashboard_screen.dart';
import 'package:quest/features/identity/profile/presentation/profile_screen.dart';
import 'package:quest/features/identity/profile/presentation/manage_videos_screen.dart';
import 'package:quest/features/identity/profile/presentation/edit_profile_screen.dart';
import 'package:quest/features/identity/profile/presentation/member_profile_screen.dart';
import 'package:quest/features/identity/settings/presentation/screens/settings_screen.dart';
import 'package:quest/features/identity/settings/presentation/screens/storage_manager_screen.dart';
import 'package:quest/features/interaction/stage/presentation/stage_screen.dart';
import 'package:quest/features/interaction/calls/group/group_call_screen.dart';
import 'package:quest/features/interaction/calls/presentation/call_history_screen.dart';
import 'package:quest/features/interaction/calls/presentation/call_screen.dart';
import 'package:quest/features/identity/leaderboard/presentation/leaderboard_screen.dart';
import 'package:quest/features/interaction/explore/presentation/explore_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/anonymous_message_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/connect_four_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/friend_quest_challenge_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/mini_crossword_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/mini_games_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/quick_draw_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/rock_paper_scissors_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/tic_tac_toe_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/word_duel_screen.dart';
import 'package:quest/features/interaction/explore/presentation/games/would_you_rather_screen.dart';
import 'package:quest/features/interaction/explore/presentation/user_search_screen.dart';
import 'package:quest/features/interaction/feed/presentation/feed_screen.dart';
import 'package:quest/features/interaction/create/presentation/create_screen.dart';
import 'package:quest/features/interaction/create/presentation/share_experience_screen.dart';
import 'package:quest/features/interaction/create/presentation/media_edit_preview_screen.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/notifications/presentation/notifications_screen.dart';
import 'package:quest/core/shell/main_shell.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';

class _ShellTabTracker {
  int lastIndex = 0;
}

CustomTransitionPage<void> _buildShellTabPage(
  GoRouterState state,
  int tabIndex,
  Widget child, {
  _ShellTabTracker? tracker,
}) {
  final last = tracker?.lastIndex ?? 0;
  final direction = tabIndex > last ? 1.0 : (tabIndex < last ? -1.0 : 0.0);
  if (tracker != null) tracker.lastIndex = tabIndex;

  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      if (direction == 0.0) {
        return FadeTransition(opacity: curved, child: child);
      }
      final offsetTween = Tween<Offset>(
        begin: Offset(direction * 0.16, 0),
        end: Offset.zero,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: offsetTween.animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// A [ChangeNotifier] that wraps Riverpod's [Ref] so [GoRouter] can
/// listen to auth-state changes and re-evaluate its redirect guard.
class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(Ref ref) {
    // Whenever authProvider emits a new value, notify GoRouter to refresh.
    ref.listen<AuthState>(authProvider, (prev, next) => notifyListeners());
    // Profile load state decides splash/onboarding/home. Only the fields the
    // redirect reads are compared so XP ticks don't re-run redirects.
    ref.listen<AsyncValue<UserState>>(userProvider, (prev, next) {
      String key(AsyncValue<UserState>? v) =>
          '${v?.isLoading}-${v?.hasValue}-${v?.hasError}-${v?.value?.onboardingCompleted}';
      if (key(prev) != key(next)) notifyListeners();
    });
  }
}

/// Routes a guest (anonymous session) may NOT open. They get an upgrade
/// prompt (sign in / sign up) and return here afterwards. Server-side RLS and
/// edge functions enforce the same rule independently.
const _guestRestrictedPrefixes = <String>[
  '/create',
  '/connect',
  '/call',
  '/edit-profile',
  '/organization',
  '/create-story',
  '/share-experience',
  '/edit-media',
];

/// Only same-app absolute paths are accepted as post-login targets.
String? _safeRedirect(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (!raw.startsWith('/') || raw.startsWith('//')) return null;
  return raw;
}

final _routerNotifierProvider = Provider<_RouterNotifier>((ref) {
  return _RouterNotifier(ref);
});

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.read(_routerNotifierProvider);
  final tabTracker = _ShellTabTracker();

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    // refreshListenable ensures redirect fires on every auth state change,
    // including spontaneous session expiry and sign-out, without recreating the router.
    refreshListenable: notifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      final isSplash = loc == '/';
      final isLanding = loc == '/landing';
      final isLogin = loc == '/login';
      final isSignup = loc == '/signup';
      final isOnboarding = loc == '/onboarding';
      final isConsent = loc == '/oauth/consent';
      final isEntryRoute = isSplash || isLanding || isLogin || isSignup;
      final target = _safeRedirect(state.uri.queryParameters['redirect']);

      switch (auth.accessLevel) {
        case AccessLevel.unauthenticated:
          if (isConsent) {
            final back = Uri.encodeComponent(state.uri.toString());
            return '/login?redirect=$back';
          }
          if (isLanding || isLogin || isSignup) return null;
          return '/landing';

        case AccessLevel.guest:
          if (isSplash || isLanding || isOnboarding) return '/home';
          if (isLogin || isSignup) return null; // upgrade path
          if (_guestRestrictedPrefixes.any(loc.startsWith)) {
            return '/login?redirect=${Uri.encodeComponent(state.uri.toString())}';
          }
          return null;

        case AccessLevel.member:
          final profile = ref.read(userProvider);
          // Destination depends on the profile: hold at the splash until the
          // backend has answered (loading or failed — splash renders retry).
          // Note: when auth transitions unauthenticated -> member, userProvider
          // enters AsyncLoading while still holding stale UserState.initial()
          // (onboardingCompleted == false); wait for the real profile load.
          if (!profile.hasValue ||
              (profile.isLoading &&
                  profile.value?.onboardingCompleted != true)) {
            return isSplash ? null : '/';
          }
          final done = profile.requireValue.onboardingCompleted;
          if (!done) return isOnboarding ? null : '/onboarding';
          if (isEntryRoute || isOnboarding) return target ?? '/home';
          return null;
      }
    },
    routes: [
      // Auth flow — no nav shell
      GoRoute(
        path: '/',
        name: 'splash',
        builder: (context, state) => SplashScreen(),
      ),
      GoRoute(
        path: '/landing',
        name: 'landing',
        builder: (context, state) => LandingScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        name: 'signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/oauth/consent',
        name: 'oauth_consent',
        builder: (context, state) => OAuthConsentScreen(
          authorizationId: state.uri.queryParameters['authorization_id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => OnboardingScreen(),
      ),

      // Main app shell — persistent bottom/side nav
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            name: 'home',
            pageBuilder: (context, state) =>
                _buildShellTabPage(state, 0, HomeScreen(), tracker: tabTracker),
          ),
          GoRoute(
            path: '/feed',
            name: 'feed',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (context, state) {
              final idx =
                  int.tryParse(state.uri.queryParameters['index'] ?? '') ?? 0;
              final expId = state.uri.queryParameters['experience'];
              return FeedScreen(
                initialIndex: idx,
                initialExperienceId: expId,
              );
            },
          ),
          GoRoute(
            path: '/explore',
            name: 'explore',
            pageBuilder: (context, state) =>
                _buildShellTabPage(state, 1, ExploreScreen(), tracker: tabTracker),
            routes: [
              GoRoute(
                path: 'search',
                name: 'user_search',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => UserSearchScreen(
                  initialTab: state.uri.queryParameters['tab'],
                ),
              ),
              GoRoute(
                path: 'quests-hq',
                name: 'quests_hq',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => FriendQuestChallengeScreen(
                  initialQuest: state.uri.queryParameters['q'],
                  initialThreadId: state.uri.queryParameters['threadId'],
                  initialTab: state.uri.queryParameters['tab'],
                ),
              ),
              GoRoute(
                path: 'games',
                name: 'mini_games',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const MiniGamesScreen(),
              ),
              GoRoute(
                path: 'games/tictactoe',
                name: 'game_tictactoe',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => TicTacToeScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  inviteId: state.uri.queryParameters['inviteId'],
                  localMark: state.uri.queryParameters['role'] == 'O' ? 'O' : 'X',
                  opponentName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/truth-or-dare',
                name: 'game_truth_or_dare',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => TruthOrDareScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  inviteId: state.uri.queryParameters['inviteId'],
                  peerUserId: state.uri.queryParameters['peerUid'],
                  peerName: state.uri.queryParameters['peer'],
                ),
              ),
              GoRoute(
                path: 'games/connect-four',
                name: 'game_connect_four',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => ConnectFourScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/rps',
                name: 'game_rps',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RockPaperScissorsScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/word-duel',
                name: 'game_word_duel',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => WordDuelScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/quick-draw',
                name: 'game_quick_draw',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => QuickDrawScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/would-you-rather',
                name: 'game_would_you_rather',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => WouldYouRatherScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
              GoRoute(
                path: 'games/mini-crossword',
                name: 'game_mini_crossword',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => MiniCrosswordScreen(
                  onlineSessionId: state.uri.queryParameters['session'],
                  peerName: state.uri.queryParameters['peer'],
                  isSpectator: state.uri.queryParameters['spectator'] == '1',
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/create',
            name: 'create',
            pageBuilder: (context, state) =>
                _buildShellTabPage(state, 2, CreateScreen(), tracker: tabTracker),
          ),
          GoRoute(
            path: '/connect',
            name: 'connect',
            pageBuilder: (context, state) => _buildShellTabPage(
              state,
              3,
              ConnectScreen(
                initialTab: state.uri.queryParameters['tab'],
              ),
              tracker: tabTracker,
            ),
            routes: [
              GoRoute(
                path: 'user_discovery',
                name: 'user_discovery',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const NewMessageScreen(),
              ),
              GoRoute(
                path: 'new_message',
                name: 'new_message',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const NewMessageScreen(),
              ),
              GoRoute(
                path: 'create_group',
                name: 'create_group',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const CreateGroupScreen(),
              ),
              GoRoute(
                path: 'create_channel',
                name: 'create_channel',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const CreateChannelScreen(),
              ),
              GoRoute(
                path: 'ai_coach',
                name: 'ai_coach',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const ChatScreen(
                  threadId: 'ai_coach',
                  recipientName: 'Cortex AI Guide',
                ),
                routes: [
                  GoRoute(
                    path: 'profile',
                    name: 'cortex_profile',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => CortexProfileScreen(
                      fromChat:
                          state.uri.queryParameters['fromChat'] == 'true',
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'archived',
                name: 'archived_chats',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const ArchivedChatsScreen(),
              ),
              GoRoute(
                path: 'room/:id/info',
                name: 'room_info',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RoomInfoScreen(
                  roomId: state.pathParameters['id'] ?? '',
                ),
              ),
              GoRoute(
                path: 'room/:id/permissions',
                name: 'room_permissions',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RoomPermissionsScreen(
                  roomId: state.pathParameters['id'] ?? '',
                ),
              ),
              GoRoute(
                path: 'room/:id/invite-links',
                name: 'room_invite_links',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RoomInviteLinksScreen(
                  roomId: state.pathParameters['id'] ?? '',
                ),
              ),
              GoRoute(
                path: 'room/:id/join-requests',
                name: 'room_join_requests',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RoomJoinRequestsScreen(
                  roomId: state.pathParameters['id'] ?? '',
                ),
              ),
              GoRoute(
                path: 'dm/:userId',
                name: 'chat_dm',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => ChatScreen(
                  threadId: '',
                  targetUserId: state.pathParameters['userId'],
                  recipientName: state.uri.queryParameters['name'],
                ),
              ),
              GoRoute(
                path: 'context/:contextId',
                name: 'chat_context',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => ChatScreen(
                  threadId: '',
                  contextId: state.pathParameters['contextId'],
                  contextType: state.uri.queryParameters['type'] ?? 'community',
                  recipientName: state.uri.queryParameters['name'],
                ),
              ),
              GoRoute(
                path: ':id',
                name: 'chat',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => ChatScreen(
                  threadId: state.pathParameters['id'] ?? '1',
                  recipientName: state.uri.queryParameters['name'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            pageBuilder: (context, state) =>
                _buildShellTabPage(state, 4, ProfileScreen(), tracker: tabTracker),
            routes: [
              GoRoute(
                path: 'videos',
                name: 'manage_videos',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => const ManageVideosScreen(),
              ),
              GoRoute(
                path: ':id',
                name: 'member_profile',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => MemberProfileScreen(
                  memberId: state.pathParameters['id'] ?? 'u_curr',
                  fromChat: state.uri.queryParameters['fromChat'] == 'true',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/messages',
        redirect: (context, state) => '/connect',
      ),
      GoRoute(
        path: '/messages/:id',
        redirect: (context, state) => '/connect/${state.pathParameters['id']}',
      ),
      GoRoute(
        path: '/experience/:id',
        redirect: (context, state) {
          final id = state.pathParameters['id'];
          return (id != null && id.isNotEmpty)
              ? '/feed?experience=$id'
              : '/feed';
        },
      ),
      GoRoute(
        path: '/story/:id',
        redirect: (context, state) => '/connect',
      ),
      GoRoute(
        path: '/invite/:code',
        redirect: (context, state) => '/connect',
      ),
      GoRoute(
        path: '/u/:id',
        redirect: (context, state) =>
            '/profile/${state.pathParameters['id'] ?? ''}',
      ),
      GoRoute(
        path: '/communities',
        name: 'communities',
        redirect: (context, state) => '/connect?tab=communities',
      ),
      GoRoute(
        path: '/communities/:id',
        name: 'community_detail',
        builder: (context, state) => CommunityDetailScreen(
          communityId: state.pathParameters['id'] ?? '1',
        ),
      ),
      GoRoute(
        path: '/events',
        name: 'events',
        redirect: (context, state) => '/connect?tab=events',
      ),
      GoRoute(
        path: '/events/:id',
        name: 'event_detail',
        builder: (context, state) =>
            EventDetailScreen(eventId: state.pathParameters['id'] ?? '1'),
      ),
      GoRoute(
        path: '/organization',
        name: 'organization',
        builder: (context, state) => OrganizationDashboardScreen(),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (context, state) => SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/storage',
        name: 'storage_manager',
        builder: (context, state) => const StorageManagerScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        name: 'edit_profile',
        builder: (context, state) => EditProfileScreen(),
      ),
      GoRoute(
        path: '/stage/:id',
        name: 'stage',
        builder: (context, state) =>
            StageScreen(stageId: state.pathParameters['id'] ?? 'stage_1'),
      ),
      GoRoute(
        path: '/calls',
        name: 'calls',
        builder: (context, state) => const CallHistoryScreen(),
      ),
      GoRoute(
        path: '/call/:id',
        name: 'call',
        builder: (context, state) => CallScreen(
          callId: state.pathParameters['id'] ?? '',
          launchAction: CallScreen.parseLaunchAction(
            state.uri.queryParameters['action'],
          ),
        ),
      ),
      GoRoute(
        path: '/group-call/:id',
        name: 'group_call',
        builder: (context, state) => GroupCallScreen(
          chatRoomId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/radar',
        name: 'radar',
        redirect: (context, state) => '/connect?tab=radar',
      ),
      GoRoute(
        path: '/quests',
        name: 'quests_direct',
        builder: (context, state) => FriendQuestChallengeScreen(
          initialQuest: state.uri.queryParameters['q'],
          initialThreadId: state.uri.queryParameters['threadId'],
          initialTab: state.uri.queryParameters['tab'],
        ),
      ),
      GoRoute(
        path: '/tod',
        name: 'tod_home',
        builder: (context, state) => TruthOrDareScreen(
          onlineSessionId: state.uri.queryParameters['session'],
          inviteId: state.uri.queryParameters['inviteId'],
          peerUserId: state.uri.queryParameters['peerUid'],
          peerName: state.uri.queryParameters['peer'],
        ),
      ),
      GoRoute(
        path: '/tod/:sessionId',
        name: 'tod_session',
        builder: (context, state) => TruthOrDareScreen(
          onlineSessionId: state.pathParameters['sessionId'],
          inviteId: state.uri.queryParameters['inviteId'],
          peerUserId: state.uri.queryParameters['peerUid'],
          peerName: state.uri.queryParameters['peer'],
        ),
      ),
      GoRoute(
        path: '/ngl/:handle',
        name: 'ngl_send',
        builder: (context, state) => AnonymousMessageScreen(
          initialRecipientHandle: state.pathParameters['handle'],
          initialRecipientUserId: state.uri.queryParameters['uid'],
        ),
      ),
      GoRoute(
        path: '/create-story',
        name: 'create_story',
        builder: (context, state) => StoryCreatorScreen(
          initialDraft: state.extra is StoryDraftPayload
              ? state.extra as StoryDraftPayload
              : null,
        ),
      ),
      GoRoute(
        path: '/leaderboard',
        name: 'leaderboard',
        builder: (context, state) => LeaderboardScreen(),
      ),
      GoRoute(
        path: '/edit-media',
        name: 'edit_media',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          if (state.extra is CreateSubmissionPayload) {
            return MediaEditPreviewScreen(
              payload: state.extra as CreateSubmissionPayload,
            );
          }
          return const CreateScreen();
        },
      ),
      GoRoute(
        path: '/share-experience',
        name: 'share_experience',
        builder: (context, state) {
          if (state.extra is CreateSubmissionPayload) {
            return ShareExperienceScreen(
              payload: state.extra as CreateSubmissionPayload,
            );
          }
          return ShareExperienceScreen(
            mediaPath: state.extra as String?,
          );
        },
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
    ],
  );
});